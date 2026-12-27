class_name DogCompanion
extends CharacterBody3D
## Oz the pug. Follows, waits, comes when called, distracts NPCs by barking,
## rides in the passenger seat, jumps with his own little parachute, and only ever teleports when he
## is far away and off camera.
## He cannot die; nothing in the game damages him.

enum Mode { FOLLOW, STAY, TASK, IN_CAR, CHUTE }

const GALLOP := 9.2        # faster than Aaron's sprint, so he closes the gap
const HOP_IN := 0.4        # seconds for the leap into a seat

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
# following
var _crumbs: Array[Vector3] = []   # where Aaron has been, for getting round what is between them
var _scramble := Vault.new()
# hopping into a seat (in the ride's own space, so a moving car carries him) and back out
var _ride_t := -1.0
var _ride_run := 0.0
var _ride_from := Vector3.ZERO
var _ride_door := Vector3.ZERO
var _ride_seat := Vector3.ZERO
var _out_t := -1.0
var _out_from := Vector3.ZERO
var _out_to := Vector3.ZERO
# the jump
var _air_t := 0.0
var _land_t := -1.0
var _air_vel := Vector3.ZERO
var _chute: Node3D
var _canopy: Node3D
var _goggles: Node3D
var _open := 0.0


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
	if mode == Mode.IN_CAR or mode == Mode.CHUTE:
		return
	mode = Mode.FOLLOW
	_task_target = null
	_do_bark()
	_start_trick("hop", 0.8)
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
	if mode == Mode.IN_CAR or mode == Mode.CHUTE:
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
	if mode == Mode.IN_CAR or mode == Mode.CHUTE:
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


# ------------------------------------------------------------------ tricks
var _trick := ""
var _trick_t := 0.0
var _trick_len := 1.0
var _trick_wait := 3.0


func celebrate() -> void:
	if mode != Mode.IN_CAR and mode != Mode.CHUTE:
		_start_trick("spin", 1.4)


func _start_trick(trick: String, seconds: float) -> void:
	_trick = trick
	_trick_t = 0.0
	_trick_len = seconds


## Lays a trick or an idle habit over the walk pose CharacterBuilder.animate just wrote.
func _tricks(delta: float, speed: float) -> void:
	var parts: Dictionary = model.get_meta("parts", {})
	if parts.is_empty():
		return
	var body := parts["body"] as Node3D
	var head := parts["head"] as Node3D
	var tail := parts["tail"] as Node3D
	body.rotation.y = 0.0
	head.rotation.y = 0.0
	if mode == Mode.IN_CAR:
		head.rotation.y = sin(_anim_t * 0.9) * 0.55   # watching the scenery
		tail.rotation.y = sin(_anim_t * 11.0) * 0.6
		return
	if speed > 0.4 and _trick != "hop":
		_trick = ""
		return
	if player != null and global_position.distance_to(player.global_position) < 3.5:
		tail.rotation.y = sin(_anim_t * 17.0) * 0.75   # happy to be here
	if _trick == "":
		_trick_wait -= delta
		if _trick_wait > 0.0:
			if mode == Mode.STAY:
				_sit_pose(parts, 1.0)
			return
		_trick_wait = randf_range(3.0, 7.0)
		var pick: Array = [["sniff", 2.6], ["sit", 4.0], ["sniff", 2.0], ["spin", 1.4], ["hop", 0.8], ["roll", 1.6], ["tilt", 1.8]].pick_random()
		_start_trick(pick[0], pick[1])
	_trick_t += delta
	if _trick_t >= _trick_len:
		_trick = ""
		return
	var k := _trick_t / _trick_len
	var ease_in := clampf(minf(_trick_t, _trick_len - _trick_t) * 4.0, 0.0, 1.0)
	match _trick:
		"hop":
			body.position.y += absf(sin(k * TAU)) * 0.22
			body.rotation.x = sin(k * TAU * 2.0) * 0.2
		"spin":
			body.rotation.y = k * TAU
			body.position.y += absf(sin(k * TAU * 2.0)) * 0.04
		"sniff":
			body.rotation.x = -0.2 * ease_in
			head.rotation.x = -0.55 * ease_in + sin(_anim_t * 14.0) * 0.05
			head.rotation.y = sin(_anim_t * 3.0) * 0.45 * ease_in
		"sit":
			_sit_pose(parts, ease_in)
		"roll":
			body.rotation.z = smoothstep(0.15, 0.85, k) * TAU
			body.position.y -= 0.08 * ease_in
			for i in 4:
				(parts["leg%d" % i] as Node3D).rotation.x = sin(_anim_t * 16.0 + i * 1.7) * 0.6 * ease_in
		"tilt":
			head.rotation.z = 0.45 * ease_in


