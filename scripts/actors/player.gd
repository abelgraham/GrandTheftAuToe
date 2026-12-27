class_name Player
extends CharacterBody3D
## Aaron: on-foot movement, interaction, vehicle enter/exit.

signal vehicle_changed(seated: bool)
signal prompt_changed(text: String)
signal hint(text: String)
signal weapon_changed(id: String)
## One per trigger pull with a gun: {hit: bool, down: bool, victims: int, point: Vector3, assisted: bool}
signal shot_result(result: Dictionary)

var cam_rig: CameraRig
var dog: DogCompanion
var model: Node3D
const RIGHT_DOOR_PENALTY := 0.8
var in_vehicle: Vehicle = null:
	set(value):
		if in_vehicle == value:
			return
		in_vehicle = value
		vehicle_changed.emit(value != null)
var prompt := ""
var hold_progress := 0.0
var target: Node3D = null  # current interaction target (what the crosshair reflects)
var target_state := 0      # 0 none, 1 ready, 2 blocked
var input_enabled := true
var combat_locked := false  # inside a shop: no punching or shooting
var last_jacked: Vehicle = null   # the car most recently taken by force (Getaway job)
var aiming := false         # right mouse held with a gun: aim pose, tighter camera, slower walk
var tumble: PlayerTumble    # health, ragdoll exits and passing out
var home_spot := Vector3.ZERO
var gun: PlayerGun          # magazines, reload, recoil and the gun in his hand
const AIM_WALK_FACTOR := 0.45
var _burn_accum := 0.0
var _weight_shown := -1.0
var _eat_t := 0.0
var seated := false   # on a shop stool: stays put, input handled by the game scene
var _eat_text := ""
signal weight_changed(w: float, tier_up: bool)
signal ate(item_name: String)
signal drunk_changed(level: float)

## Intoxication 0..1 (Stoney's drinks). Wobbles steering of the feet and the camera, recovers on its
## own (DRUNK_RECOVER_PER_SEC) and faster with water, coffee and food. Not saved: a reload sobers up.
var drunk := 0.0
const DRUNK_RECOVER_PER_SEC := 1.0 / 90.0
var _drunk_t := 0.0

var _col: CollisionShape3D
var _travelled := 0.0
var _look_accum := 0.0
var _anim_t := 0.0
var _moved_sent := false
var _looked_sent := false
var _hold_target: Interactable = null
var _hold_t := 0.0
var _coyote := 0.0
var _jump_buf := 0.0
var feel: FeelFx              # footsteps, ambience, floor height

const TURN_MAX := 11.0        # rad/s: Aaron swings round instead of snapping to the stick
const ACCEL_SCALE := 0.65     # a touch of weight when setting off

# --- weapons (Fists are always owned) and the radial wheel
var weapon_id := Weapons.FISTS
var wheel_open := false
var wheel_hover := 0           # index into Weapons.ORDER currently highlighted
var wheel_vec := Vector2.ZERO  # accumulated mouse offset while the wheel is open
var _attack_cd := 0.0
var hit_marker_t := 0.0        # seconds left on the HUD hit tick
var hit_marker_down := false   # gold tick: a ped or officer went down
var aim_over_target := false   # the camera ray is over a valid target (reticle tints red)
var last_shot: Dictionary = {}
var _bloom := 0.0              # degrees of extra spread from rapid fire
var _shot_idx := 0
var _punch_t := 0.0
var _held: MeshInstance3D
const WHEEL_DEADZONE := 28.0
const WHEEL_REACH := 140.0


func _ready() -> void:
	tumble = PlayerTumble.new()
	tumble.player = self
	add_child(tumble)
	gun = PlayerGun.new()
	chute = Parachute.new()
	chute.player = self
	add_child(chute)
	chute.top_level = false
	gun.player = self
	add_child(gun)
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.3
	_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	_col.shape = cap
	_col.position = Vector3(0, 0.9, 0)
	add_child(_col)
	model = CharacterBuilder.build_aaron()
	add_child(model)
	add_to_group("player")
	_last_cash = Economy.cash
	Economy.changed.connect(_on_cash_changed)
	feel = FeelFx.new()
	feel.name = "Feel"
	add_child(feel)


# ------------------------------------------------------------ small animations
var _last_cash := 0
var _slide: Tween
var _air_t := 0.0
var _fall_speed := 0.0


## Money coming in: scoop it up, and a little dance when it is worth one.
func _on_cash_changed() -> void:
	var gain := Economy.cash - _last_cash
	_last_cash = Economy.cash
	if gain <= 0 or in_vehicle != null or not is_inside_tree() or Time.get_ticks_msec() < 4000 or _eat_t > 0.0:
		return
	UbcDriver.play(model, "Eat")
	if gain >= 20:
		get_tree().create_timer(1.1).timeout.connect(func() -> void:
			if in_vehicle == null and Vector2(velocity.x, velocity.z).length() < 0.5:
				UbcDriver.play(model, "Dance_Loop", 2.6)
				if dog:
					dog.celebrate())


const ROLL_FALL := 7.5        # m/s; a flat jump lands below this
const ROLL_COOLDOWN_MS := 4000
var _rolled_at := -ROLL_COOLDOWN_MS
const FALL_SAFE := 10.0   # m/s; an ordinary jump lands at about half this


func _tick_landing(delta: float) -> void:
	if not is_on_floor():
		_air_t += delta
		_fall_speed = -velocity.y
		return
	if _air_t > 0.45 and _fall_speed > FALL_SAFE:   # about a storey and a half: the legs stop coping
		if tumble != null:
			tumble.hurt((_fall_speed - FALL_SAFE) * 7.0)
		if cam_rig != null:
			cam_rig.add_kick(0.07, minf(0.18, (_fall_speed - FALL_SAFE) * 0.02))
		if feel != null:
			feel.play("car_door", -4.0)
		UbcDriver.play(model, "Roll", 0.9)
	elif _air_t > 0.3 and _fall_speed > 3.0:
		var flat := Vector2(velocity.x, velocity.z).length()
		# a roll is for coming off a height at pace, not something to chain by hopping down the street
		if flat > 5.0 and _fall_speed > ROLL_FALL and Time.get_ticks_msec() - _rolled_at > ROLL_COOLDOWN_MS:
			_rolled_at = Time.get_ticks_msec()
			UbcDriver.play(model, "Roll", 0.9)
		elif flat < 1.0:
			UbcDriver.play(model, "Jump_Land", 0.45)
	_air_t = 0.0


