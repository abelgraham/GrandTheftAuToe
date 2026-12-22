class_name DogCompanion
extends CharacterBody3D
## Oz the pug. Follows, waits, comes when called, distracts NPCs by barking,
## rides in the passenger seat, and teleports back if stuck or separated.
## He cannot die; nothing in the game damages him.

enum Mode { FOLLOW, STAY, TASK, IN_CAR }

var mode: Mode = Mode.FOLLOW
var player: Player
var model: Node3D
var vehicle: Vehicle = null
var nav_map: RID
var world_root: Node = null  # where to reparent after leaving a car

var _col: CollisionShape3D
var _bark: AudioStreamPlayer3D
var _bark_label: Label3D
var _bark_t := 0.0
var _anim_t := 0.0
var _path := PackedVector3Array()
var _waypoint := 0
var _repath_t := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _stay_pos := Vector3.ZERO
# distraction task
var _task_target: Node3D = null   # lookout (PedNPC) or an on-foot officer
var _task_lure := Vector3.ZERO
var _task_phase := 0
var _task_t := 0.0
var _separated_t := 0.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	floor_snap_length = 0.3
	_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 0.8
	_col.shape = cap
	_col.position = Vector3(0, 0.4, 0)
	add_child(_col)
	model = CharacterBuilder.build_oz()
	add_child(model)
	_bark = AudioStreamPlayer3D.new()
	_bark.stream = _woofs()
	_bark.volume_db = -2.0
	_bark.unit_size = 10.0
	add_child(_bark)
	_bark_label = CharacterBuilder.label(self, "WOOF!", Vector3(0, 1.1, 0), 0.4, Color(1, 0.9, 0.4))
	_bark_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bark_label.visible = false
	add_to_group("oz")
	_last_pos = global_position


# ------------------------------------------------------------------ commands
func call_to_player() -> void:
	if mode == Mode.IN_CAR:
		return
	mode = Mode.FOLLOW
	_task_target = null
	_do_bark()
	Missions.notify("oz_called")
	if player.in_vehicle != null and global_position.distance_to(player.global_position) > 60.0:
		board_vehicle(player.in_vehicle)


var _next_comment := 0

func _comment(line: String, reply := "") -> void:
	if Time.get_ticks_msec() >= _next_comment:
		if Missions.say_if_quiet("Oz", line) and not reply.is_empty():
			Missions.say([["Aaron", MissionData.aaron_text(reply)]])
		_next_comment = Time.get_ticks_msec() + 10000


func toggle_stay() -> void:
	if mode == Mode.IN_CAR:
		return
	if mode == Mode.STAY:
		mode = Mode.FOLLOW
		player.hint.emit("Oz: following")
		_comment("Ope. You had me at walk.", "oz.walk")
	else:
		mode = Mode.STAY
		_stay_pos = global_position
		player.hint.emit("Oz: waiting here (Q to call)")
		_comment("Fine. I'll just guard this exact spot here.")


func distract_nearest() -> void:
	if mode == Mode.IN_CAR:
		return
	var best: Node3D = null
	var best_d := GameConfig.DOG_DISTRACT_RANGE
	var busy_cops := 0
	var errand := Missions.current_step_id() in ["distract", "grab"]
	for n in get_tree().get_nodes_in_group("distractable"):
		var npc := n as PedNPC
		if npc == null or npc is InteriorNPC:
			continue   # people indoors are behind walls: Oz cannot reach them
		if errand and npc.role == "lookout" and npc.global_position.distance_to(player.global_position) < GameConfig.DOG_DISTRACT_RANGE:
			best = npc   # the job is the lookout, whoever else is strolling past
			best_d = -1.0
			continue
		var d := npc.global_position.distance_to(player.global_position)
		if d < best_d:
			best = npc
			best_d = d
	# On-foot officers are fair game too: the nearest target wins, lookout or cop.
	for n in get_tree().get_nodes_in_group("officers"):
		var cop := n as Node3D
		if cop == null or not cop.has_method("can_be_distracted"):
			continue
		if not cop.call("can_be_distracted"):
			busy_cops += 1
			continue
		var d2 := cop.global_position.distance_to(player.global_position)
		if d2 < best_d:
			best = cop
			best_d = d2
	if best == null:
		_do_bark()
		player.hint.emit("Oz needs a breather. Try again in a moment." if busy_cops > 0 else "Nothing to distract nearby. Oz barks at nothing.")
		return
	_task_lure = _officer_lure(best) if best.is_in_group("officers") else GameConfig.loc("lure")
	_task_target = best
	_task_phase = 0
	_task_t = 0.0
	mode = Mode.TASK
	_path = PackedVector3Array()


func bark_only() -> void:
	_do_bark()