func _sit_pose(parts: Dictionary, w: float) -> void:
	var body := parts["body"] as Node3D
	body.rotation.x = 0.55 * w
	body.position.y -= 0.09 * w
	(parts["head"] as Node3D).rotation.x -= 0.4 * w
	for i in 2:
		(parts["leg%d" % i] as Node3D).rotation.x = -0.55 * w
		(parts["leg%d" % (i + 2)] as Node3D).rotation.x = 0.85 * w
		(parts["knee%d" % (i + 2)] as Node3D).rotation.x = 0.25 * w


# ---------------------------------------------------------------- vehicle
func board_vehicle(v: Vehicle) -> bool:
	if mode == Mode.IN_CAR:
		return true
	if mode == Mode.CHUTE:
		return false
	if global_position.distance_to(v.global_position) > GameConfig.DOG_BOARD_RANGE:
		player.hint.emit("Oz is too far. Press Q to call him.")
		return false
	vehicle = v
	_comment("Shotgun. And crack the window a smidge, would ya.", "oz.window")
	var side := v.global_basis.x.normalized()
	_ride(v.passenger_seat, Vector3.ZERO, v.global_position + side * 1.5 + Vector3(0, 0.05, 0))
	CarDoor.swing(v, v.body_color, _ride_run + HOP_IN).scale.x = -1.0   # the passenger door, for him
	return true


## Oz flies co-pilot, head out the window.
func board_aircraft(a: Node3D) -> bool:
	if mode == Mode.IN_CAR:
		return true
	if mode == Mode.CHUTE:
		return false
	if mode == Mode.STAY or global_position.distance_to(a.global_position) > 30.0:
		player.hint.emit("Oz stays on the ground. Press Q to call him first.")
		return false
	var seat := Vector3(0.56, 1.42, -0.9) if a.get("kind") == "plane" else Vector3(0.78, 1.1, -0.7)
	_ride(a, seat, a.global_position + a.global_basis.x * 1.7 + Vector3(0, 0.05, 0))
	return true


## He belongs to the ride at once; what you see is him running to the door and leaping in.
func _ride(seat_owner: Node3D, seat: Vector3, door: Vector3) -> void:
	var start := global_position
	_cancel_moves()
	mode = Mode.IN_CAR
	_col.disabled = true
	velocity = Vector3.ZERO
	reparent(seat_owner, false)
	_ride_from = seat_owner.to_local(start)
	_ride_door = seat_owner.to_local(door)
	_ride_seat = seat
	_ride_run = clampf(_ride_from.distance_to(_ride_door) / GALLOP, 0.05, 1.4)
	_ride_t = 0.0
	position = _ride_from
	rotation = Vector3.ZERO
	reset_physics_interpolation()


func _riding(delta: float) -> void:
	if _ride_t < 0.0:
		CharacterBuilder.animate(model, 0.0, _anim_t)
		_tricks(delta, 0.0)
		return
	_ride_t += delta
	var k := clampf((_ride_t - _ride_run) / HOP_IN, 0.0, 1.0)
	var ahead := _ride_door - _ride_from if _ride_t < _ride_run else _ride_seat - _ride_door
	model.rotation = Vector3(0, atan2(-ahead.x, -ahead.z), 0)
	if _ride_t < _ride_run:
		position = _ride_from.lerp(_ride_door, _ride_t / _ride_run)
		CharacterBuilder.animate(model, 7.0, _anim_t)
	else:
		position = _ride_door.lerp(_ride_seat, k) + Vector3.UP * sin(k * PI) * 0.55
		CharacterBuilder.animate(model, 2.0, _anim_t, true)
		model.rotation.x = cos(k * PI) * 0.5   # nose up going over the sill, down landing
	if k >= 1.0:
		_ride_t = -1.0
		position = _ride_seat
		model.rotation = Vector3.ZERO


## Out again beside Aaron, or after him on his own parachute.
func leave_aircraft(jumping: bool) -> void:
	if mode != Mode.IN_CAR or vehicle != null:
		return
	if jumping:
		_bail()
	else:
		_hop_out(player.global_position + player.global_basis.x * 0.9 + Vector3(0, 0.05, 0.4))


