class_name PoliceOfficer
extends CharacterBody3D
## Foot cop. Chases Aaron over the navmesh, searches around the last known
## position, and gives up (stands down) when heat clears.

var leaving := false
var nav_map: RID
var model: Node3D

var _path := PackedVector3Array()
var _repath_t := 0.0
var _sight_t := 0.0
var _anim_t := 0.0
var _search_pt := Vector3.ZERO
var _search_wait := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _stuck_count := 0
var _leave_t := 0.0
var _path_i := 0
var _cs: CollisionShape3D
var hp := GameConfig.OFFICER_HP
var state := "chase"   # chase | distracted | stagger | down
var knockouts := 0
var _hit_t := 0.0
var _last_hit_msec := -10000
var _rag: Ragdoll = null
var _rise_t := 0.0    # climbing back up after a ragdoll
var vault := Vault.new()
var _vault_at_msec := 0
var _distract_t := 0.0
var _distract_cd := 0.0
var _lure := Vector3.ZERO
var _flag: Label3D
const ACCEL := 38.0  ## m/s^2: ramps up after leaving the car and eases through corners
const TURN_RATE := 11.0
const AIM_TIME := 1.05
const SHOT_INTERVAL := 1.65
var aim_time := 0.0
var shots_fired := 0
var _shot_delay := 0.0
var _sidearm: MeshInstance3D
var _aim_point := Vector3.ZERO


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	_cs = cs
	var coat := Color(0.1, 0.14, 0.3)
	var legs := Color(0.07, 0.09, 0.2)
	if Wanted.heat >= 6:  # State Patrol maroon
		coat = Color(0.3, 0.05, 0.08)
		legs = Color(0.24, 0.2, 0.14)
	elif Wanted.heat >= 5:  # tactical
		coat = Color(0.05, 0.06, 0.07)
		legs = Color(0.04, 0.04, 0.05)
	model = CharacterBuilder.build_person(coat, legs, Color(0.05, 0.07, 0.15))
	add_child(model)
	_arm()
	add_to_group("police_units")
	add_to_group("officers")
	_last_pos = global_position
	_search_pt = global_position


## Every officer turns up with a pistol already in hand.
func _arm() -> void:
	if _sidearm:
		return
	_sidearm = WeaponBuilder.build("mitten_popper")
	var elbow: Node3D = model.get_meta("parts")["elbowR"]
	elbow.add_child(_sidearm)
	_sidearm.position = Vector3(0, -.3, -.02)
	_sidearm.rotation.x = -1.55


func stand_down() -> void:
	_lower_weapon()
	leaving = true
	_leave_t = 6.0


func is_incapacitated() -> bool:
	return state == "stagger" or state == "down" or _rise_t > 0.0


func is_distracted() -> bool:
	return state == "distracted"


func can_be_distracted() -> bool:
	return not leaving and state == "chase" and _distract_cd <= 0.0


