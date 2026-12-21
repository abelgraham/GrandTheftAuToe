class_name SkidFx
extends Node3D
## Rear-tyre marks in the snow (one shared ring-buffered MultiMesh) and a puff of spray while sliding.

const MAX := 900
const TRACK := 0.8      # half width between rear wheels
const AXLE := 1.45      # rear axle behind the centre
static var _field: MultiMeshInstance3D
static var _next := 0

var _last: Array = [null, null]
var _spray: Array = []


func lift() -> void:
	_last = [null, null]
	for s: CPUParticles3D in _spray:
		s.emitting = false


func mark(car: Node3D) -> void:
	if _spray.is_empty():
		for side in [-1.0, 1.0]:
			_spray.append(_puff(Vector3(side * TRACK, 0.2, AXLE)))
	for s: CPUParticles3D in _spray:
		s.emitting = true
	var field := _ensure(car.get_tree())
	for i in 2:
		var at: Vector3 = car.to_global(Vector3((i * 2.0 - 1.0) * TRACK, 0.0, AXLE))
		at.y = car.global_position.y + 0.03 + i * 0.001
		var from: Variant = _last[i]
		if from == null:
			_last[i] = at
			continue
		var seg: Vector3 = at - (from as Vector3)
		if seg.length() < 0.35:
			continue
		if seg.length() < 3.0:
			var basis := Basis.looking_at(seg.normalized(), Vector3.UP).scaled_local(Vector3(1, 1, seg.length() + 0.04))
			field.multimesh.set_instance_transform(_next, Transform3D(basis, (from as Vector3) + seg * 0.5))
			_next = (_next + 1) % MAX
			field.multimesh.visible_instance_count = MAX if _next == 0 else maxi(field.multimesh.visible_instance_count, _next)
		_last[i] = at


func _puff(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = 24
	p.lifetime = 0.8
	p.local_coords = false
	p.direction = Vector3(0, 1, 0.6)
	p.spread = 40.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, -1.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.93, 0.95, 1.0, 0.55))
	fade.set_color(1, Color(0.93, 0.95, 1.0, 0.0))
	p.color_ramp = fade
	var soft := GradientTexture2D.new()
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color(1, 1, 1, 1))
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	q.material = mat
	p.mesh = q
	add_child(p)
	return p


static func _ensure(tree: SceneTree) -> MultiMeshInstance3D:
	if is_instance_valid(_field):
		return _field
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.15, 0.2, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = 1
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.24, 1.0)
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	_field = MultiMeshInstance3D.new()
	_field.name = "SkidField"
	_field.multimesh = mm
	_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_field.custom_aabb = AABB(Vector3(-700, -2, -300), Vector3(1100, 8, 600))
	(tree.current_scene if tree.current_scene else tree.root).add_child(_field)
	_next = 0
	return _field