## Teleport beside `at`, for checkpoints and arrests: nobody is watching those.
func land_beside(at: Vector3) -> void:
	_cancel_moves()
	_to_world()
	global_position = at + Vector3(0.9, 0.2, 0.4)
	reset_physics_interpolation()
	_col.disabled = false
	vehicle = null
	mode = Mode.FOLLOW
	_last_pos = global_position


func _to_world() -> void:
	var home: Node = world_root if world_root else get_tree().current_scene
	if get_parent() != home:
		reparent(home, false)
	rotation = Vector3.ZERO


## Drops whatever leap or jump was under way.
func _cancel_moves() -> void:
	_ride_t = -1.0
	_out_t = -1.0
	_crumbs.clear()
	_scramble.cancel()
	_stow_chute()
	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO


func _hop_out(spot: Vector3) -> void:
	var from := global_position
	_cancel_moves()
	_to_world()
	global_position = from
	reset_physics_interpolation()
	_out_from = from
	_out_to = spot
	_out_t = 0.0
	_col.disabled = true
	velocity = Vector3.ZERO
	vehicle = null
	mode = Mode.FOLLOW
	_last_pos = spot


func _hopping_out(delta: float) -> void:
	_out_t += delta
	var k := clampf(_out_t / 0.5, 0.0, 1.0)
	global_position = _out_from.lerp(_out_to, k) + Vector3.UP * sin(k * PI) * 0.5
	var d := _out_to - _out_from
	model.rotation = Vector3(cos(k * PI) * 0.45, atan2(-d.x, -d.z), 0)
	CharacterBuilder.animate(model, 2.0, _anim_t, true)
	if k >= 1.0:
		_out_t = -1.0
		_col.disabled = false
		model.rotation.x = 0.0
		_start_trick("hop", 0.7)


func leave_vehicle(v: Vehicle) -> void:
	if mode != Mode.IN_CAR:
		return
	var spot := v.find_exit_point(0.3, 1.0)
	# prefer the passenger side, if free
	var side := v.global_position + v.global_transform.basis.x * 2.3 + Vector3(0, 0.2, 0)
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(side + Vector3(0, 1, 0), side + Vector3(0, -2, 0), 1)
	var ground := space.intersect_ray(ray)
	if not ground.is_empty():
		var sh := SphereShape3D.new()
		sh.radius = 0.3
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sh
		q.transform = Transform3D(Basis.IDENTITY, side + Vector3(0, 0.6, 0))
		q.collision_mask = 1 | 4
		if space.intersect_shape(q, 1).is_empty():
			spot = Vector3(side.x, (ground["position"] as Vector3).y + 0.02, side.z)
	CarDoor.swing(v, v.body_color, 0.5).scale.x = -1.0
	_hop_out(spot)


# ---------------------------------------------------------------- the jump
## Over the side a beat after Aaron, goggles down, on a canopy of his own.
func _bail() -> void:
	var craft := get_parent() as Node3D
	var carried: Vector3 = craft.get("velocity") if craft != null and craft.get("velocity") != null else Vector3.ZERO
	mode = Mode.CHUTE
	_air_t = 0.0
	_land_t = -1.0
	_open = 0.0
	_ride_t = -1.0
	_air_vel = Vector3(carried.x * 0.6, minf(carried.y, 0.0), carried.z * 0.6)
	_wear_goggles()


func _wear_goggles() -> void:
	if _goggles != null:
		return
	var head: Node3D = model.get_meta("parts")["head"]
	_goggles = Node3D.new()
	_goggles.name = "Goggles"
	head.add_child(_goggles)
	var rim := CharacterBuilder.mat(Color(0.06, 0.05, 0.05), 0.4)
	var lens := CharacterBuilder.mat(Color(0.55, 0.78, 0.9, 0.55), 0.05)
	lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for s in [-1.0, 1.0]:
		CharacterBuilder.mesh(_goggles, CharacterBuilder.torus(0.052, 0.072), Vector3(s * 0.1, 0.05, -0.235), rim, Vector3(PI / 2.0, 0, 0))
		CharacterBuilder.mesh(_goggles, CharacterBuilder.cyl(0.055, 0.055, 0.008, 14), Vector3(s * 0.1, 0.05, -0.237), lens, Vector3(PI / 2.0, 0, 0))
	CharacterBuilder.mesh(_goggles, CharacterBuilder.box(Vector3(0.06, 0.018, 0.018)), Vector3(0, 0.055, -0.24), rim)
	CharacterBuilder.mesh(_goggles, CharacterBuilder.torus(0.19, 0.212), Vector3(0, 0.05, -0.04), rim, Vector3(0.05, 0, 0))