func bind_camera(rig: CameraRig) -> void:
	cam_rig = rig
	rig.looked.connect(_on_looked)


func _on_looked(rad: float) -> void:
	if Missions.current_step_id() != "look":
		return
	_look_accum += rad
	if _look_accum >= GameConfig.LOOKED_RADIANS_GOAL:
		_look_accum = 0.0
		Missions.notify("looked")


func get_speed() -> float:
	if in_vehicle:
		return absf(in_vehicle.speed)
	return Vector2(velocity.x, velocity.z).length()


var _safe_pos := Vector3.INF


func _physics_process(delta: float) -> void:
	if vault.active:
		global_position = vault.step(delta)
		if not vault.active:
			_col.disabled = false
			velocity = Vector3.ZERO if vault.climbing else Vector3(-sin(model.rotation.y), 0, -cos(model.rotation.y)) * GameConfig.WALK_SPEED
			_air_t = 0.0
			_fall_speed = 0.0
		return
	if flying != null:
		global_position = flying.global_position
		if Input.is_action_just_pressed("interact") and Engine.get_physics_frames() > flying._boarded_frame + 2:
			leave_aircraft()
		return
	if chute.active:
		_chute_fall(delta)
		return
	if not input_enabled:
		_set_aiming(false)
		return
	if in_vehicle != null:
		_set_aiming(false)
		close_wheel(false)
		target = null
		target_state = 0
		global_position = in_vehicle.global_position
		_vehicle_controls()
		return
	_update_wheel()
	_update_aim()
	_walk(delta)
	_update_combat(delta)
	_update_interaction(delta)
	_oz_controls()


func add_drunk(amount: float) -> void:
	_set_drunk(drunk + amount)


func sober_up(amount: float) -> void:
	_set_drunk(drunk - amount)


func _set_drunk(v: float) -> void:
	var before := drunk
	drunk = clampf(v, 0.0, 1.0)
	BarShop.drunk_now = drunk
	if model != null:
		model.set_meta("drunk", drunk)
	if cam_rig != null:
		cam_rig.drunk = drunk
	if not is_equal_approx(before, drunk):
		drunk_changed.emit(drunk)


func _tick_drunk(delta: float) -> void:
	if drunk <= 0.0:
		return
	_drunk_t += delta
	_set_drunk(drunk - DRUNK_RECOVER_PER_SEC * delta)


func _walk(delta: float) -> void:
	_tick_drunk(delta)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if drunk > 0.05:
		# stumbling: the intended direction drifts side to side, slower when drunker
		input = input.rotated(sin(_drunk_t * 1.7) * 0.55 * drunk + sin(_drunk_t * 0.63) * 0.25 * drunk)
		input *= 1.0 - 0.25 * drunk
	var yaw := cam_rig.yaw if cam_rig else 0.0
	var dir := Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)
	var spd := GameConfig.SPRINT_SPEED if Input.is_action_pressed("sprint") and not aiming else GameConfig.WALK_SPEED
	if aiming:
		spd = GameConfig.WALK_SPEED * AIM_WALK_FACTOR
	var want := dir * spd
	var heading := dir if dir.length() > 0.1 else Vector3(0, 0, -1).rotated(Vector3.UP, model.rotation.y)
	if Input.is_action_just_pressed("jump") and is_on_floor() and not aiming and vault.plan(self, heading):
		_col.disabled = true
		model.rotation.y = atan2(-heading.x, -heading.z)
		UbcDriver.play(model, "Jump_Start" if vault.climbing else "Jump_Loop", 0.55)
		_jump_buf = 0.0
		return
	var on_floor := is_on_floor()
	var cur := Vector2(velocity.x, velocity.z)
	var goal := Vector2(want.x, want.z)
	# braking (or reversing) is snappier than accelerating; air control is reduced
	var rate := GameConfig.AIR_ACCEL
	if on_floor:
		rate = GameConfig.GROUND_ACCEL * ACCEL_SCALE if goal.length() > cur.length() * 0.98 and goal.dot(cur) >= 0.0 else GameConfig.GROUND_DECEL
	cur = cur.move_toward(goal, rate * delta)
	velocity.x = cur.x
	velocity.z = cur.y
	_coyote = GameConfig.COYOTE_TIME if on_floor else maxf(_coyote - delta, 0.0)
	_jump_buf = GameConfig.JUMP_BUFFER if Input.is_action_just_pressed("jump") else maxf(_jump_buf - delta, 0.0)
	if on_floor and _jump_buf <= 0.0:
		velocity.y = -0.5
	elif not on_floor:
		velocity.y -= GameConfig.GRAVITY * delta
	_hop_wait = maxf(0.0, _hop_wait - delta) if on_floor else HOP_WAIT
	if _jump_buf > 0.0 and _coyote > 0.0 and (_hop_wait <= 0.0 or not on_floor):
		velocity.y = GameConfig.JUMP_VELOCITY
		_jump_buf = 0.0
		_coyote = 0.0
		floor_snap_length = 0.0
	else:
		floor_snap_length = 0.3
	# let go early for a hop; he comes down quicker than he goes up
	if velocity.y > 2.0 and Input.is_action_just_released("jump"):
		velocity.y *= 0.55
	elif not on_floor and velocity.y < 0.0 and velocity.y > -6.0:
		velocity.y -= GameConfig.GRAVITY * 0.35 * delta
	var before := global_position
	move_and_slide()
	_tick_landing(delta)
	if is_on_floor() and global_position.y > -0.3:
		_safe_pos = global_position
	elif global_position.y < -1.2 and _safe_pos != Vector3.INF:
		# never fall out of the world: go back to the last solid footing and say where it happened
		push_warning("Player fell through the floor near %s" % global_position.snappedf(0.1))
		global_position = _safe_pos + Vector3.UP * 0.2
		velocity = Vector3.ZERO
	var flat := Vector2(velocity.x, velocity.z)
	if aiming:
		model.rotation.y = lerp_angle(model.rotation.y, cam_rig.yaw, clampf(18.0 * delta, 0.0, 1.0))   # face where the camera looks
	elif flat.length() > 0.3:
		var target_yaw := atan2(-velocity.x, -velocity.z)
		var turn := angle_difference(model.rotation.y, target_yaw) * clampf(GameConfig.TURN_RESPONSE * delta, 0.0, 1.0)
		model.rotation.y += clampf(turn, -TURN_MAX * delta, TURN_MAX * delta)
	_anim_t += delta
	CharacterBuilder.animate(model, flat.length(), _anim_t, not is_on_floor())
	_apply_punch_pose()
	_apply_aim_pose()
	_burn_weight((global_position - before).length())
	_travelled += (global_position - before).length()
	if Missions.current_step_id() == "move" and _travelled >= GameConfig.MOVED_DISTANCE_GOAL:
		_travelled = 0.0
		Missions.notify("moved")
	elif Missions.current_step_id() != "move":
		_travelled = 0.0


