class_name InteriorNPC
extends PedNPC
## Somebody at home / at work inside an enterable building (see Interiors). Holds a pose (sitting, cooking,
## working the counter) instead of walking. A gun makes them put their hands up and stay put: no running into walls.
## A punch or a shot is handled by PedNPC as usual.

var pose := "stand"      # sit | cook | work | stand
var cowering := false
var digger := false
var _digger_n := 0
const DIGGER_LINES := ["Oh, hiya! Johnny's out, eh? I'm Digger.", "Sorry, sorry. Boots off if you're stayin', bud.",
	"I made a poutine. It was for two. It was for me.", "Back home we call this a mild one, eh.",
	"You want a double-double? I got the good kettle on.", "Johnny says you do a radio show. That's real nice, eh."]
var _posed := false
var _phase := 0.0


func _ready() -> void:
	super()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.visible = false
	_phase = float(look_seed % 100) * 0.13
	preload("res://scripts/gfx/anim_life.gd").give(model, pose)


## A round, cheerful Canadian who has the run of Johnny's house.
func become_digger() -> void:
	digger = true
	npc_id = "digger"
	display_name = "Digger"
	_label.text = display_name
	var at := model.position
	var old := model
	model = CharacterBuilder.build_person(Color(0.72, 0.1, 0.1), Color(0.13, 0.18, 0.32), Color(0, 0, 0, 0),
		Color(0.93, 0.74, 0.64), 2868, "digger")
	model.position = at
	add_child(model)
	preload("res://scripts/gfx/anim_life.gd").give(model, pose)
	old.queue_free()
	var talk := get_node_or_null("Talk")
	if talk:
		talk.set("prompt", "Talk to Digger")


func say_line(text: String, subtitle := true) -> void:
	if digger and not text.is_empty():
		text = DIGGER_LINES[_digger_n % DIGGER_LINES.size()]
		_digger_n += 1
	super(text, subtitle)


func _watch_for_gun(_delta: float) -> void:
	pass   # Interiors decides (one reaction per visit, never every frame)


func scare(_from: Vector3, _seconds: float) -> void:
	if state != "down":
		cowering = true


func _physics_process(delta: float) -> void:
	if state != "idle":
		if _posed:
			_unpose()
		super(delta)
		return
	_anim_t += delta
	if _bark_t > 0.0:
		_bark_t -= delta
		if _bark_t <= 0.0 and has_node("Bark"):
			$Bark.visible = false
	_apply_pose()
	if not model.has_meta("parts"):
		return
	# talk, head turns and the odd bit of work
	if not cowering:
		PedSocial.tick(self, delta)
	(_part("head")).rotation.y = float(model.get_meta("look_yaw", 0.0))


func _part(n: String) -> Node3D:
	return (model.get_meta("parts") as Dictionary)[n] as Node3D


func _apply_pose() -> void:
	if not model.has_meta("parts"):
		return
	_posed = true
	var t := _anim_t * 2.2 + _phase
	if pose == "sit":
		CharacterBuilder.seat_pose(model)
		model.position.y = -0.4
		_part("armR").rotation.x = 0.45 + maxf(sin(t * 0.5), 0.0) * 0.35   # a sip now and then
	else:
		model.position.y = 0.0
		for s in ["L", "R"]:
			_part("leg" + s).rotation.x = 0.0
			_part("knee" + s).rotation.x = 0.0
		var swing := 0.0 if pose == "stand" else 1.0
		_part("armL").rotation.x = 0.15 + swing * (0.55 + sin(t) * 0.18)
		_part("armR").rotation.x = 0.15 + swing * (0.6 + sin(t * 1.7) * 0.25)
		_part("elbowL").rotation.x = 0.2 + swing * 0.6
		_part("elbowR").rotation.x = 0.2 + swing * 0.6
	if cowering:
		for s in ["L", "R"]:
			_part("arm" + s).rotation.x = 2.7
			_part("elbow" + s).rotation.x = 0.4


func _unpose() -> void:
	_posed = false
	model.position.y = 0.0
	for n in ["legL", "legR", "kneeL", "kneeR", "armL", "armR", "elbowL", "elbowR", "torso"]:
		_part(n).rotation.x = 0.0
