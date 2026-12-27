class_name PedNPC
extends CharacterBody3D
## Townsperson. Roles:
##   ped      - patrols a short sidewalk loop, can witness crimes
##   lookout  - guards a spot; Oz can distract him; witnesses crimes while attentive
##   witness  - stands on her phone; sees everything she has line of sight to
##   johnny   - friend in a wheelchair; turns to face the player

@export var npc_id := ""
@export var display_name := "Local"
@export var role := "ped"
@export var shirt := Color(0.5, 0.2, 0.2)
@export var pants := Color(0.15, 0.15, 0.2)
@export var hat := Color(0, 0, 0, 0)

var patrol: PackedVector3Array = PackedVector3Array()
var home := Vector3.ZERO
var state := "idle"     # idle | walk | distracted | calling
var model: Node3D
var _patrol_i := 0
var _distract_src: Node3D = null
var _lure := Vector3.ZERO
var _distract_t := 0.0
var _call_t := 0.0
var _label: Label3D
var _anim_t := 0.0
var hp := MAX_HP
var _hit_t := 0.0       # stagger / down / flee timer
var _flee_from := Vector3.ZERO
var _last_hit_msec := -100000
var _stars: Label3D
var knockouts := 0
var carjack_victim := false   # dropped out of a stolen car: keeps the player's clothes-colour out of it
var _bark_t := 0.0
# --- ambient crowd (AmbientCrowd owns these peds; fixed story peds leave them at defaults) ---
var look_seed := -1            # >= 0: Appearance.roll seed, so each ambient ped looks different
var ambient := false           # spawned/despawned by AmbientCrowd
var ambient_goal := Vector3.ZERO
var ambient_next := Callable() # func(ped, stuck: bool) -> Vector3  next sidewalk waypoint
var walk_speed := 1.6
var _pause_t := 0.0
var _stuck_t := 0.0
var _stuck_pos := Vector3.ZERO
var _tag_t := 0.0
var act := ""                 # idle habit or reaction layered over walk/idle (PedSocial)
var act_t := 0.0
var act_at := Vector3.ZERO
const TAG_RANGE := 6.0

const MAX_HP := 60.0
const HIT_COOLDOWN_MSEC := 900   # one collision or punch can only register once
const STAGGER_TIME := 0.9
const DOWN_TIME := 4.5
const FLEE_TIME := 7.0
# --- impact grading (relative speed of a vehicle, m/s) ---
const BUMP_SPEED := 2.0       # below: flinch + step aside
const RAGDOLL_SPEED := 6.0    # above: knocked down (articulated ragdoll when a slot is free)
const MAX_RAGDOLLS := 6
const RAGDOLL_RANGE := 70.0   # beyond this from the player a fallen ped just gets up
const RISE_TIME := 0.7       ## plain fall; a ragdolled body takes Ragdoll.GETUP_TIME
const HARASS_WINDOW_MSEC := 40000
var _cs: CollisionShape3D
var _rag: Ragdoll = null
var _hit_log: Array = []       # msec of recent hits (accidental vs repeated)
var _step_dir := Vector3.ZERO  # direction of the stumble / side-step
var _step_t := 0.0             # catch-step window at the end of a stagger
var _after_flee := FLEE_TIME
var _clear_wait := 0.0
var _say_ok_msec := 0
var _far_t := 0.0
var _rise_from := 0.0
var _rise_y := 0.0
var _rise_len := RISE_TIME
var vault := Vault.new()       # UbcDriver reads it off the owner to pick the vault / climb clip
var _vault_at_msec := 0
const VAULT_RANGE := 40.0      # metres from the camera within which anyone bothers going over things
const FAR_SIM := 40.0          # metres from the camera beyond which a calm walker is simulated coarsely
const FAR_EVERY := 4           # physics ticks per step when far
var _far := false
var _far_wait := 0
var _far_dt := 0.0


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
	if role == "johnny":
		model = CharacterBuilder.build_person(Color(0.2, 0.3, 0.5), Color(0.1, 0.1, 0.12), Color(0.15, 0.25, 0.6))
		var chair := CharacterBuilder.build_wheelchair()
		add_child(chair)
		# seated: hide legs below the seat by lowering the person
		CharacterBuilder.sit_in_wheelchair(model)
		WheelchairRider.attach(self, model, chair).roll_home = global_position
	else:
		if look_seed >= 0:
			model = CharacterBuilder.build_person(shirt, pants, hat, Appearance.DEFAULT_SKIN, look_seed, "ped")
		else:
			model = CharacterBuilder.build_person(shirt, pants, hat)
	add_child(model)
	if role != "johnny" and not (self is InteriorNPC):
		preload("res://scripts/gfx/anim_life.gd").give(model, "ped")
	home = global_position
	_label = CharacterBuilder.label(self, display_name, Vector3(0, 2.15, 0), 0.3, Color(1, 1, 1, 0.85))
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	if role == "ped":
		add_to_group("pedestrians")
	if ambient:
		add_to_group("ambient_peds")
		_label.visible = false   # name tag only when the player is close (see _update_tag)
		_stuck_pos = global_position
	if role in ["ped", "lookout", "witness"]:
		add_to_group("witnesses")
	if role == "lookout":
		add_to_group("distractable")
	if role == "ped" and patrol.size() > 1:
		state = "walk"
	if role == "ped":
		# people differ: pace, temper and how they greet you
		walk_speed *= randf_range(0.8, 1.2) * {"jumpy": 1.15, "grumpy": 0.85}.get(PedSocial.temper(self), 1.0)
		PedSocial.attach(self)