# ---------------------------------------------------------------- interaction
func _update_interaction(delta: float) -> void:
	var best: Interactable = null
	var best_d := INF
	var best_score := INF
	for n in get_tree().get_nodes_in_group("interactables"):
		var it := n as Interactable
		if it == null or not it.is_shown():
			continue
		var d := Vector2(global_position.x - it.global_position.x, global_position.z - it.global_position.z).length()
		if d > it.radius:
			continue
		# among reachable targets, prefer what the camera is looking toward
		var score := d - 1.5 * _facing(it.global_position)
		if score < best_score:
			best = it
			best_d = d
			best_score = score
	for n in get_tree().get_nodes_in_group("aircraft"):
		var a := n as Aircraft
		if a.pilot == null and not a.wrecked and not a.airborne() and global_position.distance_to(a.global_position) < 4.5:
			var line := "[E] Fly the %s" % a.display_name
			if line != prompt:
				prompt = line
				prompt_changed.emit(line)
			if Input.is_action_just_pressed("interact"):
				enter_aircraft(a)
			return
	var veh: Vehicle = null
	if best == null or (best_d > 2.0 and best.id != "job_item"):
		veh = _nearest_vehicle()
	var text := ""
	target = null
	target_state = 0
	if veh != null and (best == null or (best_d > 2.0 and best.id != "job_item")):
		var theft := not veh.owned and not veh.stolen
		var jack := veh.occupant != null
		text = "[E] %s %s" % ["Carjack" if jack else ("Steal" if theft else "Enter"), veh.display_name]
		hold_progress = 0.0
		target = veh
		target_state = 1
		if jack and not veh.can_be_jacked():
			text = "%s is moving too fast to jack" % veh.display_name
			target_state = 2
		elif Input.is_action_just_pressed("interact"):
			if jack:
				carjack(veh)
			else:
				enter_vehicle(veh)
			if in_vehicle != null:
				return  # Entry already cleared the HUD. Discard the on-foot prompt.
	elif best != null:
		text = ("[E] " if best.available_now() else "") + best.current_prompt()
		target = best
		target_state = 1 if best.available_now() else 2
		if best.available_now():
			_handle_interactable(best, delta)
		else:
			hold_progress = 0.0
	else:
		hold_progress = 0.0
		_hold_target = null
	if text != prompt:
		prompt = text
		prompt_changed.emit(text)


## 1.0 when `pos` is straight ahead of the camera, 0 when beside or behind it.
func _facing(pos: Vector3) -> float:
	if cam_rig == null:
		return 0.0
	var fwd := Vector2(-sin(cam_rig.yaw), -cos(cam_rig.yaw))
	var to := Vector2(pos.x - global_position.x, pos.z - global_position.z)
	if to.length() < 0.01:
		return 1.0
	return maxf(0.0, fwd.dot(to.normalized()))


func _handle_interactable(it: Interactable, delta: float) -> void:
	if it.hold_time <= 0.0:
		if Input.is_action_just_pressed("interact"):
			it.trigger()
		return
	if Input.is_action_pressed("interact"):
		if _hold_target != it:
			_hold_target = it
			_hold_t = 0.0
		_hold_t += delta
		hold_progress = clampf(_hold_t / it.hold_time, 0.0, 1.0)
		if _hold_t >= it.hold_time:
			_hold_t = 0.0
			hold_progress = 0.0
			it.trigger()
	else:
		_hold_t = 0.0
		hold_progress = 0.0


func _nearest_vehicle() -> Vehicle:
	var best: Vehicle = null
	var best_d := GameConfig.ENTER_RANGE
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v == null or v.driver != null or not (v.enterable or v.occupant != null):
			continue
		var l := v.to_local(global_position)
		var d := Vector2(maxf(absf(l.x) - 0.98, 0.0), maxf(absf(l.z) - 2.35, 0.0)).length()
		if l.x > 0.0:
			d += RIGHT_DOOR_PENALTY  # the driver's door is on the left
		if d < best_d:
			best = v
			best_d = d
	return best


func _oz_controls() -> void:
	if dog == null:
		return
	if Input.is_action_just_pressed("call_oz"):
		dog.call_to_player()
	if Input.is_action_just_pressed("oz_stay"):
		dog.toggle_stay()
	if Input.is_action_just_pressed("oz_distract"):
		dog.distract_nearest()


# ------------------------------------------------------------------ vehicles
## Pulls the driver out of an occupied car: they land on the pavement beside the door, scared and
## running, and the car becomes the player's. The witnesses decide whether it becomes heat.
var _jacking := false


## Grab the door, haul them out, then slide in: a short animated beat before the car changes hands.
func carjack(v: Vehicle) -> void:
	if _jacking or not v.can_be_jacked():
		return
	_jacking = true
	input_enabled = false
	velocity = Vector3.ZERO
	var to := v.global_position - global_position
	model.rotation.y = atan2(-to.x, -to.z)
	UbcDriver.play(model, "Punch_Cross")
	_car_door_feel()
	await get_tree().create_timer(0.28).timeout
	UbcDriver.play(model, "Interact", 0.5)
	await get_tree().create_timer(0.22).timeout
	_jacking = false
	input_enabled = true
	if not is_instance_valid(v) or in_vehicle != null or not v.can_be_jacked() or global_position.distance_to(v.global_position) > 7.0:
		return
	var spot := v.find_exit_point(0.45, -1.0)
	var victim := v.eject_occupant()
	var ped := PedNPC.new()
	ped.npc_id = "jacked_%d" % Time.get_ticks_msec()
	ped.display_name = "Shaken driver"
	ped.role = "ped"
	ped.position = spot
	ped.carjack_victim = true
	if victim != null:
		victim.free()
	get_parent().add_child(ped)
	UbcDriver.play(ped.model, "Hit_Chest")   # yanked out of the seat
	ped.scare(global_position, 9.0)
	ped.say_line(NpcLines.pick("carjack_victim")["text"])
	last_jacked = v
	hint.emit("Carjacked %s!" % v.display_name)
	Wanted.commit_crime("carjacking", v.global_position, false, "the driver")
	Missions.notify("carjacked")
	enter_vehicle(v)


