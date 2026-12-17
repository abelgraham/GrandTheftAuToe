class_name Vehicle
extends CharacterBody3D
## Arcade vehicle controller.
##
## Tradeoff: a kinematic CharacterBody3D with a scalar speed + yaw rate instead of
## VehicleBody3D wheel physics. It cannot flip, jitter or tunnel, handles the same
## for player/AI, and is trivially tunable (GameConfig.CAR). It does not simulate
## suspension, drifting or realistic crashes - good enough for a sandbox prototype.

signal driver_changed(driver: Node)

@export var enterable := true
@export var owned := false      # true = taking it is not a crime
@export var traffic := false    # ambient AI car
@export var body_color := Color(0.12, 0.22, 0.45)
@export var display_name := "Sedan"
@export var style := "sedan"  # VehicleBuilder.STYLES: sedan, buick, cutlass, wagon

var params: Dictionary = GameConfig.CAR
var driver: Node = null
var player_driven := false
var ai_active := false          # police AI etc.
var speed := 0.0                # signed forward speed (m/s)
var stolen := false
var occupant: Node3D = null    # visible seated driver of an ambient car (carjackable)
var jacked := false            # taken by force: the player's entry is a carjacking, not plain theft
const JACK_MAX_SPEED := 4.5    # you can only yank someone out of a nearly stopped car
var throttle := 0.0
var steer := 0.0
var handbrake := false
var home_transform := Transform3D.IDENTITY
var passenger_seat: Marker3D   # right side (US)
var driver_seat: Marker3D      # left side (US), facing -Z
var wheel: Node3D
var model: Node3D
var graph: RoadGraph = null

var _engine: AudioStreamPlayer3D
var _gear := 0
var _rev := 0.76
var _load_level := 0.0
const SHIFT_POINTS := [0.24, 0.46, 0.72, 1.0]
var _vy := 0.0
# AI state
var _path := PackedVector3Array()
var _path_i := 0
var _stuck_t := 0.0
var _reverse_t := 0.0
var _stuck_count := 0
var _blocked_t := 0.0


const PED_HIT_MIN_SPEED := 2.5
signal pedestrian_hit


func _ready() -> void:
	collision_layer = 4  # layer 3: vehicles
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.4
	add_to_group("vehicles")
	_build()
	set_radio_display(RadioPlayer.display_text)
	home_transform = global_transform


func _build() -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.95, 1.2, 4.7)
	cs.shape = shape
	cs.position = Vector3(0, 0.62, 0)
	add_child(cs)
	model = _make_model()
	add_child(model)
	driver_seat = Marker3D.new()
	driver_seat.position = Vector3(-0.45, 0.52, 0.25)
	driver_seat.name = "DriverSeat"
	add_child(driver_seat)
	wheel = model.find_child("SteeringWheel", true, false) as Node3D
	passenger_seat = Marker3D.new()
	passenger_seat.position = Vector3(0.45, 0.50, 0.2)
	passenger_seat.name = "PassengerSeat"
	add_child(passenger_seat)
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = AudioGen.engine()
	_engine.volume_db = -14.0
	_engine.max_distance = 60.0
	_engine.unit_size = 8.0
	add_child(_engine)


func _make_model() -> Node3D:
	return VehicleBuilder.build(style, body_color)


## Dashboard radio readout (frequency or OFF), driven by RadioPlayer.
func set_radio_display(text: String) -> void:
	var l := model.find_child("RadioLabel", true, false) as Label3D if model else null
	if l:
		l.text = text


## Gives an ambient car a visible driver so it can be carjacked.
func seat_occupant(skin_seed: int) -> void:
	if occupant != null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = skin_seed
	occupant = CharacterBuilder.build_person(Color.from_hsv(rng.randf(), 0.5, 0.7), Color(0.2, 0.2, 0.28), Color(0, 0, 0, 0) if rng.randf() < 0.5 else Color.from_hsv(rng.randf(), 0.6, 0.5))
	occupant.name = "Occupant"
	occupant.scale = Vector3.ONE * 0.76
	occupant.position = Vector3(0, -0.94 * 0.76, 0)
	driver_seat.add_child(occupant)
	CharacterBuilder.seat_pose(occupant)