func can_witness() -> bool:
	return state != "distracted" and state != "calling" and state != "down" and state != "stagger" and state != "rising"


func is_incapacitated() -> bool:
	return state == "down" or state == "stagger" or state == "rising"


## Non-graphic reaction to a punch, shot or car, graded by impact: a vehicle under BUMP_SPEED is a flinch and a
## side-step, up to RAGDOLL_SPEED a stagger with a catch step, above that (or hp gone) a knock-down. The vehicle
## may pass its velocity in meta "hit_vel" so momentum transfers. Returns false if this hit was ignored
## (wrong role, or still inside the cooldown of the previous hit).
func take_hit(damage: float, kind: String, dir: Vector3) -> bool:
	if role != "ped":
		return false
	var now := Time.get_ticks_msec()
	if now - _last_hit_msec < HIT_COOLDOWN_MSEC or state == "down" or state == "rising":
		return false
	_last_hit_msec = now
	PedSocial.stop(self)   # before the fall poses the body
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	var veh := Vector3.ZERO
	var rel := 0.0
	if kind == "vehicle":
		veh = get_meta("hit_vel", flat * damage / 6.0)
		veh.y = 0.0
		rel = veh.length()
		# soft bumps hurt nobody; harder ones scale with speed
		if rel < BUMP_SPEED:
			damage = 0.0
	hp -= damage
	_hit_log = _hit_log.filter(func(t: int) -> bool: return now - t < HARASS_WINDOW_MSEC)
	_hit_log.append(now)
	var n := _hit_log.size()
	var severe := hp <= 0.0 or (kind == "vehicle" and rel > RAGDOLL_SPEED)
	_after_flee = FLEE_TIME if n == 1 else (9.0 if n == 2 else 14.0)
	var far := 3.0 + 4.0 * float(mini(n, 4) - 1)
	_flee_from = global_position - flat * far
	if severe:
		var launch := Vector3.ZERO
		var spin := Vector3.ZERO
		var height := 1.45 if kind != "gun" else 1.25   # where the blow lands: high ones throw the head back
		if kind == "vehicle":
			launch = veh * 0.55
			if launch.length() > 8.0:
				launch = launch.normalized() * 8.0
			launch.y = clampf(rel * 0.25, 1.5, 3.0)
			height = 0.55   # bumper: the legs go first
			# caught off-centre by the car: spun round as well as thrown
			var side := veh.normalized().cross(flat).y if rel > 0.1 else 0.0
			spin = Vector3.UP * clampf(side * 6.0 + randf_range(-1.0, 1.0), -4.0, 4.0)
		else:
			launch = flat * clampf(damage * 0.05, 0.8, 2.5)
			launch.y = 0.5
		_go_down(launch, spin, kind != "gun", height)
		if kind == "vehicle":
			velocity = Vector3.ZERO if _rag != null else Vector3(launch.x, 2.0, launch.z) * 0.5
	elif kind == "vehicle" and rel < BUMP_SPEED:
		_start_bump(flat, veh)
	else:
		var push := clampf(damage * 0.12, 1.5, 9.0)
		if kind == "vehicle":
			push = clampf(rel * 0.6, 1.5, 4.0)
		velocity = flat * push
		velocity.y = 0.0
		_step_dir = flat
		state = "stagger"
		_hit_t = STAGGER_TIME + (0.4 if kind == "vehicle" else 0.0)
		_step_t = 0.4
		_label.text = "%s (ouch!)" % display_name
	_escalate(kind, n, severe, flat)
	return true