## Fist, bullet or spray. Returns false when ignored (already down, standing down, or inside the
## tiny cooldown that stops one rapid-fire burst from counting twice).
func take_hit(damage: float, _kind: String, dir: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	if leaving or state == "down" or now - _last_hit_msec < 100:
		return false
	_last_hit_msec = now
	_lower_weapon()
	hp -= damage
	var d := Vector3(dir.x, 0, dir.z).normalized()
	velocity = d * clampf(damage * 0.1, 1.5, 7.0)
	_path = PackedVector3Array()
	_distract_t = 0.0
	if hp <= 0.0:
		_go_down(d, damage)
	else:
		state = "stagger"
		_hit_t = GameConfig.OFFICER_STAGGER_TIME
		_set_flag("")
	return true


func _go_down(dir := Vector3.ZERO, damage := 0.0) -> void:
	_rise_t = 0.0
	state = "down"
	knockouts += 1
	_hit_t = GameConfig.OFFICER_DOWN_TIME
	model.rotation.x = PI * 0.5   # knocked flat on his back
	model.position.y = 0.25
	if _cs:
		_cs.set_deferred("disabled", true)   # nobody snags on a body
	_set_flag("* * *", 0.9)   # dizzy stars hover over the body
	if dir != Vector3.ZERO and is_inside_tree() and Ragdoll.live_count(get_tree()) < PedNPC.MAX_RAGDOLLS:
		var launch := dir * clampf(damage * 0.05, 1.2, 3.0) + Vector3.UP * 0.5
		_rag = Ragdoll.start(model, launch, Vector3.ZERO, Ragdoll.MAX_SPEED, 1.4)   # the flat pose above is the fallback
		if _rag != null:
			velocity = Vector3.ZERO


func _get_up() -> void:
	if _rag != null:
		var tp := _rag.torso_position()
		var yaw := _rag.get_up_yaw()
		var q := PhysicsRayQueryParameters3D.create(tp + Vector3.UP * 0.5, tp + Vector3.DOWN * 4.0, 1)
		var ground := get_world_3d().direct_space_state.intersect_ray(q)
		_rag.finish()
		_rag = null
		global_position = Vector3(tp.x, float(ground["position"].y) if not ground.is_empty() else global_position.y, tp.z)
		reset_physics_interpolation()
		model.rotation.y = yaw - global_rotation.y
		_rise_t = Ragdoll.GETUP_TIME
	state = "chase"
	hp = GameConfig.OFFICER_HP * 0.6
	model.rotation.x = 0.0
	model.position.y = 0.0
	if _cs:
		_cs.set_deferred("disabled", false)
	_set_flag("")
	_path = PackedVector3Array()
	_repath_t = 0.0


## Oz drew him off: he heads for the lure instead of Aaron, sees nothing and arrests nobody for a
## few seconds, then goes straight back to the chase.
func distract(_src: Node3D, lure: Vector3, duration: float) -> void:
	_lower_weapon()
	if not can_be_distracted():
		return
	state = "distracted"
	_lure = lure
	_distract_t = duration
	_path = PackedVector3Array()
	_repath_t = 0.0
	_set_flag("( ? )")


func _set_flag(text: String, height := 2.3) -> void:
	if text == "":
		if _flag:
			_flag.visible = false
		return
	if _flag == null:
		_flag = CharacterBuilder.label(self, text, Vector3(0, 2.3, 0), 0.4, Color(1, 0.9, 0.3))
		_flag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_flag.text = text
	_flag.position.y = height
	_flag.visible = true


func _tick_incapacitated(delta: float) -> void:
	if _rise_t > 0.0 and state == "chase":   # climbing to his feet: nothing else yet
		_rise_t -= delta
		if leaving:
			_leave_t -= delta
			if _leave_t <= 0.0:
				queue_free()
		return
	velocity.x = move_toward(velocity.x, 0.0, (14.0 if state == "stagger" else 10.0) * delta)
	velocity.z = move_toward(velocity.z, 0.0, (14.0 if state == "stagger" else 10.0) * delta)
	if state == "down":
		velocity.y = 0.0   # the collider is off while he lies there: gravity would drop him through the street
	else:
		velocity.y = -0.5 if is_on_floor() else velocity.y - GameConfig.GRAVITY * delta
	if _rag != null:
		var tp := _rag.torso_position()   # labels and distances follow the body
		global_position = Vector3(tp.x, global_position.y, tp.z)
	else:
		move_and_slide()
	if leaving:
		_leave_t -= delta
		if _leave_t <= 0.0:
			queue_free()
		return
	_hit_t -= delta
	if state == "stagger":
		model.rotation.x = 0.35 * clampf(_hit_t / GameConfig.OFFICER_STAGGER_TIME, 0.0, 1.0)   # rocks back, then straightens
		CharacterBuilder.animate(model, 0.0, _anim_t)
		if _hit_t <= 0.0:
			model.rotation.x = 0.0
			state = "chase"
	elif _hit_t <= 0.0:   # down far longer than any fall takes to settle
		_get_up()


func _exit_tree() -> void:
	if _rag != null and is_instance_valid(_rag):
		_rag.queue_free()
	_rag = null


func _physics_process(delta: float) -> void:
	_anim_t += delta
	_shot_delay = maxf(0.0, _shot_delay - delta)
	_distract_cd = maxf(0.0, _distract_cd - delta)
	var player := Wanted.player
	if player == null:
		return
	if is_incapacitated():
		vault.cancel()
		_tick_incapacitated(delta)
		return
	if _vaulting(delta):
		return
	if leaving:
		_leave_t -= delta
		CharacterBuilder.animate(model, 0.0, _anim_t)
		if _leave_t <= 0.0:
			queue_free()
		return
	_sight_t -= delta
	if _sight_t <= 0.0 and state != "distracted":
		_sight_t = 0.25
		var eye := global_position + Vector3(0, 1.6, 0)
		var target := player.global_position + Vector3(0, 1.0, 0)
		var sees: bool = eye.distance_to(target) <= GameConfig.COP_SIGHT_RANGE * 0.8 and Wanted.has_los(eye, target)
		if sees:
			Wanted.report_sighting(player.global_position)
		_notice(player, sees)
	# heads are never still: watch him when he is close, sweep the street while searching
	var watching := player.global_position - global_position
	var heading := atan2(-watching.x, -watching.z) - model.global_rotation.y
	model.set_meta("look_yaw", clampf(wrapf(heading, -PI, PI), -1.1, 1.1) if _saw else sin(_anim_t * 1.3 + float(get_instance_id() % 7)) * 0.9)
	var dest := player.global_position
	var spd := GameConfig.OFFICER_SPEED
	if state == "distracted":
		_distract_t -= delta
		if _distract_t <= 0.0:
			state = "chase"
			_distract_cd = GameConfig.OFFICER_DISTRACT_COOLDOWN
			_set_flag("")
			_path = PackedVector3Array()
			_repath_t = 0.0
		else:
			dest = _lure
			spd = GameConfig.OFFICER_SPEED * 0.7
	elif Wanted.state != Wanted.State.PURSUIT:
		_search_wait -= delta
		if global_position.distance_to(_search_pt) < 1.5 or _search_pt == Vector3.ZERO:
			if _search_wait <= 0.0:
				_search_wait = randf_range(1.0, 3.0) * float(GameConfig.SEARCH_GAP[Wanted.heat])
				# at each stop: check in on the radio, or duck and peek
				UbcDriver.play(model, "Crouch_Idle_Loop" if randi() % 3 == 0 else "Idle_Talking_Loop", _search_wait)
				var a := randf() * TAU
				var raw := Wanted.last_known_pos + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, maxf(18.0, Wanted.search_radius() * 0.5))
				_search_pt = NavigationServer3D.map_get_closest_point(nav_map, raw) if nav_map.is_valid() else raw
			dest = global_position
			spd = 0.0
		else:
			dest = _search_pt
			spd = GameConfig.OFFICER_SPEED * 0.6
	if _engage(player, delta):
		return
	_move(dest, spd, delta)
	_check_stuck(delta, spd)