var flying: Aircraft = null
var vault := Vault.new()
const HOP_WAIT := 0.22
var _hop_wait := 0.0


func enter_aircraft(a: Aircraft) -> void:
	flying = a
	a.board(self)
	if dog:
		dog.board_aircraft(a)
	for security in get_tree().get_nodes_in_group("airport_security"):
		security.stolen(a)
	model.visible = false
	_col.disabled = true
	velocity = Vector3.ZERO
	cam_rig.set_target(a, true)
	target = null
	prompt = ""
	prompt_changed.emit("")
	var up := "Space climbs, Shift descends" if a.kind == "heli" else "Hold W to throttle up, Space to pull up at speed"
	hint.emit("%s. %s. E to get out." % [a.display_name.capitalize(), up])


## Steps out on the ground; in the air it is a parachute, so Aaron lands where he jumped.
func leave_aircraft() -> void:
	var a := flying
	if a == null:
		return
	flying = null
	a.pilot = null
	var spot := a.door_spot()
	var jumping := a.airborne()
	global_position = spot
	model.visible = true
	model.rotation = Vector3(0, a.rotation.y, 0)
	_col.disabled = false
	velocity = Vector3.ZERO
	if not jumping:   # he steps out aft of the wing, so from behind nothing is in the way
		cam_rig.yaw = a.rotation.y
	cam_rig.set_target(self, false)
	reset_physics_interpolation()
	if dog:
		dog.leave_aircraft(jumping)
	if jumping:
		chute.start(a.velocity, a.rotation.y)
		hint.emit("Space opens the chute. A and D turn, W dives, S brakes. Brake to land.")


var chute: Parachute


func _chute_fall(delta: float) -> void:
	var steer := Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_forward", "move_back"))
	chute.step(delta, steer, Input.is_action_just_pressed("jump"))
	model.rotation.y = chute.heading
	UbcDriver.play(model, "Jump_Loop" if chute.opened else "Jump_Start", 0.2)
	global_position = Aircraft.keep_over_land(global_position)
	if is_on_floor():
		var soft := chute.soft_landing()
		chute.stop()
		velocity = Vector3.ZERO
		UbcDriver.play(model, "Jump_Land" if soft else "Roll", 0.6 if soft else 0.9)
		if not soft:
			cam_rig.add_kick(0.05, 0.1)
			hint.emit("Rough landing. Hold S just before the ground next time.")


func enter_vehicle(v: Vehicle) -> void:
	if v is PoliceCar:
		(v as PoliceCar).hijack()
		hint.emit("You stole a police cruiser! Every cop in town wants it back.")
		Wanted.commit_crime("police_car_theft", v.global_position, true, "the police")
		Missions.notify("stole_police_car")
	elif not v.owned and not v.stolen:
		v.stolen = true
		Wanted.commit_crime("car_theft", v.global_position)
	in_vehicle = v
	v.set_driver(self, true)
	_seat_in(v)
	_col.disabled = true
	_car_door_feel()
	# open the door, step up to it from outside, duck in and drop onto the seat
	var seat_at := model.position
	var outside := Vector3(-0.95, -v.driver_seat.position.y, 0.05)
	model.position = outside
	CarDoor.swing(v, v.body_color, 0.6)
	UbcDriver.play(model, "Sitting_Enter", 0.95)
	_slide = model.create_tween()
	_slide.tween_interval(0.18)
	_slide.tween_property(model, "position", outside.lerp(seat_at, 0.55) + Vector3(0, 0.22, 0), 0.34).set_trans(Tween.TRANS_SINE)
	_slide.tween_property(model, "position", seat_at, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	velocity = Vector3.ZERO
	global_position = v.global_position
	cam_rig.set_target(v, true)
	target = null
	target_state = 0
	_hold_target = null
	_hold_t = 0.0
	hold_progress = 0.0
	prompt = ""
	prompt_changed.emit("")
	if dog:
		dog.board_vehicle(v)


## Puts Aaron's model in the left-hand driver seat (visible through the glass).
func _seat_in(v: Vehicle) -> void:
	model.get_parent().remove_child(model)
	v.driver_seat.add_child(model)
	# The model origin is at the feet. Align its pelvis with the seat cushion.
	model.position = Vector3(0, -0.94 * 0.76, 0)
	model.rotation = Vector3.ZERO
	model.scale = Vector3.ONE * 0.76
	CharacterBuilder.seat_pose(model)
	model.visible = true


func _seat_out(yaw: float) -> void:
	if _slide != null:
		_slide.kill()   # a still-running slide must not drag the standing body around
	if model.get_parent() != self:
		model.get_parent().remove_child(model)
		add_child(model)
	model.position = Vector3.ZERO
	model.scale = Vector3.ONE
	model.rotation = Vector3(0, yaw, 0)
	model.visible = true


func exit_vehicle() -> bool:
	var v := in_vehicle
	if v == null:
		return false
	if absf(v.speed) > GameConfig.EXIT_MAX_SPEED:
		tumble.bail(v)   # moving: throw yourself out and take what comes
		return true
	leave_car(v, door_spot(v))
	_car_door_feel()
	CarDoor.swing(v, v.body_color, 0.5)
	UbcDriver.play(model, "Sitting_Exit", 0.9)   # climbs out rather than appearing on his feet
	var from := to_local(v.driver_seat.global_position)   # rise out of the seat to where he stands
	from.y = 0.0
	model.position = from.limit_length(1.4)
	_slide = model.create_tween()
	_slide.tween_property(model, "position", Vector3.ZERO, 0.45).set_trans(Tween.TRANS_SINE)
	return true


func door_spot(v: Vehicle) -> Vector3:
	return _exit_spot(v)


func set_solid(on: bool) -> void:
	_col.disabled = not on


## Takes Aaron out of the seat and stands him at `spot`; the car keeps whatever speed it had.
func leave_car(v: Vehicle, spot: Vector3) -> void:
	v.set_driver(null, false)
	in_vehicle = null
	global_position = spot
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_seat_out(v.rotation.y)
	_col.disabled = false
	cam_rig.set_target(self, false)
	if dog:
		dog.leave_vehicle(v)


func _car_door_feel() -> void:
	UbcDriver.play(model, "Interact", 0.5)
	if feel:
		feel.play("car_door", -7.0)


## Where to stand after getting out: driver's side first, but only on the ground, with room for the whole
## body, and with nothing solid between the car and the spot (never through a wall, rail or into a berm).
func _exit_spot(v: Vehicle) -> Vector3:
	var space := get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.8
	var b := v.global_transform.basis
	var x := Vector3(b.x.x, 0, b.x.z).normalized()
	var z := Vector3(b.z.x, 0, b.z.z).normalized()
	var base := v.global_position
	var from := base + Vector3.UP * 1.0
	for off: Vector3 in [-x * 2.2, -x * 2.2 + z * 1.8, -x * 2.2 - z * 1.8, -x * 3.4, x * 2.2, x * 2.2 + z * 1.8,
			x * 2.2 - z * 1.8, z * 3.6, -z * 3.6, x * 3.4, -x * 1.5, x * 1.5]:
		var down := PhysicsRayQueryParameters3D.create(base + off + Vector3.UP * 1.5, base + off + Vector3.DOWN * 2.5, 1)
		down.exclude = [v.get_rid()]
		var ground := space.intersect_ray(down)
		if ground.is_empty():
			continue
		var spot: Vector3 = ground["position"]
		if spot.y < -0.2 or spot.y > maxf(base.y, 0.0) + 0.6:   # no pits, no rail or berm tops
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * 0.96)
		q.collision_mask = 1 | 4
		q.exclude = [v.get_rid()]
		if not space.intersect_shape(q, 1).is_empty():
			continue
		var los := PhysicsRayQueryParameters3D.create(from, spot + Vector3.UP * 1.0, 1)
		los.exclude = [v.get_rid()]
		if not space.intersect_ray(los).is_empty():
			continue
		return spot + Vector3.UP * 0.05
	return base + Vector3.UP * 1.6   # boxed in on every side: climb out over the roof