func _start_bump(flat: Vector3, veh: Vector3) -> void:
	# step out of the car's path, to whichever side is closer to clear
	var side := Vector3(-flat.z, 0.0, flat.x)
	if veh.length() > 0.1:
		var heading := veh.normalized()
		var lateral := flat - heading * flat.dot(heading)  # the car passed on this side of us
		if lateral.length() > 0.05:
			side = lateral.normalized()
	_step_dir = side
	state = "bump"
	_hit_t = 0.7
	velocity = side * 2.4
	_label.text = "%s (ope!)" % display_name
	_say(NpcLines.pick("ped_bump")["text"])


## One line per ped per 6 s (the ambient bark leaves peds we already spoke for alone).
func _say(text: String) -> void:
	var now := Time.get_ticks_msec()
	if now < _say_ok_msec or text == "":
		return
	_say_ok_msec = now + 6000
	set_meta("hit_bark", true)
	say_line(text)


## Accidental -> shaken; repeated -> flee further and longer, others nearby panic once, police called through the
## existing Wanted/Missions hooks (one report per ped per window); severe -> bystanders gasp. Never spams.
func _escalate(kind: String, n: int, severe: bool, flat: Vector3) -> void:
	if n >= 2 and not severe:
		_say(NpcLines.pick("ped_hit")["text"])
	if n >= 3 and kind == "punch":
		Missions.notify("ped_threatened")
		Wanted.report_incident("harass:%s" % npc_id, "assault", global_position, 45.0)
	if is_inside_tree():
		if severe:
			PedSocial.event(get_tree(), global_position, 3 if kind != "punch" else 2, self)
		elif kind == "punch" or kind == "gun":
			PedSocial.event(get_tree(), global_position, 2, self)
	if not (severe or n >= 2) or not is_inside_tree():
		return
	var scared := 0
	for o in get_tree().get_nodes_in_group("pedestrians"):
		var other := o as PedNPC
		if other == null or other == self or scared >= 3 or not other.state in ["walk", "idle"]:
			continue
		if other.global_position.distance_to(global_position) < 10.0:
			other.scare(global_position, 4.0 + (3.0 if severe else 0.0))
			scared += 1


## Runs from `from` for `seconds` (a threat, a carjacking). Only ordinary pedestrians panic;
## story characters keep their posts.
func scare(from: Vector3, seconds: float) -> void:
	if role != "ped" or state == "down":
		return
	var away := global_position - from
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.FORWARD
	PedSocial.stop(self)
	_flee_from = global_position - away.normalized() * 3.0
	state = "flee"
	_hit_t = seconds
	_label.text = "%s (scared!)" % display_name


## A short speech bubble over the head; also appears as a subtitle when the player is near.
func say_line(text: String, subtitle := true) -> void:
	var l := get_node_or_null("Bark") as Label3D
	if l == null:
		l = CharacterBuilder.label(self, text, Vector3(0, 2.55, 0), 0.32, Color(1, 0.95, 0.6))
		l.name = "Bark"
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.text = text
	l.visible = true
	_bark_t = 3.0
	var speaker := ("ped_m" if (look_seed & 1) == 0 else "ped_f") if ambient else display_name
	var recording := MissionData.voice_for(speaker, text)
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if subtitle and pl and pl.global_position.distance_to(global_position) < 10.0:
		# single subtitle API; the HUD stays silent because the 3D player below speaks it
		if recording:
			VoiceBank.mark_spatial(display_name, text, recording.get_length())
		VoiceDirector.subtitle(get_tree(), display_name, text)
	VoiceBank.play_at(self, recording, 12.0)
	if recording:
		_bark_t = recording.get_length() + 0.15


func _go_down(launch := Vector3.ZERO, spin := Vector3.ZERO, allow_ragdoll := false, height := -1.0) -> void:
	state = "down"
	knockouts += 1
	_hit_t = DOWN_TIME
	_clear_wait = 0.0
	_far_t = 0.0
	_label.text = "%s (dazed)" % display_name
	_rag = null
	if allow_ragdoll and role == "ped" and is_inside_tree() and Ragdoll.live_count(get_tree()) < MAX_RAGDOLLS:
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		if pl == null or pl.global_position.distance_to(global_position) < RAGDOLL_RANGE:
			_rag = Ragdoll.start(model, launch, spin, Ragdoll.MAX_SPEED, height)
	if _rag != null:
		_cs.set_deferred("disabled", true)  # the bodies lie where the ragdoll lands; the capsule follows its torso
		velocity = Vector3.ZERO
	else:
		model.rotation.x = -PI * 0.5
		model.position.y = 0.25
	if _stars == null:
		_stars = CharacterBuilder.label(self, "* * *", Vector3(0, 0.9, 0), 0.4, Color(1, 0.9, 0.3))
		_stars.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_stars.visible = true