var _saw := false
var _call_t := 0


## Officers react to what they see: a shout on spotting the suspect, and a warning at a raised gun.
func _notice(player: Player, sees: bool) -> void:
	var now := Time.get_ticks_msec()
	if now > _call_t and sees:
		var line := ""
		if player.aiming and global_position.distance_to(player.global_position) < 14.0:
			line = "DROP IT!"
		elif not _saw:
			line = "THERE HE IS!"
		if line == "THERE HE IS!" and aim_time <= 0.0:
			UbcDriver.play(model, "Spell_Simple_Shoot")   # arm out: points him out
		if line != "":
			_call_t = now + 6000
			_set_flag(line)
			get_tree().create_timer(1.4).timeout.connect(func() -> void:
				if is_instance_valid(self) and state == "chase" and aim_time <= 0.0:
					_set_flag(""))
	_saw = sees


func _lower_weapon() -> void:
	if aim_time > 0 and state == "chase":
		_set_flag("")
	aim_time = 0   # the pistol stays in hand, just not levelled
	if model and model.has_meta("gun_pose"):
		model.remove_meta("gun_pose")


func _clear_shot(origin: Vector3, target: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(origin, target, 1 | 4 | 8)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Return fire. Intentionally holds fire (and lowers the weapon) while the player is combat_locked:
## shop and bar interiors such as Stoney's are safe from police bullets, just as the player cannot
## shoot or punch there. Heat is untouched, so the chase resumes the moment he steps outside.
## Anything on layers 1, 3 or 4 (walls, vehicles, pedestrians, other officers) blocks the line,
## so a shot never passes through an NPC.
func _engage(player: Player, delta: float) -> bool:
	var target := player.global_position + Vector3.UP * 1.14
	var eye := global_position + Vector3.UP * 1.45
	var distance := eye.distance_to(target)
	if state != "chase" or leaving or not Wanted.armed() or Wanted.state != Wanted.State.PURSUIT \
			or not Wanted.enabled or not player.input_enabled or player.in_vehicle or player.combat_locked \
			or distance < 2.7 or distance > 22 or _shot_delay > 0 or not _clear_shot(eye, target):
		_lower_weapon()
		return false
	_arm()
	if aim_time == 0:
		_set_flag("AIMING")
		_sidearm.show()
		_aim_point = target
	aim_time += delta
	model.set_meta("gun_pose", "Pistol_Aim_Neutral")   # the skinned arm really levels the pistol
	# Commit to the shot early enough for a sidestep to work.
	if aim_time < AIM_TIME - .32:
		_aim_point = target
	_move(global_position, 0, delta)
	var dir := _aim_point - global_position
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), minf(1, delta * TURN_RATE))
	var parts: Dictionary = model.get_meta("parts")
	var lift := smoothstep(0, .36, aim_time)
	parts.armR.rotation.x = lift * 1.49
	parts.elbowR.rotation.x = lift * .06
	parts.armL.rotation.x = lift * 1.26
	parts.armL.rotation.z = lift * .32
	parts.elbowL.rotation.x = lift * .64
	if aim_time >= AIM_TIME:
		var muzzle: Vector3 = _sidearm.get_node("Muzzle").global_position
		if _clear_shot(eye, muzzle) and _clear_shot(muzzle, _aim_point):
			shots_fired += 1
			UbcDriver.play(model, "Pistol_Shoot", 0.3)
			_trace(muzzle, _aim_point)
			if target.distance_to(_aim_point) < .49:
				Wanted.police_hit()
		_shot_delay = SHOT_INTERVAL
		_lower_weapon()
	return true