func _vehicle_controls() -> void:
	if Input.is_action_just_pressed("interact"):
		exit_vehicle()
	elif Input.is_action_just_pressed("reset_vehicle"):
		in_vehicle.reset_to_road()
		hint.emit("Car moved back onto the road")
	if Input.is_action_just_pressed("call_oz") and dog:
		dog.call_to_player()
	if Input.is_action_just_pressed("oz_distract") and dog:
		dog.bark_only()


## Teleports Aaron (used by checkpoints/arrest). Leaves any vehicle.
func teleport_to(pos: Vector3) -> void:
	if vault.active:
		vault.cancel()
		_col.disabled = false
	_air_t = 0.0
	_fall_speed = 0.0
	if flying != null:
		leave_aircraft()
	if chute != null:
		chute.stop()
		if dog and dog.mode == DogCompanion.Mode.CHUTE:
			dog.land_beside(pos)
	if tumble != null:
		tumble.cancel()
	if in_vehicle != null:
		var v := in_vehicle
		v.set_driver(null, false)
		in_vehicle = null
		_seat_out(v.rotation.y)
		_col.disabled = false
		cam_rig.set_target(self, false)
		if dog:
			dog.leave_vehicle(v)
	global_position = pos
	reset_physics_interpolation()
	velocity = Vector3.ZERO


# ------------------------------------------------------------------ weapons
func owns(id: String) -> bool:
	return id == Weapons.FISTS or (Weapons.is_item(id) and SaveManager.arsenal.has(id))


func ammo_of(id: String) -> int:
	return -1 if id == Weapons.FISTS else int(SaveManager.arsenal.get(id, 0))


func owns_any_gun() -> bool:
	for id in SaveManager.arsenal:
		if Weapons.is_gun(str(id)):
			return true
	return false


func grant_weapon(id: String, ammo: int) -> void:
	if Weapons.is_item(id):
		SaveManager.arsenal[id] = int(SaveManager.arsenal.get(id, 0)) + ammo


func equip(id: String) -> bool:
	if not owns(id):
		return false
	weapon_id = id
	_refresh_held()
	weapon_changed.emit(id)
	return true


func held_gun() -> Node3D:
	return _held if _held != null and is_instance_valid(_held) else null


func _refresh_held() -> void:
	if gun != null:
		gun.cancel()
	if _held != null and is_instance_valid(_held):
		_held.queue_free()
		_held = null
	if not Weapons.is_item(weapon_id):
		return
	_held = WeaponBuilder.build(weapon_id)  # gun model in hand space, see weapon_builder.gd
	model.add_child(_held)                  # PlayerGun keeps it in the hand each frame


## Hold the wheel key to open it; the mouse picks a sector, releasing equips it.
## Esc / right mouse closes it with no change. Fists can always be chosen.
func _update_wheel() -> void:
	if Input.is_action_just_pressed("weapon_wheel") and not wheel_open:
		wheel_open = true
		wheel_vec = Vector2.ZERO
		wheel_hover = maxi(Weapons.ORDER.find(weapon_id), 0)
		if cam_rig:
			cam_rig.look_enabled = false
	elif wheel_open:
		if Input.is_action_just_pressed("wheel_cancel"):
			close_wheel(false)
		elif not Input.is_action_pressed("weapon_wheel"):
			close_wheel(true)


func close_wheel(commit: bool) -> bool:
	if not wheel_open:
		return false
	wheel_open = false
	if cam_rig:
		cam_rig.look_enabled = true
	if commit:
		var id: String = Weapons.ORDER[wheel_hover]
		if equip(id):
			hint.emit("%s ready" % Weapons.label(id))
		else:
			hint.emit("%s: not owned (Prairie Arms sells it)" % Weapons.label(id))
	return true


func wheel_pick(index: int) -> void:
	wheel_hover = clampi(index, 0, Weapons.ORDER.size() - 1)


func _unhandled_input(event: InputEvent) -> void:
	if not wheel_open:
		return
	if event is InputEventMouseMotion:
		wheel_vec = (wheel_vec + (event as InputEventMouseMotion).relative).limit_length(WHEEL_REACH)
		if wheel_vec.length() > WHEEL_DEADZONE:
			wheel_hover = sector_at(wheel_vec)
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k := (event as InputEventKey).keycode
		if k >= KEY_1 and k < KEY_1 + Weapons.ORDER.size():
			wheel_hover = k - KEY_1


## Sector 0 (Fists) is at the top; the rest follow clockwise.
static func sector_at(v: Vector2) -> int:
	var n := Weapons.ORDER.size()
	var a := fposmod(atan2(v.x, -v.y), TAU)  # 0 = up, clockwise
	return int(round(a / (TAU / n))) % n


