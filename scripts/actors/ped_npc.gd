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
		model = CharacterBuilder.build_person(shirt, pants, hat)
	add_child(model)
	home = global_position
	_label = CharacterBuilder.label(self, display_name, Vector3(0, 2.15, 0), 0.3, Color(1, 1, 1, 0.85))
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	if role == "ped":
		add_to_group("pedestrians")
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


func _recover() -> void:
	state = "walk" if patrol.size() > 1 else "idle"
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
	state = "walk" if (role == "ped" and patrol.size() > 1) else "idle"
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
