class_name Footprints
extends Node
## Snow footprints: each walking character drops alternating prints into one shared ring-buffered MultiMesh.

const MAX := 500
const STRIDE := 0.62
static var _field: MultiMeshInstance3D
static var _next := 0

var model: Node3D
var _last := Vector3.INF
var _side := 1.0


static func _ensure(tree: SceneTree) -> MultiMeshInstance3D:
	if is_instance_valid(_field):
		return _field
	var img := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 32:
			var u := (x - 15.5) / 14.0
			var sole := Vector2(u, (y - 22.0) / 21.0).length()     # ball of the foot
			var heel := Vector2(u / 0.8, (y - 52.0) / 10.0).length()
			var a := maxf(clampf((1.0 - sole) * 4.0, 0.0, 1.0), clampf((1.0 - heel) * 4.0, 0.0, 1.0))
			var tread := 0.8 if (y % 7) < 3 else 1.0
			img.set_pixel(x, y, Color(0.36, 0.43, 0.56, a * 0.62 * tread))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = 2
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.15, 0.3)
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	_field = MultiMeshInstance3D.new()
	_field.name = "FootprintField"
	_field.multimesh = mm
	_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_field.custom_aabb = AABB(Vector3(-700, -2, -300), Vector3(1100, 8, 600))
	(tree.current_scene if tree.current_scene else tree.root).add_child(_field)
	_next = 0
	return _field


var _skip := randi() % 3


func _physics_process(_dt: float) -> void:
	_skip = (_skip + 1) % 3   # a stride is 0.62 m: checking twenty times a second is plenty
	if _skip != 0 or model == null or not model.is_visible_in_tree() or get_tree().current_scene == null or model.has_meta("no_prints"):
		return
	if _riding():
		_last = Vector3.INF   # no trail from the seat, and none bridging the ride when they get out
		return
	var at := model.global_position
	if _last == Vector3.INF or _last.distance_to(at) > 3.0:
		_last = at
		return
	var move := Vector3(at.x - _last.x, 0, at.z - _last.z)
	if move.length() < STRIDE:
		return
	_last = at
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(at) > 1600.0:
		return
	var space := model.get_world_3d().direct_space_state
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.4, 1))
	if down.is_empty() or not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.2, at + Vector3.UP * 9.0, 1)).is_empty():
		return  # in the air, or under a roof
	var forward := move.normalized()
	var right := forward.cross(Vector3.UP)
	var pos: Vector3 = down["position"] + right * 0.11 * _side + Vector3.UP * 0.022
	_side = -_side
	var field := _ensure(get_tree())
	var mm := field.multimesh
	mm.set_instance_transform(_next, Transform3D(Basis.looking_at(forward, Vector3.UP), pos))
	_next = (_next + 1) % MAX
	mm.visible_instance_count = mini(MAX, maxi(mm.visible_instance_count, _next if _next > 0 else MAX))


## Seated in a car or aircraft: the model moves, the feet do not touch the snow.
func _riding() -> bool:
	var n := model.get_parent()
	while n != null:
		if n.is_in_group("vehicles") or n.is_in_group("aircraft"):
			return true
		n = n.get_parent()
	return false
