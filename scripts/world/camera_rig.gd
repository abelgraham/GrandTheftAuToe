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
var indoor := false       # inside a small room (Interiors): sit closer
var aiming := false      # over-the-shoulder: closer, narrower, shifted right
var _aim_k := 0.0
var drunk := 0.0          # 0..1 intoxication: slow roll and FOV swim (Player sets it)
var _drunk_clock := 0.0
var _since_mouse := 10.0
var _pivot_smooth := Vector3.ZERO
var shake := 0.0         # metres of camera jitter; settles in ~120 ms after a shot
var kick := 0.0          # recoil pitch (radians), visual only; settles in ~120 ms
var _cy := 0.0   # smoothed camera yaw/pitch (input values stay raw for movement)
var _cp := -0.25
var _snow: GPUParticles3D
var _arm := 1.0          # fraction of the boom in use: shortens instantly at a wall, eases back out
var _probe := SphereShape3D.new()
var _rumble := 0.0

const PROBE_RADIUS := 0.3
const MIN_CAM_HEIGHT := 0.35   # above the y = 0 ground (and the thin floor slabs drawn on it)


func _ready() -> void:
	# The rig runs in _process and samples the target's interpolated transform itself.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.current = true
	cam.near = 0.25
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
		var sens := GameConfig.MOUSE_SENS * GameSettings.mouse_sens()
		yaw -= m.relative.x * sens
		pitch = clampf(pitch - m.relative.y * sens, -1.1, 0.5)
		_since_mouse = 0.0
		looked.emit(absf(m.relative.x) * GameConfig.MOUSE_SENS)


