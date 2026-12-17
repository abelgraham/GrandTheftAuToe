class_name Player
extends CharacterBody3D
## Aaron: on-foot movement, interaction, vehicle enter/exit.

signal vehicle_changed(seated: bool)
signal prompt_changed(text: String)
signal hint(text: String)
signal weapon_changed(id: String)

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

# --- weapons (Fists are always owned) and the radial wheel
var weapon_id := Weapons.FISTS
var wheel_open := false
var wheel_hover := 0           # index into Weapons.ORDER currently highlighted
var wheel_vec := Vector2.ZERO  # accumulated mouse offset while the wheel is open
var _attack_cd := 0.0
var _punch_t := 0.0
var _held: MeshInstance3D
const WHEEL_DEADZONE := 28.0
const WHEEL_REACH := 140.0


func _ready() -> void:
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


func _physics_process(delta: float) -> void:
	if not input_enabled:
		return
	if in_vehicle != null:
		close_wheel(false)
		target = null
		target_state = 0
		global_position = in_vehicle.global_position
		_vehicle_controls()
		return
	_update_wheel()
	_walk(delta)
	_update_combat(delta)
	_update_interaction(delta)
	_oz_controls()


func _walk(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw := cam_rig.yaw if cam_rig else 0.0
	var dir := Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)
	var spd := GameConfig.SPRINT_SPEED if Input.is_action_pressed("sprint") else GameConfig.WALK_SPEED
	var want := dir * spd
	var on_floor := is_on_floor()
	var cur := Vector2(velocity.x, velocity.z)
	var goal := Vector2(want.x, want.z)
	# braking (or reversing) is snappier than accelerating; air control is reduced
	var rate := GameConfig.AIR_ACCEL
	if on_floor:
		rate = GameConfig.GROUND_ACCEL if goal.length() > cur.length() * 0.98 and goal.dot(cur) >= 0.0 else GameConfig.GROUND_DECEL
	cur = cur.move_toward(goal, rate * delta)
	velocity.x = cur.x
	velocity.z = cur.y
	_coyote = GameConfig.COYOTE_TIME if on_floor else maxf(_coyote - delta, 0.0)
	_jump_buf = GameConfig.JUMP_BUFFER if Input.is_action_just_pressed("jump") else maxf(_jump_buf - delta, 0.0)
	if on_floor and _jump_buf <= 0.0:
		velocity.y = -0.5
	elif not on_floor:
		velocity.y -= GameConfig.GRAVITY * delta
	if _jump_buf > 0.0 and _coyote > 0.0:
		velocity.y = GameConfig.JUMP_VELOCITY
		_jump_buf = 0.0
		_coyote = 0.0
		floor_snap_length = 0.0
	else:
		floor_snap_length = 0.3
	var before := global_position
	move_and_slide()
	var flat := Vector2(velocity.x, velocity.z)
	if flat.length() > 0.3:
		var target_yaw := atan2(-velocity.x, -velocity.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, clampf(GameConfig.TURN_RESPONSE * delta, 0.0, 1.0))
	_anim_t += delta
	CharacterBuilder.animate(model, flat.length(), _anim_t, not is_on_floor())
	_apply_punch_pose()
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
	var veh: Vehicle = null
	if best == null or (best_d > 2.0 and best.id != "job_item"):
		veh = _nearest_vehicle()
	var text := ""
	target = null
	target_state = 0
	if veh != null and (best == null or (best_d > 2.0 and best.id != "job_item")):
		var theft := not veh.owned and not veh.stolen
		text = "[E] %s %s" % ["Steal" if theft else "Enter", veh.display_name]
		hold_progress = 0.0
		target = veh
		target_state = 1
		if Input.is_action_just_pressed("interact"):
			enter_vehicle(veh)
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
		if v == null or not v.enterable or v.driver != null:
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
func enter_vehicle(v: Vehicle) -> void:
	if not v.owned and not v.stolen:
		v.stolen = true
		Wanted.commit_crime("car_theft", v.global_position)
	in_vehicle = v
	v.set_driver(self, true)
	_seat_in(v)
	_col.disabled = true
	velocity = Vector3.ZERO
	global_position = v.global_position
	cam_rig.set_target(v, true)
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
		hint.emit("Slow down before getting out")
		return false
	var spot := v.find_exit_point(0.4, -1.0)  # left (driver) door first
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
	return true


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
	return id == Weapons.FISTS or (Weapons.is_gun(id) and SaveManager.arsenal.has(id))


func ammo_of(id: String) -> int:
	return -1 if id == Weapons.FISTS else int(SaveManager.arsenal.get(id, 0))


func grant_weapon(id: String, ammo: int) -> void:
	if Weapons.is_gun(id):
		SaveManager.arsenal[id] = int(SaveManager.arsenal.get(id, 0)) + ammo


func equip(id: String) -> bool:
	if not owns(id):
		return false
	weapon_id = id
	_refresh_held()
	weapon_changed.emit(id)
	return true


func _refresh_held() -> void:
	if _held != null and is_instance_valid(_held):
		_held.queue_free()
		_held = null
	if not Weapons.is_gun(weapon_id):
		return
	var armR: Node3D = (model.get_meta("parts", {}) as Dictionary).get("elbowR", null)
	if armR == null:
		return
	_held = CharacterBuilder.mesh(armR, CharacterBuilder.box(Vector3(0.08, 0.1, 0.34)), Vector3(0, -0.2, -0.16), CharacterBuilder.mat(Weapons.DEFS[weapon_id]["color"]))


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
	_punch_t = maxf(0.0, _punch_t - delta)
	if wheel_open or get_tree().paused or _attack_cd > 0.0:
		return
	if Input.is_action_just_pressed("attack") or (weapon_id == "hotdish_hose" and Input.is_action_pressed("attack")):
		attack()


## Fists hit pedestrians in a short cone; guns use a hitscan ray. Returns peds hit.
func attack() -> int:
	var def: Dictionary = Weapons.DEFS[weapon_id]
	_attack_cd = float(def["cooldown"])
	_punch_t = 0.25
	var fwd := -model.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var hit := 0
	if Weapons.is_gun(weapon_id):
		if ammo_of(weapon_id) <= 0:
			hint.emit("%s is empty" % Weapons.label(weapon_id))
			return 0
		SaveManager.arsenal[weapon_id] = ammo_of(weapon_id) - 1
		var from := global_position + Vector3(0, 1.3, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * float(def["range"]), 1 | 8)
		q.exclude = [get_rid()]
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty() and r["collider"] is PedNPC:
			if (r["collider"] as PedNPC).take_hit(float(def["damage"]), "gun", fwd):
				hit = 1
				_report_attack(r["collider"], "gunfire")
		else:
			Wanted.report_incident("gunfire:%d" % int(Time.get_ticks_msec() / 4000), "gunfire", global_position)
		return hit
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
	return hit


func _report_attack(ped: PedNPC, kind: String) -> void:
	Wanted.report_incident("%s:%s" % [kind, ped.npc_id], kind, ped.global_position)


func _apply_punch_pose() -> void:
	if _punch_t <= 0.0 or not model.has_meta("parts"):
		return
	var armR: Node3D = (model.get_meta("parts") as Dictionary).get("armR", null)
	if armR:
		armR.rotation.x = -1.5 * sin(clampf(_punch_t / 0.25, 0.0, 1.0) * PI)


## Closes the wheel (used by Esc before the pause menu sees it).
func cancel_wheel() -> bool:
	return close_wheel(false)