func _stow_chute() -> void:
	if _chute != null:
		_chute.queue_free()
		_chute = null
	if _goggles != null:
		_goggles.queue_free()
		_goggles = null


func _jumping(delta: float) -> void:
	_air_t += delta
	var parts: Dictionary = model.get_meta("parts")
	if get_parent() != (world_root if world_root else get_tree().current_scene):
		# a moment on the sill, gathering his nerve
		CharacterBuilder.animate(model, 0.0, _anim_t)
		model.rotation.z = sin(_air_t * 30.0) * 0.12
		if _air_t > 0.55:
			var from := global_position
			var out := global_basis.x.normalized()
			_to_world()
			global_position = from
			reset_physics_interpolation()
			_air_vel += out * 3.0 + Vector3.UP * 2.0
			_col.disabled = false
		return
	if _land_t >= 0.0:
		_touchdown(delta)
		return
	var under := player.chute != null and player.chute.active
	var fwd := player.model.global_basis.z * -1.0
	var aim := player.global_position - fwd * 1.6 + player.model.global_basis.x * 2.0
	var flat := Vector3(aim.x - global_position.x, 0, aim.z - global_position.z)
	var follow := (flat * 0.9).limit_length(14.0) + (Vector3(player.velocity.x, 0, player.velocity.z) if under else Vector3.ZERO)
	var h := Vector3(_air_vel.x, 0, _air_vel.z).move_toward(follow, (12.0 if _open > 0.5 else 3.0) * delta)
	var vy := _air_vel.y
	if _chute == null and (_air_t > 1.35 or (_air_t > 0.8 and _height() < 6.0)):
		_open_chute()
	if _chute == null:
		vy = move_toward(vy, -18.0, 12.0 * delta)
		model.rotation = Vector3(sin(_anim_t * 9.0) * 0.35, atan2(-h.x, -h.z) if h.length() > 1.0 else model.rotation.y, sin(_anim_t * 13.0) * 0.3)
		for i in 4:
			(parts["leg%d" % i] as Node3D).rotation.x = sin(_anim_t * 22.0 + i * 1.9) * 0.9
	else:
		_open = move_toward(_open, 1.0, 2.8 * delta)
		# holds station a little above Aaron, so he arrives just after him
		var sink := clampf((player.global_position.y + 1.6 - global_position.y) * 1.1, -11.0, -1.6) if under else -3.6
		vy = move_toward(vy, sink, (22.0 if vy < sink else 6.0) * delta)
		var swing := sin(_air_t * 3.1) * 0.28 + sin(_air_t * 1.7) * 0.1
		var yaw := atan2(-h.x, -h.z) if h.length() > 1.0 else model.rotation.y
		var pivot := Vector3(0, 1.9, 0)
		var lean := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, swing)
		model.transform = Transform3D(lean, pivot + lean * -pivot)
		_chute.transform = Transform3D(lean.scaled_local(Vector3.ONE * 0.3), pivot + lean * (-pivot + Vector3(0, 0.3, 0)))
		var u := _open * _open * (3.0 - 2.0 * _open)
		_canopy.scale = Vector3(0.15 + 0.85 * u, 0.4 + 0.6 * u, 0.5 + 0.5 * u)
		for i in 4:   # dangling, paddling now and then
			(parts["leg%d" % i] as Node3D).rotation.x = -0.25 + sin(_anim_t * 6.0 + i * 1.6) * 0.25
	_air_vel = Vector3(h.x, vy, h.z)
	velocity = _air_vel
	if not _col.disabled:
		move_and_slide()
	global_position = Aircraft.keep_over_land(global_position)
	if is_on_floor() and _air_t > 0.7:
		_land_t = 0.0
		velocity = Vector3.ZERO
		model.position = Vector3.ZERO
	elif _air_t > 45.0 or global_position.y < -3.0:
		land_beside(player.global_position)


