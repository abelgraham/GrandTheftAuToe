class_name CameraRig
extends Node3D
## Third-person camera: mouse look on foot, chase camera in vehicles. Collision-aware.

signal looked(radians: float)

var cam: Camera3D
var target: Node3D
var yaw := 0.0
var pitch := -0.25
var distance := 4.2
var driving := false
var _since_mouse := 10.0
var _pivot_smooth := Vector3.ZERO
var shake := 0.0
var _cy := 0.0   # smoothed camera yaw/pitch (input values stay raw for movement)
var _cp := -0.25
var _snow: GPUParticles3D


func _ready() -> void:
	# The rig runs in _process and samples the target's interpolated transform itself.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.current = true
	cam.near = 0.1
	cam.far = 400.0
	cam.fov = 70.0
	add_child(cam)
	_make_snow()


func set_target(t: Node3D, car: bool) -> void:
	target = t
	driving = car
	if car:
		yaw = t.rotation.y
	_pivot_smooth = t.global_position
	_cy = yaw
	_cp = pitch


var look_enabled := true  # the weapon wheel borrows the mouse


func _unhandled_input(event: InputEvent) -> void:
	if look_enabled and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := event as InputEventMouseMotion
		yaw -= m.relative.x * GameConfig.MOUSE_SENS
		pitch = clampf(pitch - m.relative.y * GameConfig.MOUSE_SENS, -1.1, 0.5)
		_since_mouse = 0.0
		looked.emit(absf(m.relative.x) * GameConfig.MOUSE_SENS)


func _process(delta: float) -> void:
	if target == null:
		return
	_since_mouse += delta
	var want_dist := 8.0 if driving else 4.2
	var height := 1.7 if not driving else 1.6
	if driving and target is Vehicle:
		var v := target as Vehicle
		if _since_mouse > 1.2 and absf(v.speed) > 1.0:
			var goal := v.rotation.y + (PI if v.speed < -1.0 else 0.0)
			yaw = lerp_angle(yaw, goal, clampf(2.5 * delta, 0.0, 1.0))
		cam.fov = lerpf(cam.fov, 68.0 + clampf(absf(v.speed) / float(v.params["max_speed"]), 0.0, 1.0) * 16.0, 3.0 * delta)
	else:
		var run_fov := 70.0
		if target is Player:
			run_fov += clampf((( target as Player).get_speed() - GameConfig.WALK_SPEED) / (GameConfig.SPRINT_SPEED - GameConfig.WALK_SPEED), 0.0, 1.0) * 6.0
		cam.fov = lerpf(cam.fov, run_fov, 1.0 - exp(-4.0 * delta))
	distance = lerpf(distance, want_dist, 4.0 * delta)
	var tp := target.get_global_transform_interpolated().origin
	_pivot_smooth = _pivot_smooth.lerp(tp, 1.0 - exp(-GameConfig.CAM_FOLLOW * delta))
	var look_k := 1.0 - exp(-GameConfig.CAM_LOOK_SMOOTH * delta)
	_cy = lerp_angle(_cy, yaw, look_k)
	_cp = lerpf(_cp, pitch, look_k)
	var pivot := _pivot_smooth + Vector3(0, height, 0)
	var b := Basis.from_euler(Vector3(_cp, _cy, 0.0))
	var desired := pivot + b * Vector3(0, 0, distance)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pivot, desired, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		desired = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.25
	cam.global_position = desired
	cam.look_at(pivot + Vector3(0, 0.1, 0), Vector3.UP)
	if _snow:
		_snow.global_position = tp + Vector3(0, 9, 0)


func _make_snow() -> void:
	var p := GPUParticles3D.new()
	p.amount = 500
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	p.position = Vector3(0, 9, 0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(24, 1, 24)
	pm.direction = Vector3(0.2, -1, 0.1)
	pm.spread = 15.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0.4, -0.6, 0.2)
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 1, 0.9)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)
	_snow = p