## Free headroom to stand at `p` (ground point)? Checks the world and vehicles with an upright capsule.
func _standing_clear(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.98, 0))
	q.collision_mask = 1 | 4
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _ground_at(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), p + Vector3(0, -4.0, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else p.y


## Called every physics frame once DOWN_TIME has passed. Waits for the ragdoll to settle and for clear space
## above the torso, then snaps the body to the torso (xz) and the ground and starts the rise.
func _try_get_up(delta: float) -> void:
	var spot := global_position
	if _rag != null:
		if not _rag.settled() and _far_t < 1.0:
			return
		var tp := _rag.torso_position()
		spot = Vector3(tp.x, _ground_at(tp), tp.z)
		if _far_t < 1.0 and not _standing_clear(spot):
			var found := false
			for r: float in [0.45, 0.9]:
				for i in 8:
					var c := spot + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * r
					c.y = _ground_at(c)
					if _standing_clear(c):
						spot = c
						found = true
						break
				if found:
					break
			if not found:
				_clear_wait += delta
				if _clear_wait < 8.0:
					return  # something (a car, a wall) is over us: wait
	_rise_len = RISE_TIME
	if _rag != null:
		var yaw := _rag.get_up_yaw()
		_rag.finish()   # blends from the lying pose to standing
		_rag = null
		_cs.disabled = false
		global_position = spot
		reset_physics_interpolation()
		model.rotation = Vector3(0.0, yaw - global_rotation.y, 0.0)
		model.position.y = 0.0
		_rise_len = Ragdoll.GETUP_TIME
	velocity = Vector3.ZERO
	state = "rising"
	_hit_t = _rise_len
	_rise_from = model.rotation.x
	_rise_y = model.position.y
	if _stars:
		_stars.visible = false


func _get_up() -> void:
	model.rotation.x = 0.0
	model.position.y = 0.0
	if _stars:
		_stars.visible = false
	hp = MAX_HP
	state = "flee"
	_hit_t = _after_flee
	_label.text = display_name
	if get_tree().get_nodes_in_group("player").size() > 0:
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		if pl != null and pl.global_position.distance_to(global_position) < 12.0:
			_say(NpcLines.pick("ped_hit")["text"])


func _exit_tree() -> void:
	if _rag != null and is_instance_valid(_rag):
		_rag.queue_free()
	_rag = null


## Pedestrians who find a gun pointed at them panic and run.
func _watch_for_gun(delta: float) -> void:
	if role != "ped" or state in ["flee", "down", "stagger"]:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null or not p.aiming:
		return
	var to := global_position - p.global_position
	to.y = 0.0
	if to.length() > 9.0 or to.length() < 0.2 or p.facing_forward().dot(to.normalized()) < 0.9:
		return
	scare(p.global_position, 8.0)
	say_line(NpcLines.pick("ped_gun")["text"])
	Missions.notify("ped_threatened")


func _recover() -> void:
	state = "walk" if (patrol.size() > 1 or ambient) else "idle"
	_label.text = display_name


func is_distracted() -> bool:
	return state == "distracted"


func start_call() -> void:
	state = "calling"
	_call_t = GameConfig.WITNESS_REPORT_DELAY + 4.0
	_label.text = "%s (calling the cops!)" % display_name


func distract(src: Node3D, lure: Vector3, duration: float) -> void:
	_distract_src = src
	_lure = lure
	_distract_t = duration
	state = "distracted"
	_label.text = "%s (distracted!)" % display_name
	Missions.notify("distracted:" + npc_id)


func reset_state() -> void:
	PedSocial.stop(self)
	if _rag != null and is_instance_valid(_rag):
		_rag.finish(false)
		_rag = null
		_cs.disabled = false
	Ragdoll.stop_get_up(model)
	vault.cancel()
	state = "walk" if (role == "ped" and (patrol.size() > 1 or ambient)) else "idle"
	_label.text = display_name
	model.rotation.x = 0.0
	model.position.y = 0.0
	if _stars:
		_stars.visible = false
	hp = MAX_HP
	global_position = home
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_distract_t = 0.0


func _physics_process(delta: float) -> void:
	# nobody can tell, at 40 m, that a walker steps fifteen times a second without collision or gestures
	var cam := get_viewport().get_camera_3d()
	_far = cam != null and _rag == null and act == "" and state in ["walk", "idle"] and role == "ped" \
		and cam.global_position.distance_squared_to(global_position) > FAR_SIM * FAR_SIM and not has_node("TalkBox")
	if _far:
		_far_dt += delta
		_far_wait += 1
		if _far_wait < FAR_EVERY:
			return
		delta = _far_dt
	_far_wait = 0
	_far_dt = 0.0
	_anim_t += delta
	if _bark_t > 0.0:
		_bark_t -= delta
		if _bark_t <= 0.0 and has_node("Bark"):
			$Bark.visible = false
	_watch_for_gun(delta)
	if ambient:
		_update_tag(delta)
	if act != "" and not state in ["walk", "idle"]:
		PedSocial.stop(self)
	var spd := 0.0
	set_meta("moving", 0.0)
	var held := not _far and role == "ped" and PedSocial.tick(self, delta)
	if vault.active:
		if state in ["walk", "flee"]:
			_hit_t -= delta
			global_position = vault.step(delta)
			velocity = Vector3.ZERO
			return
		vault.cancel()   # hit or scared stiff mid-air
	match state:
		"stagger":
			_hit_t -= delta
			if _hit_t > _step_t:  # skid and wobble
				velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
				model.rotation.x = sin(_anim_t * 18.0) * 0.12
			else:  # catch step: plant a foot and walk it off
				velocity.x = _step_dir.x * 1.5
				velocity.z = _step_dir.z * 1.5
				model.rotation.x = lerpf(model.rotation.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
				spd = 2.0
			velocity.y = velocity.y if not is_on_floor() else -0.5
			move_and_slide()
			if _hit_t <= 0.0:
				model.rotation.x = 0.0
				state = "flee"
				_hit_t = _after_flee
				_label.text = display_name
		"bump":
			_hit_t -= delta
			velocity.x = _step_dir.x * 2.4 * clampf(_hit_t / 0.7 + 0.2, 0.0, 1.0)
			velocity.z = _step_dir.z * 2.4 * clampf(_hit_t / 0.7 + 0.2, 0.0, 1.0)
			velocity.y = velocity.y if not is_on_floor() else -0.5
			move_and_slide()
			model.rotation.z = sin(clampf(_hit_t / 0.7, 0.0, 1.0) * PI) * 0.18  # flinch
			spd = 2.2
			if _hit_t <= 0.0:
				model.rotation.z = 0.0
				_recover()
		"down":
			_hit_t -= delta
			if _rag != null:
				# the capsule rides with the torso so the story logic (labels, distances) follows the body
				var tp := _rag.torso_position()
				global_position = Vector3(tp.x, global_position.y, tp.z)
				var pl := Wanted.player
				if pl != null and is_instance_valid(pl) and pl.global_position.distance_to(global_position) > RAGDOLL_RANGE:
					_far_t = 2.0  # nobody is watching: skip the wait
					_hit_t = minf(_hit_t, 0.0)
			else:
				velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
				velocity.y -= GameConfig.GRAVITY * delta
				move_and_slide()
			if _hit_t <= 0.0:
				_try_get_up(delta)
		"rising":
			_hit_t -= delta
			var k := clampf(_hit_t / _rise_len, 0.0, 1.0)
			model.rotation.x = _rise_from * k * k
			model.position.y = _rise_y * k
			velocity.x = 0.0
			velocity.z = 0.0
			velocity.y = velocity.y if not is_on_floor() else -0.5
			move_and_slide()
			if _hit_t <= 0.0:
				_get_up()
		"flee":
			_hit_t -= delta
			var away := global_position - _flee_from
			away.y = 0.0
			away = away.normalized() if away.length() > 0.05 else Vector3.FORWARD
			spd = _step_toward(global_position + away * 8.0, 4.4, delta)
			if _hit_t <= 0.0:
				_recover()
		"distracted":
			_distract_t -= delta
			if _distract_t <= 0.0:
				state = "idle"
				_label.text = display_name
			else:
				var goal := _distract_src.global_position if is_instance_valid(_distract_src) else _lure
				if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() > 2.0:
					spd = _step_toward(goal, 3.4, delta)
				else:
					_face(goal, delta)
		"calling":
			_call_t -= delta
			if _call_t <= 0.0:
				state = "idle"
				_label.text = display_name
		"walk" when not held:
			if ambient:
				spd = _ambient_walk(delta)
			elif patrol.size() > 1:
				var goal2 := patrol[_patrol_i]
				if Vector2(goal2.x - global_position.x, goal2.z - global_position.z).length() < 0.6:
					_patrol_i = (_patrol_i + 1) % patrol.size()
					if randf() < 0.2:
						PedSocial.idle_break(self)
				else:
					spd = _step_toward(goal2, walk_speed, delta)
		_:
			if role == "johnny" and Wanted.player:
				_face(Wanted.player.global_position, delta)
			elif role == "lookout" and Wanted.player:
				if Wanted.player.global_position.distance_to(global_position) < 18.0:
					_face(Wanted.player.global_position, delta)
				elif global_position.distance_to(home) > 1.0:
					spd = _step_toward(home, 2.6, delta)
	if _far:
		return
	if role != "johnny" and state != "down":
		CharacterBuilder.animate(model, maxf(spd, float(get_meta("moving", 0.0))), _anim_t)
		if role == "ped":
			PedSocial.pose(self)
	if not is_on_floor() and _rag == null:
		velocity.y -= GameConfig.GRAVITY * delta
		move_and_slide()


func _step_toward(goal: Vector3, spd: float, delta: float) -> float:
	var dir := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z).normalized()
	if state == "walk" and role == "ped":
		dir = PedSocial.steer(self, dir)
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	velocity.y = velocity.y if not is_on_floor() else -0.5
	if _far:
		global_position += Vector3(velocity.x, 0.0, velocity.z) * delta   # sidewalks are flat and clear
	else:
		move_and_slide()
		if is_on_wall() and role == "ped" and state in ["walk", "flee"]:
			_try_vault(dir)
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), clampf(10.0 * delta, 0.0, 1.0))
	return spd