# ------------------------------------------------------------------ combat
func _update_combat(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	hit_marker_t = maxf(0.0, hit_marker_t - delta)
	_bloom = maxf(0.0, _bloom - 6.0 * delta)
	aim_over_target = false
	if Weapons.is_gun(weapon_id) and not wheel_open and cam_rig != null and cam_rig.cam != null and is_inside_tree():
		aim_over_target = not _aim_info(float(Weapons.DEFS[weapon_id]["range"]))["target"].is_empty()
	_punch_t = maxf(0.0, _punch_t - delta)
	if combat_locked:
		if Input.is_action_just_pressed("attack") and not get_tree().paused:
			hint.emit("The clerk glares at you. No fighting in here.")
		return
	if wheel_open or get_tree().paused:
		return
	if Input.is_action_just_pressed("reset_vehicle"):
		gun.reload()   # R: reload on foot, reset the car while driving
	if _attack_cd > 0.0:
		return
	if Input.is_action_just_pressed("attack") or (weapon_id == "hotdish_hose" and Input.is_action_pressed("attack")):
		attack()


## Fists hit pedestrians in a short cone; guns use a hitscan ray. Returns peds hit.
func attack() -> int:
	var def: Dictionary = Weapons.DEFS[weapon_id]
	_attack_cd = float(def["cooldown"])
	_punch_t = 0.25
	if weapon_id == "hockey_stick":
		UbcDriver.play(model, "Sword_Attack", 0.55)
	elif not Weapons.is_gun(weapon_id):
		UbcDriver.play(model, "Punch_Cross" if randi() % 2 == 0 else "Punch_Jab")
	var fwd := facing_forward()
	var hit := 0
	if Weapons.is_gun(weapon_id):
		if ammo_of(weapon_id) <= 0:
			hint.emit("%s is empty" % Weapons.label(weapon_id))
			return 0
		if not gun.take_round(weapon_id):
			return 0
		return _fire_gun(def)
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as PedNPC
		var d := ped.global_position - global_position
		d.y = 0.0
		if d.length() > float(def["range"]) or ped.state == "down":
			continue
		if d.length() > 0.5 and fwd.dot(d.normalized()) < 0.35:
			continue
		if ped.take_hit(float(def["damage"]), "punch", fwd):
			hit += 1
			_report_attack(ped, "assault")
	for n in get_tree().get_nodes_in_group("officers"):
		var cop := n as Node3D
		if cop == null or not cop.has_method("take_hit"):
			continue
		var od := cop.global_position - global_position
		od.y = 0.0
		if od.length() > float(def["range"]) or (od.length() > 0.5 and fwd.dot(od.normalized()) < 0.35):
			continue
		if cop.call("take_hit", float(def["damage"]), "punch", fwd):
			hit += 1
			_report_officer(cop)
	for n in get_tree().get_nodes_in_group("vehicles"):   # a swing that connects dents the panel
		var car := n as Vehicle
		var at := car.to_local(global_position + fwd * float(def["range"]) * 0.6 + Vector3(0, 0.8, 0))
		if absf(at.x) < 1.35 and absf(at.z) < 2.7:
			CrashFx.apply_hit(car, at.clamp(Vector3(-0.95, 0.4, -2.45), Vector3(0.95, 1.2, 2.45)), 7.0 if weapon_id == "hockey_stick" else 2.5)
			hit += 1
			break
	if hit > 0:   # the punch lands: a thud and a small jolt
		feel.play("thud", -10.0)
		if cam_rig != null:
			cam_rig.add_kick(0.0, 0.035)
	return hit


## Current spread cone half-angle in degrees (drives both the shot and the HUD reticle).
func spread_deg() -> float:
	var def: Dictionary = Weapons.DEFS.get(weapon_id, {})
	var base := float(def.get("spread", 0.0))
	if base <= 0.0:
		return 0.0
	var tight := (0.5 if int(def.get("pellets", 1)) > 1 else 0.25) if aiming else 1.0
	var move := clampf(get_speed() / GameConfig.WALK_SPEED, 0.0, 1.6)
	return base * (tight + move * (0.25 if aiming else 0.9)) + _bloom


func _muzzle() -> Vector3:
	return global_position + Vector3(0, 1.3, 0)


## Where the crosshair points: the camera ray's world hit (or a point at weapon range), plus the
## aim-assist target (a ped or officer near the ray with a clear line from the muzzle).
func _aim_info(rng: float) -> Dictionary:
	var muzzle := _muzzle()
	var origin := muzzle
	var dir := facing_forward()
	if cam_rig != null and cam_rig.cam != null and cam_rig.cam.is_inside_tree() and cam_rig.cam.global_position.distance_to(muzzle) < 12.0 and cam_rig.follows(global_position):
		origin = cam_rig.cam.global_position
		dir = -cam_rig.cam.global_basis.z
	var along := maxf(0.0, (muzzle - origin).dot(dir))
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * (along + rng), 1 | 4 | 8)
	q.exclude = [get_rid()]
	var r := space.intersect_ray(q)
	var point: Vector3 = r.get("position", origin + dir * (along + rng))
	var col: Object = r.get("collider", null)
	# Aiming at the ground ahead: keep the bullet level (chest height) toward that spot, so a ped
	# standing short of or beyond the patch of snow under the crosshair still gets hit.
	if not r.is_empty() and (r["normal"] as Vector3).y > 0.85 and point.y < muzzle.y:
		point.y = muzzle.y
	var target: Node3D = null
	if col is Node3D and _valid_target(col):
		target = col as Node3D
	# aim assist: strongest wins the smallest angle off the camera ray
	var cone := deg_to_rad(4.0 if aiming else 2.5)
	var best := cone
	for grp in ["pedestrians", "officers"]:
		for n in get_tree().get_nodes_in_group(grp):
			var t := n as Node3D
			if t == null or not _valid_target(t):
				continue
			var chest := t.global_position + Vector3(0, 1.0, 0)
			var v := chest - origin
			if v.dot(dir) <= 0.0 or chest.distance_to(muzzle) > rng:
				continue
			var ang := dir.angle_to(v)
			if ang >= best:
				continue
			var lq := PhysicsRayQueryParameters3D.create(muzzle, chest, 1 | 4)
			lq.exclude = [get_rid()]
			if not space.intersect_ray(lq).is_empty():
				continue
			best = ang
			target = t
	var assisted := target != null and col != target
	if assisted:
		point = target.global_position + Vector3(0, 1.0, 0)
	var to := point - muzzle
	if to.length() < 1.0 or to.dot(dir) < 0.0:
		point = muzzle + dir * rng
	return {"origin": origin, "dir": dir, "point": point, "target": [target] if target != null else [], "assisted": assisted}