func _trace(origin: Vector3, target: Vector3) -> void:
	var length := origin.distance_to(target)
	if length < 0.05:
		return   # zero-length look_at would error
	var tracer := CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(.019, .019, length)),
		Vector3.ZERO, CharacterBuilder.mat(Color(1, .61, .13), .5, true))
	tracer.top_level = true
	tracer.global_position = origin.lerp(target, .5)
	tracer.look_at(target)
	var tween := tracer.create_tween()
	tween.tween_property(tracer, "scale", Vector3(.01, .01, 1), .13)
	tween.tween_callback(tracer.queue_free)


func _move(dest: Vector3, spd: float, delta: float) -> void:
	var flat := Vector3(dest.x - global_position.x, 0, dest.z - global_position.z)
	var want := Vector2.ZERO
	if spd > 0.0 and flat.length() >= 1.0:
		_repath_t -= delta
		if _repath_t <= 0.0 or _path.is_empty():
			_repath_t = 0.4
			var route := NavigationServer3D.map_get_path(nav_map, global_position, dest, true) if nav_map.is_valid() else PackedVector3Array()
			if not _keep_route(route, dest):
				_path = route
				_path_i = 1 if _path.size() > 1 else 0
		var next := _next_waypoint(dest)
		var dir := Vector3(next.x - global_position.x, 0, next.z - global_position.z).normalized()
		want = Vector2(dir.x, dir.z) * spd
	# Velocity eases toward the wanted velocity (no instant direction flips or stops).
	var cur := Vector2(velocity.x, velocity.z).move_toward(want, ACCEL * delta)
	velocity.x = cur.x
	velocity.z = cur.y
	if cur.length() > 0.4:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-cur.x, -cur.y), clampf(TURN_RATE * delta, 0.0, 1.0))
	velocity.y = -0.5 if is_on_floor() else velocity.y - GameConfig.GRAVITY * delta
	move_and_slide()
	CharacterBuilder.animate(model, Vector2(velocity.x, velocity.z).length(), _anim_t)
	if want != Vector2.ZERO:
		# in a chase with Aaron in sight he also takes the straight line, over whatever the route would walk round
		var chasing: bool = state == "chase" and _saw and Wanted.state == Wanted.State.PURSUIT and flat.length() > 3.0
		if chasing or is_on_wall():
			_try_vault(flat if chasing else Vector3(want.x, 0.0, want.y))


