class_name FraudStory
extends Node3D
## Satirical side story in Minneapolis: a crew called the Reimbursables bills the state for children,
## home visits and clinic appointments that do not exist. Every person and business here is invented.
## Aaron checks three front doors, then has a story for the show.

const PAY := 150
const SITES := [
	{"id": "fraud_daycare", "pos": Vector3(120.0, 0, 330.0), "sign": "BRIGHT BEGINNINGS NORTH\nDAYCARE  LICENSED FOR 90", "color": Color(0.86, 0.66, 0.24),
		"where": "the daycare on the north side of the block", "prompt": "Look in the daycare window",
		"text": "Ninety cribs, still in the plastic. The attendance sheet says all ninety had a great day."},
	{"id": "fraud_care", "pos": Vector3(150.0, 0, 330.0), "sign": "NORTHERN LIGHTS CARE PARTNERS\nHOME HEALTH BILLING", "color": Color(0.3, 0.48, 0.62),
		"where": "Northern Lights Care, next door to the daycare", "prompt": "Read the binder on the desk",
		"text": "31 home visits, one aide, one Tuesday. The aide also billed from a pontoon."},
	{"id": "fraud_clinic", "pos": Vector3(150.0, 0, 356.0), "sign": "LAKE COUNTRY WELLNESS\nCLINIC  NOW BILLING", "color": Color(0.42, 0.56, 0.36),
		"where": "the Lake Country clinic behind the care office", "prompt": "Try the clinic door",
		"text": "It is a painted door on a brick wall. It has billed $2.3 million in physical therapy."},
]

var game: Node
var found := {}
var _teased := false


func setup(g: Node) -> void:
	game = g
	for s in SITES:
		var pos: Vector3 = s["pos"]
		_front(pos, s["sign"], s["color"])
		var it := Interactable.new()
		it.id = s["id"]
		it.prompt = s["prompt"]
		it.radius = 3.0
		it.position = pos + Vector3(0, 0, 5.2)
		add_child(it)
		it.triggered.connect(func(_i: Interactable) -> void: look(str(s["id"])))


func _front(pos: Vector3, sign_text: String, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos + Vector3(0, 3.0, 0)
	add_child(body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(14.0, 6.0, 8.0)
	cs.shape = sh
	body.add_child(cs)
	CharacterBuilder.mesh(body, CharacterBuilder.box(sh.size), Vector3.ZERO, CharacterBuilder.mat(color, 0.85))
	CharacterBuilder.mesh(body, CharacterBuilder.box(Vector3(14.6, 0.5, 8.6)), Vector3(0, 3.2, 0), CharacterBuilder.mat(Color(0.93, 0.95, 0.99), 1.0))
	CharacterBuilder.mesh(body, CharacterBuilder.box(Vector3(1.4, 2.4, 0.12)), Vector3(0, -1.8, 4.05), CharacterBuilder.mat(Color(0.16, 0.1, 0.08), 0.7))
	for sx in [-4.2, 4.2]:
		CharacterBuilder.mesh(body, CharacterBuilder.box(Vector3(3.0, 1.8, 0.12)), Vector3(sx, -1.2, 4.05), CharacterBuilder.mat(Color(0.3, 0.46, 0.6), 0.1))
	var l := CharacterBuilder.label(body, sign_text, Vector3(0, 1.4, 4.12), 0.55, Color(1, 0.98, 0.92))
	l.visibility_range_end = 120.0


func done() -> bool:
	return bool(SaveManager.flags.get("fraud_aired", false))


func _next_stop() -> String:
	for s in SITES:
		if not found.has(s["id"]):
			return s["where"]
	return ""


## Walking up to the block is how the story is found: say so once.
func _process(_delta: float) -> void:
	if game == null or _teased or game.player == null or Engine.get_process_frames() % 20 != 0:
		return
	var p: Vector3 = game.player.global_position
	if p.distance_to(Vector3(135.0, 0.0, 338.0)) < 45.0 and not done():
		_teased = true
		game.hud.show_hint("Three new businesses on one block, all billing the state. Sounds like a show. Start at the daycare.")


func look(id: String) -> void:
	if game == null:
		return
	for s in SITES:
		if s["id"] != id:
			continue
		if done() or found.has(id):
			game.hud.show_hint(s["text"])
			return
		found[id] = true
		if found.size() < SITES.size():
			game.hud.show_hint("%s\nClue %d of %d. Next: %s." % [s["text"], found.size(), SITES.size(), _next_stop()])
			return
		SaveManager.flags["fraud_aired"] = true
		Economy.add_cash(PAY)
		SaveManager.save_game()
		game.hud.show_hint("Steel Toe exclusive: the Reimbursables. The tip line lights up. +$%d" % PAY)