func can_be_jacked() -> bool:
	return occupant != null and driver == null and absf(speed) <= JACK_MAX_SPEED


## Removes the occupant, who is handed back for the caller to put on the pavement. The car stops
## being ambient traffic (so the AI stops steering it) and becomes the thief's. Safe to call twice.
func eject_occupant() -> Node3D:
	var o := occupant
	if o == null:
		return null
	occupant = null
	jacked = true
	traffic = false
	enterable = true
	owned = false
	stolen = true
	throttle = 0.0
	steer = 0.0
	o.get_parent().remove_child(o)
	return o


func set_driver(d: Node, is_player: bool) -> void:
	driver = d
	player_driven = is_player and d != null
	if d == null:
		throttle = 0.0
		steer = 0.0
	driver_changed.emit(d)


func _physics_process(delta: float) -> void:
	if player_driven:
		throttle = Input.get_axis("move_back", "move_forward")
		var steer_in := Input.get_axis("move_left", "move_right")
		var key := "steer_attack" if absf(steer_in) > absf(steer) else "steer_release"
		steer = move_toward(steer, steer_in, float(params[key]) * delta)
		handbrake = Input.is_action_pressed("jump")
	elif traffic or ai_active or driver != null:
		_ai_control(delta)
	else:
		throttle = 0.0
		steer = 0.0
		handbrake = false
	_integrate(delta)
	_check_ped_hits()
	if wheel:
		wheel.rotation.z = lerpf(wheel.rotation.z, -steer * 1.4, clampf(14.0 * delta, 0.0, 1.0))
	_update_audio(delta)


func _integrate(delta: float) -> void:
	var p := params
	var max_speed: float = p["max_speed"]
	if throttle > 0.01:
		if speed < -0.5:
			speed += float(p["brake"]) * delta
		else:
			speed += float(p["accel"]) * throttle * (1.0 - pow(clampf(speed / max_speed, 0.0, 1.0), 2.0)) * delta
	elif throttle < -0.01:
		if speed > 0.5:
			speed -= float(p["brake"]) * delta
		else:
			speed = maxf(speed + float(p["reverse_accel"]) * throttle * delta, -float(p["reverse_speed"]))
	else:
		speed = move_toward(speed, 0.0, float(p["drag"]) * delta)
	if handbrake:
		speed = move_toward(speed, 0.0, float(p["brake"]) * 1.2 * delta)
	speed = clampf(speed, -float(p["reverse_speed"]), max_speed)
	var steer_scale := clampf(absf(speed) / 3.0, 0.0, 1.0) * lerpf(1.0, float(p["high_speed_turn"]), clampf(absf(speed) / max_speed, 0.0, 1.0))
	rotation.y -= steer * float(p["turn_rate"]) * steer_scale * signf(speed) * delta
	var fwd := -global_transform.basis.z
	velocity = fwd * speed
	if is_on_floor():
		_vy = 0.0
	else:
		_vy -= GameConfig.GRAVITY * delta
	velocity.y = _vy
	move_and_slide()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	speed = flat.dot(fwd) if flat.length() > 0.01 else 0.0
	if get_slide_collision_count() > 0 and absf(speed) > 1.0:
		speed *= 0.985


## Cars are not blocked by pedestrians (they are knocked aside), so detect hits geometrically.
## Each ped has a hit cooldown and each player collision is one incident, so a single
## impact can never stack penalties.
func _check_ped_hits() -> void:
	if absf(speed) < PED_HIT_MIN_SPEED or not is_inside_tree():
		return
	var hit_any := false
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Node3D  # duck-typed: PedNPC pulls in autoloads
		if ped == null or ped.call("is_incapacitated"):
			continue
		var l := to_local(ped.global_position)
		if absf(l.x) > 1.25 or absf(l.z) > 2.6 or absf(l.y) > 1.6:
			continue
		if signf(-l.z) != signf(speed) and absf(l.z) > 1.4:
			continue  # only the end of the car that is moving
		var dir := (-global_transform.basis.z) * signf(speed) + global_transform.basis.x * clampf(l.x, -1.0, 1.0) * 0.6
		if ped.call("take_hit", absf(speed) * 6.0, "vehicle", dir):
			hit_any = true
			if player_driven:
				get_node("/root/Wanted").report_incident("vehicle:%d" % get_instance_id(), "hit_and_run", ped.global_position)
	if hit_any:
		speed *= 0.8
		pedestrian_hit.emit()