## Over a fence or up onto a box instead of grinding against it. Calm walkers only hop what they can clear; only
## somebody running away scrambles up on top of things.
func _try_vault(dir: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now < _vault_at_msec:
		return
	_vault_at_msec = now + 400
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(global_position) > VAULT_RANGE * VAULT_RANGE:
		return
	if vault.plan(self, dir):
		if vault.climbing and state != "flee":
			vault.cancel()
			return
		model.rotation.y = atan2(-dir.x, -dir.z)


func _face(goal: Vector3, delta: float) -> void:
	var d := goal - global_position
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-d.x, -d.z), clampf(6.0 * delta, 0.0, 1.0))


## True while AmbientCrowd may not remove or move this ped (story-safe: only calm walkers qualify).
func ambient_busy() -> bool:
	return state not in ["walk", "idle"] or carjack_victim or has_meta("protected") or has_meta("in_conversation") \
		or has_node("TalkBox") or act in PedSocial.REACTIONS


## Ambient sidewalk walk: follow waypoints supplied by AmbientCrowd, pause now and then,
## and ask for a new route when stuck against a prop.
func _ambient_walk(delta: float) -> float:
	if _pause_t > 0.0:
		_pause_t -= delta
		return 0.0
	if not ambient_next.is_valid():
		return 0.0
	if ambient_goal == Vector3.ZERO:
		ambient_goal = ambient_next.call(self, false)
	if Vector2(ambient_goal.x - global_position.x, ambient_goal.z - global_position.z).length() < 0.6:
		ambient_goal = ambient_next.call(self, false)
		var roll := randf()
		if roll < 0.22:
			PedSocial.idle_break(self)
		elif roll < 0.32:
			_pause_t = randf_range(1.5, 4.0)
		_stuck_pos = global_position
		_stuck_t = 0.0
		return 0.0
	_stuck_t += delta
	if _stuck_t > 1.5:
		if global_position.distance_to(_stuck_pos) < 0.4:
			ambient_goal = ambient_next.call(self, true)
		_stuck_pos = global_position
		_stuck_t = 0.0
	return _step_toward(ambient_goal, walk_speed, delta)


## The name tag only shows when the player is within TAG_RANGE.
func _update_tag(delta: float) -> void:
	_tag_t -= delta
	if _tag_t > 0.0:
		return
	_tag_t = 0.2
	var p := Wanted.player
	var near: bool = p != null and is_instance_valid(p) and p.global_position.distance_to(global_position) < TAG_RANGE
	if _label != null:
		_label.visible = near