func _process(delta: float) -> void:
	if target == null:
		return
	_since_mouse += delta
	if look_enabled and not get_tree().paused:
		_pad_look(delta)
	var want_dist := 8.0 if driving else (2.8 if indoor else 4.2)
	var height := 1.7 if not driving else 1.6
	if driving and target is Vehicle:
		var v := target as Vehicle
		var pace := clampf(absf(v.speed) / float(v.params["max_speed"]), 0.0, 1.0)
		var flat := Vector2(v.velocity.x, v.velocity.z)
		var slip := 0.0   # angle between where the car points and where it is going
		if flat.length() > 6.0 and v.speed > 1.0:
			slip = clampf(angle_difference(v.rotation.y, atan2(-flat.x, -flat.y)), -0.9, 0.9)
		if _since_mouse > 1.2 and absf(v.speed) > 1.0:
			# drift camera: look part of the way into the slide
			var goal := v.rotation.y + (PI if v.speed < -1.0 else 0.0) + slip * 0.55
			yaw = lerp_angle(yaw, goal, clampf(2.5 * delta, 0.0, 1.0))
		cam.fov = lerpf(cam.fov, 68.0 + pace * 16.0 + minf(absf(slip) * 8.0, 4.0), 3.0 * delta)
		want_dist += pace * 0.9
		_rumble = pace * pace * 0.014 + minf(absf(slip), 0.6) * 0.012 * pace
	elif driving and target.has_meta("speed"):   # online car: speed FOV, longer boom and rumble from snapshot data
		var pace := clampf(absf(float(target.get_meta("speed"))) / 23.0, 0.0, 1.0)
		var slide := minf(absf(float(target.get_meta("slip", 0.0))), 0.6)
		cam.fov = lerpf(cam.fov, 68.0 + pace * 14.0 + slide * 6.0, 1.0 - exp(-3.0 * delta))
		want_dist += pace * 0.9
		_rumble = pace * pace * 0.012 + slide * 0.012 * pace
	else:
		var run_fov := 70.0
		if target is Player:
			run_fov += clampf((( target as Player).get_speed() - GameConfig.WALK_SPEED) / (GameConfig.SPRINT_SPEED - GameConfig.WALK_SPEED), 0.0, 1.0) * 6.0
		cam.fov = lerpf(cam.fov, run_fov, 1.0 - exp(-4.0 * delta))
		_rumble = 0.0
	if target is Aircraft:   # hang well back and follow the nose
		var a := target as Aircraft
		if _since_mouse > 1.0:
			yaw = lerp_angle(yaw, a.rotation.y, clampf(2.5 * delta, 0.0, 1.0))
		want_dist = 15.0
		height = 2.4
	if target is Player and (target as Player).chute != null and (target as Player).chute.active:
		if _since_mouse > 1.0:   # stay behind the canopy as he steers it
			yaw = lerp_angle(yaw, (target as Player).chute.heading, clampf(2.0 * delta, 0.0, 1.0))
		want_dist = 11.0   # far enough to have the canopy in frame
		height = 3.0
	cam.far = lerpf(cam.far, 800.0 if target is Aircraft or target.global_position.y > 8.0 else 400.0, 1.0)
	_aim_k = move_toward(_aim_k, 1.0 if (aiming and not driving) else 0.0, 6.0 * delta)
	want_dist = lerpf(want_dist, 2.9, _aim_k)
	cam.fov = lerpf(cam.fov, 56.0, _aim_k * clampf(8.0 * delta, 0.0, 1.0))
	distance = lerpf(distance, want_dist, 4.0 * delta)
	var tp := target.get_global_transform_interpolated().origin
	# (the limit sits well above the lag at top speed, or a fast ride snaps back and forth)
	if _pivot_smooth.distance_to(tp) > 9.0:   # teleport: never drag the camera through the world
		_pivot_smooth = tp
		_arm = 1.0
	_pivot_smooth = tp if target is Aircraft else _pivot_smooth.lerp(tp, 1.0 - exp(-GameConfig.CAM_FOLLOW * delta))   # aircraft are too fast to trail
	var look_k := 1.0 - exp(-GameConfig.CAM_LOOK_SMOOTH * delta)
	_cy = lerp_angle(_cy, yaw, look_k)
	_cp = lerpf(_cp, pitch, look_k)
	var pivot := _pivot_smooth + Vector3(0, height, 0)
	var b := Basis.from_euler(Vector3(_cp, _cy, 0.0))
	var desired := pivot + b * Vector3(1.0 * _aim_k, 0, distance)   # shoulder offset while aiming
	# Two sphere sweeps: from Aaron's (or the car's) own head to the lagging pivot, so the pivot can
	# never be on the far side of a wall, then from the pivot out to the camera.
	var head := tp + Vector3(0, height, 0)
	var safe_pivot := head.lerp(pivot, _sweep(head, pivot))
	var free := _sweep(safe_pivot, desired)
	_arm = free if free < _arm else minf(free, _arm + 1.8 * delta)
	desired = safe_pivot.lerp(desired, _arm)
	desired.y = maxf(desired.y, MIN_CAM_HEIGHT)
	for n in get_tree().get_nodes_in_group("walk_ins"):
		var room := n as WalkInBuilding
		if room.contains(tp):   # under the ceiling, and under the door lintel behind him
			desired.y = minf(desired.y, room.global_position.y + minf(room.wall_h - 0.3, 2.55))
	cam.global_position = desired
	cam.near = 0.15 if _arm < 0.99 or desired.y < 0.6 else 0.25
	if target is Player and not driving:   # squeezed right onto him: don't render the inside of his head
		(target as Player).model.visible = desired.distance_to(head) > 0.55
	# Aiming: look at a point 15 m down Aaron's firing line instead of at Aaron, so the reticle sits on
	# where shots go (not on his head) and he drops to the lower left of the frame.
	var look_target := (pivot + Vector3(0, 0.1, 0)).lerp(pivot + b * Vector3(0, 0.05, -15.0), _aim_k)
	cam.look_at(look_target, Vector3.UP)
	if kick > 0.0 or shake > 0.0:
		var k := exp(-delta * 28.0)
		kick *= k
		shake *= k
		if kick < 0.0003:
			kick = 0.0
		if shake < 0.0005:
			shake = 0.0
		cam.rotate_object_local(Vector3.RIGHT, kick)
		if shake > 0.0:
			cam.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake
	if driving and _rumble > 0.001 and not get_tree().paused:   # road buzz at speed and in a slide
		cam.global_position += cam.global_basis.x * randf_range(-_rumble, _rumble) + cam.global_basis.y * randf_range(-_rumble, _rumble)
	if drunk > 0.02:
		_drunk_clock += delta
		cam.rotate_object_local(Vector3.FORWARD, sin(_drunk_clock * 0.9) * 0.08 * drunk)
		cam.fov += sin(_drunk_clock * 1.3) * 3.0 * drunk
	if _snow:
		_snow.global_position = tp + Vector3(0, 9, 0)


## Fraction of the way from `a` to `b` a camera-sized sphere can travel before touching the world.
func _sweep(a: Vector3, b: Vector3) -> float:
	if a.distance_squared_to(b) < 0.0001:
		return 1.0
	_probe.radius = PROBE_RADIUS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, a)
	q.motion = b - a
	if target is Aircraft:
		q.exclude = [(target as Aircraft).get_rid()]   # its own fuselage is not a wall
	return get_world_3d().direct_space_state.cast_motion(q)[0]


## True once the smoothed pivot has caught up with `pos` (false right after a teleport).
func follows(pos: Vector3, tol := 2.5) -> bool:
	return _pivot_smooth.distance_to(pos) <= tol


## Gunfire recoil: a pitch kick (radians) plus a short jitter, both decaying on their own.
func add_kick(pitch_rad: float, shake_amt := 0.0) -> void:
	kick = minf(kick + pitch_rad, 0.12)
	shake = minf(shake + shake_amt, 0.15)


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
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	pm.turbulence_enabled = true
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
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


## Right-stick look (controller). Sensitivity and invert-Y come from GameSettings.
func _pad_look(delta: float) -> void:
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() < 0.2:
		return
	var k := 2.6 * float(GameSettings.get_value("pad_sens")) * delta
	var inv := -1.0 if bool(GameSettings.get_value("pad_invert_y")) else 1.0
	yaw -= stick.x * k
	pitch = clampf(pitch - stick.y * k * inv, -1.1, 0.5)
	_since_mouse = 0.0