func _valid_target(n: Object) -> bool:
	if n == null or not is_instance_valid(n) or not (n as Node).has_method("take_hit"):
		return false
	if n is PedNPC:
		return (n as PedNPC).role == "ped" and (n as PedNPC).state != "down"
	return (n as Node).is_in_group("officers") and (n as Node).get("state") != "down"


func _jitter(dir: Vector3, deg: float) -> Vector3:
	if deg <= 0.0:
		return dir
	var a := deg_to_rad(deg) * sqrt(randf())
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	var rot := randf() * TAU
	return (b * Vector3(sin(a) * cos(rot), sin(a) * sin(rot), -cos(a))).normalized()


func _fire_gun(def: Dictionary) -> int:
	SaveManager.arsenal[weapon_id] = ammo_of(weapon_id) - 1
	var rng := float(def["range"])
	var muzzle := _muzzle()
	var info := _aim_info(rng)
	var aim_point: Vector3 = info["point"]
	var center := (aim_point - muzzle).normalized()
	var spread := spread_deg()
	var pellets := maxi(1, int(def.get("pellets", 1)))
	var space := get_world_3d().direct_space_state
	var fx_parent: Node3D = get_parent() as Node3D
	var dmg_by: Dictionary = {}   # collider -> summed damage
	var first_col: Object = null
	var first_point := muzzle + center * rng
	for i in pellets:
		var d := _jitter(center, spread)
		var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + d * rng, 1 | 4 | 8)
		q.exclude = [get_rid()]
		var r := space.intersect_ray(q)
		var col: Object = r.get("collider", null)
		var end: Vector3 = r.get("position", q.to)
		if i == 0:
			first_col = col
			first_point = end
			Wanted.police_targeted(muzzle, end, col)
		if _valid_target(col):
			dmg_by[col] = float(dmg_by.get(col, 0.0)) + float(def["damage"]) / float(pellets)
		if fx_parent != null and (pellets == 1 or i < 3):
			GunFx.tracer(fx_parent, muzzle + d * 0.5, end)
		if fx_parent != null and r.has("position"):
			GunFx.impact(fx_parent, end, "body" if _valid_target(col) else "cover", 3 if pellets > 1 else 5)
	if fx_parent != null:
		GunFx.muzzle_flash(fx_parent, muzzle + center * 0.6, center, 1.4 if pellets > 1 else 1.0, weapon_id)
	if first_col is Vehicle:   # corks dent sheet metal
		var car := first_col as Vehicle
		CrashFx.apply_hit(car, car.to_local(first_point), minf(9.0, float(def["damage"]) * 0.08))
	if def.has("blast"):
		_blast(first_point, float(def["blast"]), float(def["damage"]), dmg_by, fx_parent)
	var hit := 0
	var down := false
	for col in dmg_by:
		var dmg: float = dmg_by[col]
		if col is PedNPC:
			if (col as PedNPC).take_hit(dmg, "gun", center):
				hit += 1
				down = down or (col as PedNPC).state == "down"
				_report_attack(col, "gunfire")
		elif (col as Node).call("take_hit", dmg, "gun", center):
			hit += 1
			down = down or (col as Node).get("state") == "down"
			_report_officer(col as Node3D)
	if dmg_by.is_empty() and not (first_col is PedNPC) and not (first_col is Node and (first_col as Node).is_in_group("officers")):
		Wanted.report_incident("gunfire:%d" % int(Time.get_ticks_msec() / 4000), "gunfire", global_position)
	# presentation: recoil, facing, bloom, hit marker
	var flat := Vector3(center.x, 0, center.z)
	if flat.length() > 0.1 and model != null:
		model.rotation.y = atan2(-flat.x, -flat.z)
	var rec := float(def.get("recoil", 0.0))
	if cam_rig != null:
		cam_rig.add_kick(deg_to_rad(rec) * 0.6, rec * 0.006)
	_bloom = minf(_bloom + float(def.get("spread", 0.0)) * 0.3, float(def.get("spread", 0.0)) * 1.5)
	_shot_idx += 1
	if hit > 0:
		hit_marker_t = 0.2
		hit_marker_down = down
		feel.play("tick", -12.0 if not down else -7.0)
	last_shot = {"hit": hit > 0, "down": down, "victims": hit, "point": first_point, "assisted": info["assisted"], "idx": _shot_idx}
	shot_result.emit(last_shot)
	return hit


## The hotdish goes off: everyone close is knocked about, cars are stove in, Aaron too if he is silly.
func _blast(at: Vector3, radius: float, damage: float, dmg_by: Dictionary, fx_parent: Node3D) -> void:
	for group in ["pedestrians", "officers"]:
		for n in get_tree().get_nodes_in_group(group):
			var t := n as Node3D
			var d := t.global_position.distance_to(at)
			if d < radius and _valid_target(t):
				dmg_by[t] = maxf(float(dmg_by.get(t, 0.0)), damage * (1.0 - 0.6 * d / radius))
	for n in get_tree().get_nodes_in_group("vehicles"):
		var car := n as Vehicle
		var d := car.global_position.distance_to(at)
		if d < radius + 1.5:
			var local := car.to_local(at).clamp(Vector3(-0.95, 0.4, -2.45), Vector3(0.95, 1.2, 2.45))
			CrashFx.apply_hit(car, local, 20.0 * (1.0 - 0.5 * d / (radius + 1.5)))
			if car.driver == null and not car.traffic:
				car.speed = 4.0 if car.to_local(at).z > 0.0 else -4.0
	if fx_parent != null:
		for k in 5:
			var off := Vector3(randf_range(-1, 1), randf_range(0.0, 1.2), randf_range(-1, 1))
			GunFx.muzzle_flash(fx_parent, at + off, Vector3.UP, 5.0, weapon_id)
			GunFx.impact(fx_parent, at + off, "cover", 10)
	if tumble != null and global_position.distance_to(at) < radius:
		tumble.hurt(40.0 * (1.0 - global_position.distance_to(at) / radius))
	if cam_rig != null and global_position.distance_to(at) < 25.0:
		cam_rig.add_kick(0.05, 0.14)
	Wanted.report_incident("blast:%d" % int(Time.get_ticks_msec() / 3000), "gunfire", at)