func _update_audio(delta: float) -> void:
	var active := driver != null or traffic or ai_active
	if not active:
		if _engine.playing:
			_engine.stop()
		_gear = 0
		_rev = 0.76
		_load_level = 0.0
		return
	if not _engine.playing:
		_engine.play(float(get_instance_id() % 400) * 0.01)
	var pace := clampf(absf(speed) / float(params["max_speed"]), 0.0, 1.0)
	# Separate up/down thresholds prevent hunting around a shift point.
	if speed < 0.0:
		_gear = 0
	elif _gear < 3 and pace > SHIFT_POINTS[_gear]:
		_gear += 1
	elif _gear > 0 and pace < SHIFT_POINTS[_gear - 1] - 0.065:
		_gear -= 1
	var effort := absf(throttle) if throttle * speed >= 0.0 else 0.0
	_load_level = lerpf(_load_level, effort, 1.0 - exp(-7.0 * delta))
	var ratio := clampf(pace / float(SHIFT_POINTS[_gear]), 0.0, 1.0)
	var target := 0.76 + 1.85 * ratio + 0.46 * _load_level
	_rev = lerpf(_rev, target, 1.0 - exp(-9.0 * delta))
	_engine.pitch_scale = _rev * (0.96 + float(get_instance_id() % 9) * 0.01)
	_engine.volume_db = (-19.0 if player_driven else -26.0) + 7.0 * _load_level + 3.0 * pace


## Finds a collision-free spot beside the car for a character to step out.
## `side` -1 = left door (driver, the default), +1 = right door (passenger).
func find_exit_point(radius := 0.4, side := -1.0) -> Vector3:
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var b := global_transform.basis
	var offsets: Array[Vector3] = [
		b.x * side * 2.2, b.x * side * 2.2 + b.z * 1.8, b.x * side * 2.2 - b.z * 1.8,
		b.x * side * 3.4, -b.x * side * 2.2, -b.x * side * 2.2 + b.z * 1.8,
		b.z * 3.6, -b.z * 3.6, -b.x * side * 3.4,
	]
	for off in offsets:
		var p := global_position + off + Vector3(0, 0.9, 0)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis.IDENTITY, p)
		q.collision_mask = 1 | 4
		q.exclude = [get_rid()]
		if space.intersect_shape(q, 1).is_empty():
			# make sure there is ground below
			var ray := PhysicsRayQueryParameters3D.create(p, p + Vector3(0, -3, 0), 1)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				return (hit["position"] as Vector3) + Vector3(0, 0.1, 0)
	return global_position + Vector3(0, 3.0, 0)  # last resort: drop in from above


func reset_to_road() -> void:
	if graph == null:
		global_transform = home_transform
		reset_physics_interpolation()
		speed = 0.0
		return
	var id := graph.nearest(global_position)
	var p := graph.node_pos(id)
	var nb := graph.neighbor_toward_center(id)
	var dir := (nb - p)
	dir.y = 0
	global_position = p + Vector3(0, 0.1, 0)
	rotation = Vector3(0, atan2(-dir.x, -dir.z), 0)
	reset_physics_interpolation()
	speed = 0.0
	_path = PackedVector3Array()


func reset_home() -> void:
	global_transform = home_transform
	reset_physics_interpolation()
	speed = 0.0
	velocity = Vector3.ZERO