func _try_vault(dir: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now < _vault_at_msec:
		return
	_vault_at_msec = now + 300
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(global_position) > PedNPC.VAULT_RANGE * PedNPC.VAULT_RANGE:
		return
	if vault.plan(self, dir):
		_lower_weapon()
		model.rotation.y = atan2(-dir.x, -dir.z)


## True while he is in the air over something: the arc moves him, nothing else does.
func _vaulting(delta: float) -> bool:
	if not vault.active:
		return false
	global_position = vault.step(delta)
	velocity = Vector3.ZERO
	_path = PackedVector3Array()
	_repath_t = 0.0
	_stuck_t = 0.0
	return true


## Two routes around a building can alternate as the target moves. Keep
## rounding the current corner unless reversing saves meaningful distance.
func _keep_route(route: PackedVector3Array, dest: Vector3) -> bool:
	if route.size() < 2 or _path_i >= _path.size() - 1:
		return false
	var forward := Vector2(velocity.x, velocity.z)
	var turn := Vector2(route[1].x - global_position.x, route[1].z - global_position.z)
	if forward.length() < 1.0 or forward.normalized().dot(turn.normalized()) > -0.5:
		return false
	var remaining := global_position.distance_to(_path[_path_i]) + _path[-1].distance_to(dest)
	for i in range(_path_i + 1, _path.size()):
		remaining += _path[i - 1].distance_to(_path[i])
	var proposed := 0.0
	for i in range(1, route.size()):
		proposed += route[i - 1].distance_to(route[i])
	return remaining <= proposed + 3.0


## Next point to steer for. The index only moves forward along the path, so a path computed a
## moment ago never sends the officer back toward waypoints already passed.
func _next_waypoint(dest: Vector3) -> Vector3:
	var pos := Vector2(global_position.x, global_position.z)
	while _path_i < _path.size() - 1:
		var cur := Vector2(_path[_path_i].x, _path[_path_i].z)
		var nxt := Vector2(_path[_path_i + 1].x, _path[_path_i + 1].z)
		var seg := nxt - cur
		var passed := seg.length_squared() > 0.0001 and (pos - cur).dot(seg) > seg.length_squared()
		if pos.distance_to(cur) < 0.7 or passed:
			_path_i += 1
		else:
			break
	return _path[_path_i] if _path_i < _path.size() else dest


## Stuck recovery: re-path first, then hop to the closest navmesh point toward
## the target, and finally give up (Wanted spawns a replacement).
func _check_stuck(delta: float, spd: float) -> void:
	if spd > 0.0 and global_position.distance_to(_last_pos) < 0.03:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
	_last_pos = global_position
	if _stuck_t > 2.0:
		_stuck_t = 0.0
		_path = PackedVector3Array()
		_stuck_count += 1
		if _stuck_count >= 3:
			queue_free()
		elif nav_map.is_valid():
			global_position = NavigationServer3D.map_get_closest_point(nav_map, global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))) + Vector3(0, 0.1, 0)
			reset_physics_interpolation()