## Recorded woofs (CC0, see assets/audio/oz), alternating so he never repeats himself exactly.
static func _woofs() -> AudioStreamRandomizer:
	var mix := AudioStreamRandomizer.new()
	mix.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for i in [1, 2]:
		mix.add_stream(-1, load("res://assets/audio/oz/woof%d.wav" % i))
	return mix


func _do_bark() -> void:
	_bark.pitch_scale = randf_range(0.9, 1.1)
	_bark.play()
	_bark_t = 0.8
	_bark_label.visible = true


# ---------------------------------------------------------------- vehicle
func board_vehicle(v: Vehicle) -> bool:
	if mode == Mode.IN_CAR:
		return true
	if global_position.distance_to(v.global_position) > GameConfig.DOG_BOARD_RANGE:
		player.hint.emit("Oz is too far. Press Q to call him.")
		return false
	vehicle = v
	mode = Mode.IN_CAR
	_comment("Shotgun. And crack the window a smidge, would ya.", "oz.window")
	_col.disabled = true
	velocity = Vector3.ZERO
	reparent(v.passenger_seat, false)
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	model.rotation = Vector3.ZERO
	return true


func leave_vehicle(v: Vehicle) -> void:
	if mode != Mode.IN_CAR:
		return
	var spot := v.find_exit_point(0.3, 1.0)
	# prefer the passenger side, if free
	var side := v.global_position + v.global_transform.basis.x * 2.3 + Vector3(0, 0.2, 0)
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(side + Vector3(0, 1, 0), side + Vector3(0, -2, 0), 1)
	if not space.intersect_ray(ray).is_empty():
		var sh := SphereShape3D.new()
		sh.radius = 0.3
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sh
		q.transform = Transform3D(Basis.IDENTITY, side + Vector3(0, 0.6, 0))
		q.collision_mask = 1 | 4
		if space.intersect_shape(q, 1).is_empty():
			spot = side
	reparent(world_root if world_root else get_tree().current_scene, false)
	global_position = spot
	reset_physics_interpolation()
	rotation = Vector3.ZERO
	_col.disabled = false
	vehicle = null
	mode = Mode.FOLLOW
	_last_pos = global_position


# ----------------------------------------------------------------- movement
func _physics_process(delta: float) -> void:
	_anim_t += delta
	if _bark_t > 0.0:
		_bark_t -= delta
		if _bark_t <= 0.0:
			_bark_label.visible = false
	if player == null:
		return
	match mode:
		Mode.IN_CAR:
			CharacterBuilder.animate(model, 0.0, _anim_t)
			return
		Mode.FOLLOW:
			_follow(delta)
		Mode.STAY:
			_move_to(_stay_pos, GameConfig.DOG_WALK_SPEED, delta, 0.8)
		Mode.TASK:
			_task(delta)
	_recover(delta)


func _follow(delta: float) -> void:
	var pp := player.global_position
	var d := global_position.distance_to(pp)
	if player.in_vehicle != null:
		# runs for the car and hops in when close; far away he is warped in
		if d < 4.5:
			board_vehicle(player.in_vehicle)
			return
		if d > GameConfig.DOG_TELEPORT_DISTANCE:
			_separated_t += delta
			if _separated_t > 3.0:
				_separated_t = 0.0
				global_position = player.in_vehicle.global_position
				board_vehicle(player.in_vehicle)
			return
	if d > GameConfig.DOG_TELEPORT_DISTANCE and player.in_vehicle == null:
		_warp_near_player()
		return
	if d > GameConfig.DOG_FOLLOW_DISTANCE:
		var spd := lerpf(GameConfig.DOG_WALK_SPEED + 1.0, GameConfig.DOG_RUN_SPEED, smoothstep(5.0, 10.0, d))
		_move_to(pp, spd, delta, GameConfig.DOG_FOLLOW_DISTANCE - 0.6)
	else:
		_idle(delta)


func _task(delta: float) -> void:
	if _task_target == null or not is_instance_valid(_task_target):
		mode = Mode.FOLLOW
		return
	_task_t += delta
	if _task_phase == 0:
		if _move_to(_task_target.global_position, GameConfig.DOG_RUN_SPEED, delta, 2.2) or _task_t > 8.0:
			_do_bark()
			var cop := _task_target.is_in_group("officers")
			_task_target.call("distract", self, _task_lure, GameConfig.OFFICER_DISTRACT_TIME if cop else GameConfig.DISTRACT_DURATION)
			if not _task_target.call("is_distracted"):   # he got hit, left or was already busy
				mode = Mode.FOLLOW
				_task_target = null
				return
			if cop:
				player.hint.emit("Oz barks! An officer chases after him.")
			_task_phase = 1
			_task_t = 0.0
	else:
		_move_to(_task_lure, GameConfig.DOG_RUN_SPEED, delta, 1.5)
		if _task_t > 2.0 and int(_task_t * 2.0) % 4 == 0 and not _bark.playing:
			_do_bark()
		var limit := GameConfig.OFFICER_DISTRACT_TIME if _task_target.is_in_group("officers") else GameConfig.DISTRACT_DURATION
		if _task_t > limit or not _task_target.call("is_distracted"):
			mode = Mode.FOLLOW
			_task_target = null