# ----------------------------------------------------------------- AI helpers
func _ai_control(delta: float) -> void:
	if traffic:
		_traffic_ai(delta)
	else:
		throttle = 0.0
		steer = 0.0


## Drive toward `target`. Returns true when within `arrive` meters.
func ai_drive_to(target: Vector3, max_spd: float, delta: float, arrive := 4.0) -> bool:
	var to := target - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < arrive:
		throttle = 0.0
		steer = 0.0
		speed = move_toward(speed, 0.0, 20.0 * delta)
		return true
	if _reverse_t > 0.0:
		_reverse_t -= delta
		throttle = -1.0
		steer = -_stuck_dir()
		return false
	var local := global_transform.basis.inverse() * to
	var ang := atan2(local.x, -local.z)
	steer = clampf(ang * 1.6, -1.0, 1.0)
	var want := max_spd * clampf(1.15 - absf(ang) / 1.4, 0.3, 1.0)
	want = minf(want, maxf(dist * 0.9, 6.0))
	if speed < want:
		throttle = 1.0
	elif speed > want + 3.0:
		throttle = -1.0 if speed > 0.0 else 0.0
	else:
		throttle = 0.2
	# stuck recovery: pressing the gas but not moving
	if throttle > 0.3 and absf(speed) < 0.8:
		_stuck_t += delta
		if _stuck_t > 1.4:
			_stuck_t = 0.0
			_reverse_t = 1.2
			_stuck_count += 1
			if _stuck_count >= 3:
				_stuck_count = 0
				reset_to_road()
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)
		if absf(speed) > 3.0:
			_stuck_count = 0
	return false


func _stuck_dir() -> float:
	return 1.0 if _stuck_count % 2 == 0 else -1.0


func ai_follow_path(delta: float, max_spd: float, arrive := 4.0, mid_arrive := 7.0) -> bool:
	if _path.is_empty() or _path_i >= _path.size():
		return true
	var wp := _path[_path_i]
	var last := _path_i == _path.size() - 1
	var reach := arrive if last else mid_arrive
	if not last:
		# a sharp corner (junction on the road graph) is driven to its centre. Cutting it at the
		# usual mid-path radius clips whatever stands on the inside of the corner (kerbside props)
		var d_in := wp - global_position
		var d_out := _path[_path_i + 1] - wp
		d_in.y = 0.0
		d_out.y = 0.0
		if d_in.length() > 0.1 and d_out.length() > 0.1 and d_in.normalized().dot(d_out.normalized()) < 0.7:
			reach = minf(reach, 3.5)
	if ai_drive_to(wp, max_spd, delta, reach):
		_path_i += 1
		return _path_i >= _path.size()
	return false


func set_path(p: PackedVector3Array) -> void:
	_path = p
	_path_i = 0
	# skip a first waypoint that is behind us and close
	if _path.size() > 1:
		var local := global_transform.basis.inverse() * (_path[0] - global_position)
		if local.z > 0.0 and local.length() < 25.0:
			_path_i = 1


func path_done() -> bool:
	return _path.is_empty() or _path_i >= _path.size()


func _traffic_ai(delta: float) -> void:
	if graph == null:
		return
	if path_done():
		var dest := graph.node_pos(graph.random_node())
		set_path(RoadGraph.lane_path(graph.find_path(global_position, dest)))
		if _path.size() < 2:
			throttle = 0.0
			return
	# brake for obstacles ahead
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.8, 0) - global_transform.basis.z * 2.6
	var q := PhysicsRayQueryParameters3D.create(from, from - global_transform.basis.z * 12.0, 2 | 4)
	q.exclude = [get_rid()]
	var blocked := not space.intersect_ray(q).is_empty()
	if blocked:
		_blocked_t += delta
		throttle = -1.0 if speed > 0.5 else 0.0
		steer = 0.0
		if _blocked_t > 7.0:
			_blocked_t = 0.0
			_reverse_t = 1.5
			_path = PackedVector3Array()
		return
	_blocked_t = 0.0
	ai_follow_path(delta, GameConfig.TRAFFIC_SPEED, 3.0, 4.0)