func _height() -> float:
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3(0, -40, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return 40.0 if hit.is_empty() else global_position.y - (hit["position"] as Vector3).y


func _open_chute() -> void:
	_chute = Node3D.new()
	add_child(_chute)
	_canopy = Node3D.new()
	_canopy.position.y = 5.2
	_chute.add_child(_canopy)
	FieldKit.parachute(_chute, _canopy)
	_air_vel.y = maxf(_air_vel.y, -8.0)


## Nose over tail, a shake that goes right down to the curl, and the canopy folding up behind him.
func _touchdown(delta: float) -> void:
	_land_t += delta
	var yaw := model.rotation.y
	if _chute != null:
		var k := clampf(_land_t / 1.0, 0.0, 1.0)
		_chute.position = Vector3(0, 0.3 - 0.25 * k, 0.5 * k)
		_chute.rotation = Vector3(1.4 * k, yaw, 0)
		_chute.scale = Vector3(0.3, 0.3 * (1.0 - 0.93 * k), 0.3)
		for line in _chute.get_children():
			if line != _canopy:
				(line as Node3D).visible = false
		_canopy.position.y = 5.2 * (1.0 - 0.9 * k)
	CharacterBuilder.animate(model, 0.0, _anim_t)
	if _land_t < 0.55:
		var t := _land_t / 0.55
		model.rotation = Vector3(-t * TAU, yaw, 0)
		model.position.y = sin(t * PI) * 0.45
	elif _land_t < 1.35:
		var fade := 1.0 - (_land_t - 0.55) / 0.8
		model.position = Vector3.ZERO
		model.rotation = Vector3(0, yaw, sin(_land_t * 38.0) * 0.4 * fade)
	else:
		_stow_chute()
		model.position = Vector3.ZERO
		model.rotation = Vector3(0, yaw, 0)
		mode = Mode.FOLLOW
		_last_pos = global_position
		_do_bark()


# ----------------------------------------------------------------- movement
func _physics_process(delta: float) -> void:
	_anim_t += delta
	if _bark_t > 0.0:
		_bark_t -= delta
		if _bark_t <= 0.0:
			_bark_label.visible = false
	if player == null:
		return
	if _out_t >= 0.0:
		_hopping_out(delta)
		return
	if _scramble.active:
		_scrambling(delta)
		return
	match mode:
		Mode.IN_CAR:
			_riding(delta)
			return
		Mode.CHUTE:
			_jumping(delta)
			return
		Mode.FOLLOW:
			_follow(delta)
		Mode.STAY:
			_move_to(_stay_pos, GameConfig.DOG_WALK_SPEED, delta, 0.8)
		Mode.TASK:
			_task(delta)
	_tricks(delta, Vector2(velocity.x, velocity.z).length())
	_recover(delta)


func _follow(delta: float) -> void:
	var pp := player.global_position
	var d := global_position.distance_to(pp)
	if player.in_vehicle != null:
		# runs for the car and hops in; far away and unseen he is simply there
		if d < 9.0:
			board_vehicle(player.in_vehicle)
			return
		if d > GameConfig.DOG_TELEPORT_DISTANCE and not _seen(global_position):
			_separated_t += delta
			if _separated_t > 3.0:
				_separated_t = 0.0
				global_position = player.in_vehicle.global_position
				board_vehicle(player.in_vehicle)
			return
	elif d > GameConfig.DOG_TELEPORT_DISTANCE and (not _seen(global_position) or d > 110.0):
		_warp_near_player()
		return
	_drop_crumbs()
	if d > GameConfig.DOG_FOLLOW_DISTANCE:
		var next := _next_crumb()
		var spd := lerpf(GameConfig.DOG_WALK_SPEED + 1.0, GALLOP, smoothstep(5.0, 10.0, d))
		var round_about := next != pp
		_move_to(next, spd, delta, 0.3 if round_about else GameConfig.DOG_FOLLOW_DISTANCE - 0.6, round_about, round_about)
	else:
		_crumbs.clear()
		_idle(delta)


func _drop_crumbs() -> void:
	if player.in_vehicle != null or player.flying != null or not player.is_on_floor():
		return
	var at := player.global_position
	if _crumbs.is_empty() or _crumbs[-1].distance_to(at) > 0.8:
		_crumbs.append(at)
		if _crumbs.size() > 90:
			_crumbs.pop_front()


## Straight at Aaron when the way is open, otherwise along the way Aaron went.
func _next_crumb() -> Vector3:
	if _clear_to(player.global_position):
		_crumbs.clear()
		return player.global_position
	while _crumbs.size() > 1 and (Vector2(_crumbs[0].x - global_position.x, _crumbs[0].z - global_position.z).length() < 0.7 or _clear_to(_crumbs[1])):
		_crumbs.pop_front()
	return player.global_position if _crumbs.is_empty() else _crumbs[0]


func _clear_to(p: Vector3) -> bool:
	for h in [0.3, 0.6]:
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, h, 0), p + Vector3(0, h, 0), 1)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return false
	return true