## A point on the navmesh well away from Aaron, on the side of the officer that is open.
func _officer_lure(cop: Node3D) -> Vector3:
	var away := cop.global_position - player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
	var best := cop.global_position
	var best_d := -1.0
	for turn in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var raw: Vector3 = cop.global_position + away.rotated(Vector3.UP, turn) * GameConfig.OFFICER_LURE_DISTANCE
		var p: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw) if nav_map.is_valid() else raw
		var score := p.distance_to(player.global_position)
		if p.distance_to(cop.global_position) > 5.0 and score > best_d:
			best = p
			best_d = score
	return best


## Moves toward dest using the navmesh. Returns true when within `stop` meters.
func _move_to(dest: Vector3, spd: float, delta: float, stop: float) -> bool:
	var flat := Vector3(dest.x - global_position.x, 0, dest.z - global_position.z)
	if flat.length() <= stop:
		_idle(delta)
		return true
	_repath_t -= delta
	if _repath_t <= 0.0 or _path.is_empty():
		_repath_t = 0.22
		_path = NavigationServer3D.map_get_path(nav_map, global_position, dest, true) if nav_map.is_valid() else PackedVector3Array()
		_waypoint = 0
	# Only advance along the path. Revisiting the start makes Oz double back.
	var dir := flat.normalized()
	while _waypoint < _path.size():
		var offset := _path[_waypoint] - global_position
		offset.y = 0.0
		if offset.length() > 0.65:
			dir = offset.normalized()
			break
		_waypoint += 1
	var approach := minf(spd, sqrt(30.0 * (flat.length() - stop)))
	var motion := Vector3(velocity.x, 0, velocity.z).move_toward(dir * approach, 18.0 * delta)
	velocity.x = motion.x
	velocity.z = motion.z
	if not is_on_floor():
		velocity.y -= GameConfig.GRAVITY * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	if motion.length() > 0.2:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-motion.x, -motion.z), 1.0 - exp(-10.0 * delta))
	CharacterBuilder.animate(model, Vector2(velocity.x, velocity.z).length(), _anim_t)
	return false


func _idle(delta: float) -> void:
	_repath_t = 0.0
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	if not is_on_floor():
		velocity.y -= GameConfig.GRAVITY * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	CharacterBuilder.animate(model, Vector2(velocity.x, velocity.z).length(), _anim_t)
	if mode == Mode.FOLLOW and player != null:
		var to := player.global_position - global_position
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-to.x, -to.z), clampf(4.0 * delta, 0.0, 1.0))


## If Oz wants to move but isn't getting anywhere, warp him next to Aaron.
func _recover(delta: float) -> void:
	var wants_move := Vector2(velocity.x, velocity.z).length() > 1.0
	if wants_move and global_position.distance_to(_last_pos) < 0.05:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
	_last_pos = global_position
	if _stuck_t > GameConfig.DOG_STUCK_SECONDS:
		_stuck_t = 0.0
		_path = PackedVector3Array()
		if mode == Mode.FOLLOW:
			_warp_near_player()
		else:
			mode = Mode.FOLLOW
			_warp_near_player()


func _warp_near_player() -> void:
	var pp := player.global_position
	var base := pp - Vector3(0, 0, 0)
	var spot := base + Vector3(1.5, 0, 1.5)
	if nav_map.is_valid():
		spot = NavigationServer3D.map_get_closest_point(nav_map, base + Vector3(1.8, 0, 1.8))
	global_position = spot + Vector3(0, 0.1, 0)
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_path = PackedVector3Array()


## Puts Oz at `pos` waiting (used by the tutorial).
func wait_at(pos: Vector3) -> void:
	if mode == Mode.IN_CAR and vehicle != null:
		leave_vehicle(vehicle)
	mode = Mode.STAY
	global_position = pos + Vector3(0, 0.1, 0)
	reset_physics_interpolation()
	_stay_pos = pos
	velocity = Vector3.ZERO
	_path = PackedVector3Array()


func place_near(pos: Vector3) -> void:
	if mode == Mode.IN_CAR and vehicle != null:
		var v := vehicle
		leave_vehicle(v)
	mode = Mode.FOLLOW
	global_position = pos + Vector3(1.2, 0.1, 1.2)
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_path = PackedVector3Array()
