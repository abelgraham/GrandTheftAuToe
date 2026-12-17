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
const TAG_RANGE := 6.0

const MAX_HP := 60.0
const HIT_COOLDOWN_MSEC := 900   # one collision or punch can only register once
const STAGGER_TIME := 0.9
const DOWN_TIME := 4.5
const FLEE_TIME := 7.0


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
	if role == "johnny":
		model = CharacterBuilder.build_person(Color(0.2, 0.3, 0.5), Color(0.1, 0.1, 0.12), Color(0.15, 0.25, 0.6))
		var chair := CharacterBuilder.build_wheelchair()
		add_child(chair)
		# seated: hide legs below the seat by lowering the person
		model.position = Vector3(0, -0.4, 0.02)
		CharacterBuilder.seat_pose(model)
	else:
		if look_seed >= 0:
			model = CharacterBuilder.build_person(shirt, pants, hat, Appearance.DEFAULT_SKIN, look_seed, "ped")
		else:
			model = CharacterBuilder.build_person(shirt, pants, hat)
	add_child(model)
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


func can_witness() -> bool:
	return state != "distracted" and state != "calling" and state != "down" and state != "stagger"


func is_incapacitated() -> bool:
	return state == "down" or state == "stagger"


## Non-graphic reaction to a punch, shot or car. Returns false if this hit was ignored
## (wrong role, or still inside the cooldown of the previous hit).
func take_hit(damage: float, kind: String, dir: Vector3) -> bool:
	if role != "ped":
		return false
	var now := Time.get_ticks_msec()
	if now - _last_hit_msec < HIT_COOLDOWN_MSEC or state == "down":
		return false
	_last_hit_msec = now
	hp -= damage
	_flee_from = global_position - dir.normalized() * 3.0
	var push := clampf(damage * 0.12, 1.5, 9.0)
	velocity = Vector3(dir.x, 0, dir.z).normalized() * push
	velocity.y = 2.0 if kind == "vehicle" else 0.0
	if hp <= 0.0 or (kind == "vehicle" and damage >= 40.0):
		_go_down()
	else:
		state = "stagger"
		_hit_t = STAGGER_TIME
		_label.text = "%s (ouch!)" % display_name
	return true


## Runs from `from` for `seconds` (a threat, a carjacking). Only ordinary pedestrians panic;
## story characters keep their posts.
func scare(from: Vector3, seconds: float) -> void:
	if role != "ped" or state == "down":
		return
	var away := global_position - from
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.FORWARD
	_flee_from = global_position - away.normalized() * 3.0
	state = "flee"
	_hit_t = seconds
	_label.text = "%s (scared!)" % display_name


## A short speech bubble over the head; also appears as a subtitle when the player is near.
func say_line(text: String) -> void:
	var l := get_node_or_null("Bark") as Label3D
	if l == null:
		l = CharacterBuilder.label(self, text, Vector3(0, 2.55, 0), 0.32, Color(1, 0.95, 0.6))
		l.name = "Bark"
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.text = text
	l.visible = true
	_bark_t = 3.0
	var speaker := ("ped_m" if (look_seed & 1) == 0 else "ped_f") if ambient else display_name
	var recording := NpcLines.for_subtitle(speaker, text)
	var source := get_node_or_null("Speech") as AudioStreamPlayer3D
	if source:
		source.stop()
	if recording:
		if not source:
			source = AudioStreamPlayer3D.new()
			source.name = "Speech"
			add_child(source)
			source.position.y = 1.6
			source.max_distance = 12.0
		source.stream = recording
		source.play()
		_bark_t = recording.get_length() + 0.15


func _go_down() -> void:
	state = "down"
	knockouts += 1
	_hit_t = DOWN_TIME
	_label.text = "%s (dazed)" % display_name
	model.rotation.x = -PI * 0.5
	model.position.y = 0.25
	if _stars == null:
		_stars = CharacterBuilder.label(self, "* * *", Vector3(0, 0.9, 0), 0.4, Color(1, 0.9, 0.3))
		_stars.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_stars.visible = true


func _get_up() -> void:
	model.rotation.x = 0.0
	model.position.y = 0.0
	if _stars:
		_stars.visible = false
	hp = MAX_HP
	state = "flee"
	_hit_t = FLEE_TIME
	_label.text = display_name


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
	_anim_t += delta
	if _bark_t > 0.0:
		_bark_t -= delta
		if _bark_t <= 0.0 and has_node("Bark"):
			$Bark.visible = false
	_watch_for_gun(delta)
	if ambient:
		_update_tag(delta)
	var spd := 0.0
	match state:
		"stagger":
			_hit_t -= delta
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			move_and_slide()
			model.rotation.x = sin(_anim_t * 18.0) * 0.12
			if _hit_t <= 0.0:
				model.rotation.x = 0.0
				state = "flee"
				_hit_t = FLEE_TIME
				_label.text = display_name
		"down":
			_hit_t -= delta
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			velocity.y -= GameConfig.GRAVITY * delta
			move_and_slide()
			if _hit_t <= 0.0:
				_get_up()
		"flee":
			_hit_t -= delta
			spd = _step_toward(_flee_from if global_position.distance_to(_flee_from) > 1.0 else global_position + (global_position - _flee_from) * 3.0, 4.4, delta)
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
		"walk":
			if ambient:
				spd = _ambient_walk(delta)
			elif patrol.size() > 1:
				var goal2 := patrol[_patrol_i]
				if Vector2(goal2.x - global_position.x, goal2.z - global_position.z).length() < 0.6:
					_patrol_i = (_patrol_i + 1) % patrol.size()
				else:
					spd = _step_toward(goal2, 1.7, delta)
		_:
			if role == "johnny" and Wanted.player:
				_face(Wanted.player.global_position, delta)
			elif role == "lookout" and Wanted.player:
				if Wanted.player.global_position.distance_to(global_position) < 18.0:
					_face(Wanted.player.global_position, delta)
				elif global_position.distance_to(home) > 1.0:
					spd = _step_toward(home, 2.6, delta)
	if role != "johnny" and state != "down":
		CharacterBuilder.animate(model, spd, _anim_t)
	if not is_on_floor():
		velocity.y -= GameConfig.GRAVITY * delta
		move_and_slide()


func _step_toward(goal: Vector3, spd: float, delta: float) -> float:
	var dir := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z).normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	velocity.y = velocity.y if not is_on_floor() else -0.5
	move_and_slide()
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), clampf(10.0 * delta, 0.0, 1.0))
	return spd


func _face(goal: Vector3, delta: float) -> void:
	var d := goal - global_position
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-d.x, -d.z), clampf(6.0 * delta, 0.0, 1.0))


## True while AmbientCrowd may not remove or move this ped (story-safe: only calm walkers qualify).
func ambient_busy() -> bool:
	return state not in ["walk", "idle"] or carjack_victim or has_meta("protected") or has_meta("in_conversation")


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
		if randf() < 0.12:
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