func _report_officer(cop: Node3D) -> void:
	var downed: bool = cop.get("state") == "down"
	Wanted.report_officer_attack(cop, downed)
	if downed:
		hint.emit("Officer down! The heat is rising.")


func _report_attack(ped: PedNPC, kind: String) -> void:
	Wanted.report_incident("%s:%s" % [kind, ped.npc_id], kind, ped.global_position)


# ------------------------------------------------------------------ aiming (hold RMB)
## Aiming needs an owned gun in hand and a player who is free to act (no menu, wheel, pause or car).
func _update_aim() -> void:
	var want := Input.is_action_pressed("aim") and input_enabled and not wheel_open and not get_tree().paused \
		and Weapons.is_gun(weapon_id) and owns(weapon_id) and _eat_t <= 0.0
	_set_aiming(want)


func _set_aiming(on: bool) -> void:
	if aiming == on:
		return
	aiming = on
	if cam_rig:
		cam_rig.aiming = on


func _apply_aim_pose() -> void:
	if not aiming or not model.has_meta("parts"):
		return
	var parts: Dictionary = model.get_meta("parts")
	(parts["armR"] as Node3D).rotation.x = 1.5     # gun arm straight out front
	(parts["armR"] as Node3D).rotation.z = 0.0
	(parts["elbowR"] as Node3D).rotation.x = 0.05
	(parts["armL"] as Node3D).rotation.x = 1.35    # support hand
	(parts["armL"] as Node3D).rotation.z = 0.28
	(parts["elbowL"] as Node3D).rotation.x = 0.5


# ------------------------------------------------------------------ weight gag
## Re-applies SaveManager.weight to the model (call after load, respawn or any change).
func refresh_weight() -> void:
	_weight_shown = SaveManager.weight
	CharacterBuilder.apply_weight(model, SaveManager.weight)


## Food adds, activity burns; both stay inside 0..WEIGHT_MAX. Returns true when a tier was crossed.
func add_weight(delta: float) -> bool:
	var before := SaveManager.weight
	SaveManager.weight = clampf(before + delta, 0.0, GameConfig.WEIGHT_MAX)
	refresh_weight()
	var up: bool = FoodShop.tier(SaveManager.weight) > FoodShop.tier(before)
	weight_changed.emit(SaveManager.weight, up)
	return up


func _burn_weight(moved: float) -> void:
	if SaveManager.weight <= 0.0 or moved <= 0.0 or moved > 3.0:   # teleports are not exercise
		return
	_burn_accum += moved * GameConfig.WEIGHT_BURN_PER_METER * (1.5 if Input.is_action_pressed("sprint") else 1.0)
	SaveManager.weight = maxf(0.0, SaveManager.weight - _burn_accum)
	_burn_accum = 0.0
	if absf(SaveManager.weight - _weight_shown) > 0.004:
		refresh_weight()
		weight_changed.emit(SaveManager.weight, false)


## Eats on the spot: Aaron is frozen for EAT_SECONDS with a chewing pose, then the weight lands.
func start_eating(item_name: String, gain: float) -> void:
	_eat_t = GameConfig.EAT_SECONDS
	_eat_text = item_name
	input_enabled = false
	velocity = Vector3.ZERO
	_pending_gain = gain
	var low := item_name.to_lower()
	_drinking = ["lager", "shot", "coffee", "water", "milk"].any(func(w: String) -> bool: return w in low)
	model.set_meta("pose_arms", true)
	UbcDriver.play(model, "Interact", 0.6)   # take it off the counter first


var _drinking := false
var _pending_gain := 0.0
signal remark(text: String)


func _weight_remark(tier_up: bool) -> void:
	if tier_up:
		remark.emit(FoodShop.REMARKS[FoodShop.tier(SaveManager.weight)])


func _process(delta: float) -> void:
	if _eat_t <= 0.0 or not model.has_meta("parts"):
		return
	_eat_t -= delta
	var parts: Dictionary = model.get_meta("parts")
	var bite := 0.5 + 0.5 * sin(_eat_t * 11.0)
	(parts["armR"] as Node3D).rotation.x = 0.7 + 0.2 * bite     # hand to mouth, again and again
	(parts["elbowR"] as Node3D).rotation.x = 1.9 - 0.35 * (1.0 - bite)
	(parts["armL"] as Node3D).rotation.x = 0.3                  # holding the basket
	(parts["head"] as Node3D).rotation.x = -0.12 * bite          # chew
	if _drinking:   # one long pull instead of bites
		var tip := clampf(sin(PI * clampf(_eat_t / GameConfig.EAT_SECONDS, 0.0, 1.0)) * 1.6, 0.0, 1.0)
		(parts["armR"] as Node3D).rotation.x = 0.55 + 0.45 * tip
		(parts["elbowR"] as Node3D).rotation.x = 1.6 + 0.4 * tip
		(parts["armL"] as Node3D).rotation.x = 0.0
	if _eat_t <= 0.0:
		input_enabled = not seated
		model.remove_meta("pose_arms")
		var up := add_weight(_pending_gain)
		SaveManager.save_game()
		ate.emit(_eat_text)
		_weight_remark(up)


## Flat unit vector Aaron faces. Hit detection, shots and the punch pose all use this one vector.
## The rig faces -Z, so a +X shoulder rotation swings a hanging arm forward (-Z).
func facing_forward() -> Vector3:
	var fwd := -model.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length() > 0.001 else Vector3.FORWARD


func _apply_punch_pose() -> void:
	if _punch_t <= 0.0 or not model.has_meta("parts"):
		return
	var parts: Dictionary = model.get_meta("parts")
	var swing := sin(clampf(_punch_t / 0.25, 0.0, 1.0) * PI)
	var armR: Node3D = parts.get("armR", null)
	if armR:
		armR.rotation.x = 1.45 * swing   # forward and up, straight at the target
		armR.rotation.z = 0.0
	var elbowR: Node3D = parts.get("elbowR", null)
	if elbowR:
		elbowR.rotation.x = lerpf(elbowR.rotation.x, 0.0, swing)  # arm extends rather than staying bent
	var torso: Node3D = parts.get("torso", null)
	if torso:
		torso.rotation.y = 0.35 * swing  # shoulder drives through the punch
	var armL: Node3D = parts.get("armL", null)
	if armL:
		armL.rotation.x = -0.5 * swing   # guard hand pulls back


## Closes the wheel (used by Esc before the pause menu sees it).
func cancel_wheel() -> bool:
	return close_wheel(false)
