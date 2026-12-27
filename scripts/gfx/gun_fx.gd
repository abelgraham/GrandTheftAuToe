class_name GunFx
extends RefCounted
## Shared, cheap gunfire presentation for story and online: muzzle flash, tracer, impact puff.
## Meshes and tweens only (no real-time lights, no particles) so the web build stays fast.
## Every effect frees itself; callers pass any Node3D parent in the world.

const FLASH := Color(1.0, 0.82, 0.35)
const TRACER := Color(1.0, 0.73, 0.23)
const COOK := Color(1.0, 0.86, 0.45)   # cork pop on a body
const DUST := Color(0.85, 0.88, 0.95)  # snow and plaster off cover

static var _flash_mesh: SphereMesh
static var _spark_mesh: BoxMesh
static var _puff_mesh: QuadMesh
static var _soft: GradientTexture2D


## Soft round particle texture (white centre, transparent rim), shared by smoke and dust puffs.
static func soft_tex() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 32
		_soft.height = 32
	return _soft


static func _mat(c: Color) -> StandardMaterial3D:
	var m := CharacterBuilder.mat(c, 0.5, true)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## A quick bright burst at the muzzle, stretched along the shot.
static func muzzle_flash(parent: Node3D, pos: Vector3, dir: Vector3, size := 1.0, kind := "") -> void:
	if parent == null or not is_instance_valid(parent) or not pos.is_finite():
		return
	if _flash_mesh == null:
		_flash_mesh = SphereMesh.new()
		_flash_mesh.radius = 0.09
		_flash_mesh.height = 0.18
	var fx := CharacterBuilder.mesh(parent, _flash_mesh, pos, _mat(FLASH), Vector3.ZERO, Vector3(1, 1, 1.8) * size)
	if dir.is_finite() and dir.length() > 0.01:
		fx.look_at_from_position(pos, pos + dir, Vector3.UP)
		fx.scale = Vector3(1, 1, 1.8) * size
	var tw := fx.create_tween()
	tw.tween_property(fx, "scale", Vector3(0.1, 0.1, 0.1), 0.07)
	tw.tween_callback(fx.queue_free)
	_bang(parent, pos, size, kind)


static func _bang(parent: Node3D, pos: Vector3, size: float, kind := "") -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = AudioGen.gunshot(kind)
	a.volume_db = -6.0
	a.unit_size = 9.0
	a.max_distance = 80.0
	a.pitch_scale = randf_range(0.95, 1.05) if kind != "" else randf_range(0.92, 1.08) / sqrt(maxf(size, 0.5))
	a.position = pos
	a.autoplay = true
	parent.add_child(a)
	a.create_tween().tween_interval(1.3).finished.connect(a.queue_free)


## A soft cloud of snow or plaster that swells and fades where a shot hits cover.
static func _puff(parent: Node3D, pos: Vector3) -> void:
	if _puff_mesh == null:
		_puff_mesh = QuadMesh.new()
		_puff_mesh.size = Vector2(0.35, 0.35)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = soft_tex()
	m.albedo_color = Color(DUST, 0.7)
	var s := CharacterBuilder.mesh(parent, _puff_mesh, pos, m)
	var tw := s.create_tween().set_parallel(true)
	tw.tween_property(s, "scale", Vector3.ONE * 2.2, 0.35)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.35)
	tw.chain().tween_callback(s.queue_free)


## A thin streak from a to b that thins out over `life` seconds.
static func tracer(parent: Node3D, a: Vector3, b: Vector3, life := 0.13, color := TRACER) -> void:
	if parent == null or not is_instance_valid(parent) or not a.is_finite() or not b.is_finite():
		return
	var d := a.distance_to(b)
	if d < 0.2 or d > 60.0:
		return
	var t := CharacterBuilder.mesh(parent, CharacterBuilder.box(Vector3(0.025, 0.025, d)), a.lerp(b, 0.5), _mat(color))
	t.look_at_from_position(a.lerp(b, 0.5), b, Vector3.UP)
	var tw := t.create_tween()
	tw.tween_property(t, "scale", Vector3(0.2, 0.2, 1.0), life)
	tw.tween_callback(t.queue_free)


## Little sparks where a shot lands. kind: "body" (cork pop, warm) or anything else (dust off cover).
static func impact(parent: Node3D, pos: Vector3, kind := "cover", count := 5) -> void:
	if parent == null or not is_instance_valid(parent) or not pos.is_finite():
		return
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.06, 0.06, 0.06)
	var color := COOK if kind == "body" else DUST
	if kind != "body":
		_puff(parent, pos)
	for i in count:
		var s := CharacterBuilder.mesh(parent, _spark_mesh, pos, _mat(color))
		var out := Vector3(randf_range(-1, 1), randf_range(0.2, 1.2), randf_range(-1, 1)).normalized() * randf_range(0.25, 0.6)
		var tw := s.create_tween().set_parallel(true)
		tw.tween_property(s, "position", pos + out, 0.22)
		tw.tween_property(s, "scale", Vector3(0.1, 0.1, 0.1), 0.22)
		tw.chain().tween_callback(s.queue_free)