## Something in the way that Aaron went over: up and over it too, or a little hop for a kerb.
func _try_scramble(dir: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.25, 0), global_position + Vector3(0, 0.25, 0) + dir * 0.7, 1)
	var space := get_world_3d().direct_space_state
	var low := space.intersect_ray(q)
	if low.is_empty() or low["collider"] is CharacterBody3D or absf((low["normal"] as Vector3).y) > 0.4:
		return
	if _scramble.plan(self, dir):
		_col.disabled = true
		velocity = Vector3.ZERO
		return
	q.from.y += 0.25
	q.to.y += 0.25
	if space.intersect_ray(q).is_empty() and is_on_floor():
		velocity.y = 3.8


func _scrambling(delta: float) -> void:
	var before := global_position
	global_position = _scramble.step(delta)
	CharacterBuilder.animate(model, 5.0, _anim_t, true)
	model.rotation.x = clampf((global_position.y - before.y) * 8.0, -0.55, 0.7)
	if not _scramble.active:
		model.rotation.x = 0.0
		_col.disabled = false


## True when the camera could see a dog standing at `p`.
func _seen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(p) < 110.0 and cam.is_position_in_frustum(p + Vector3(0, 0.4, 0))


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


## Moves toward dest using the navmesh. Returns true when within `stop` meters. He builds up speed and
## swings round corners in arcs. `direct` skips the navmesh; `through` does not slow for the point.
func _move_to(dest: Vector3, spd: float, delta: float, stop: float, direct := false, through := false) -> bool:
	var flat := Vector3(dest.x - global_position.x, 0, dest.z - global_position.z)
	if flat.length() <= stop:
		_idle(delta)
		return true
	_repath_t -= delta
	if _repath_t <= 0.0 or _path.is_empty():
		_repath_t = 0.22
		# beyond the navmesh (the airfields, Minneapolis) the path would stop at its edge: run straight
		_path = NavigationServer3D.map_get_path(nav_map, global_position, dest, true) if nav_map.is_valid() and not direct and _meshed(dest) else PackedVector3Array()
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
	var approach := spd if through else minf(spd, sqrt(30.0 * (flat.length() - stop)))
	var now := Vector2(velocity.x, velocity.z)
	var want := Vector2(dir.x, dir.z)
	var pace := move_toward(now.length(), approach, (13.0 if approach > now.length() else 24.0) * delta)
	var heading := want.angle() if now.length() < 1.0 else rotate_toward(now.angle(), want.angle(), 8.0 * delta)
	var motion := Vector3(cos(heading), 0, sin(heading)) * pace
	velocity.x = motion.x
	velocity.z = motion.z
	if not is_on_floor():
		velocity.y -= GameConfig.GRAVITY * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	if motion.length() > 0.5 or is_on_wall():
		_try_scramble(dir)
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
		mode = Mode.FOLLOW
		if not _seen(global_position):
			_warp_near_player()


## True where the navmesh actually reaches `p`.
func _meshed(p: Vector3) -> bool:
	var q := NavigationServer3D.map_get_closest_point(nav_map, p)
	return Vector2(q.x - p.x, q.z - p.z).length() < 3.0


func _warp_near_player() -> void:
	var pp := player.global_position
	var spot := pp + Vector3(1.5, 0, 1.5)
	var cam := get_viewport().get_camera_3d()
	if cam != null:   # arrive from behind the camera and trot into the picture
		var back := Vector3(cam.global_basis.z.x, 0, cam.global_basis.z.z).normalized()
		var behind := pp + back * 8.0
		var q := PhysicsRayQueryParameters3D.create(pp + Vector3(0, 0.5, 0), behind + Vector3(0, 0.5, 0), 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			spot = behind
	if nav_map.is_valid() and _meshed(spot):
		spot = NavigationServer3D.map_get_closest_point(nav_map, spot)
	global_position = spot + Vector3(0, 0.1, 0)
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_path = PackedVector3Array()
	_crumbs.clear()


## Puts Oz at `pos` waiting (used by the tutorial).
func wait_at(pos: Vector3) -> void:
	if mode == Mode.IN_CAR and vehicle != null:
		leave_vehicle(vehicle)
	_cancel_moves()
	_to_world()
	_col.disabled = false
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
	_cancel_moves()
	_to_world()
	_col.disabled = false
	vehicle = null
	mode = Mode.FOLLOW
	global_position = pos + Vector3(1.2, 0.1, 1.2)
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_path = PackedVector3Array()
