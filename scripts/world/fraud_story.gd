class_name FraudStory
extends Node3D
## Satirical side story in Minneapolis: a crew called the Reimbursables bills the state for children,
## home visits and clinic appointments that do not exist. Every person and business here is invented.
## Aaron checks three front doors, then has a story for the show.

const PAY := 150
const SITES := [
	{"id": "fraud_daycare", "pos": Vector3(120.0, 0, 330.0), "sign": "BRIGHT BEGINNINGS NORTH\nDAYCARE  LICENSED FOR 90", "color": Color(0.86, 0.66, 0.24),
		"where": "the daycare at the west end of the block", "prompt": "Look in the daycare window",
		"text": "Ninety cribs, still in the plastic. The attendance sheet says all ninety had a great day."},
	{"id": "fraud_care", "pos": Vector3(150.0, 0, 330.0), "sign": "NORTHERN LIGHTS CARE PARTNERS\nHOME HEALTH BILLING", "color": Color(0.3, 0.48, 0.62),
		"where": "Northern Lights Care, next door to the daycare", "prompt": "Read the binder on the desk",
		"text": "31 home visits, one aide, one Tuesday. The aide also billed from a pontoon."},
	{"id": "fraud_clinic", "pos": Vector3(150.0, 0, 356.0), "sign": "LAKE COUNTRY WELLNESS\nCLINIC  NOW BILLING", "color": Color(0.42, 0.56, 0.36),
		"where": "the Lake Country clinic, across the lot south of the care office", "prompt": "Try the clinic door",
		"text": "It is a painted door on a brick wall. It has billed $2.3 million in physical therapy."},
]

var game: Node
var found := {}
var _teased := false


func setup(g: Node) -> void:
	game = g
	for s in SITES:
		var pos: Vector3 = s["pos"]
		_front(s["id"], pos, s["sign"], s["color"])
		var it := Interactable.new()
		it.id = s["id"]
		it.prompt = s["prompt"]
		it.radius = 3.0
		it.position = pos + Vector3(0, 0, 5.2)
		add_child(it)
		it.triggered.connect(func(_i: Interactable) -> void: look(str(s["id"])))


func _front(id: String, pos: Vector3, sign_text: String, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos + Vector3(0, 3.0, 0)
	add_child(body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(14.0, 6.0, 8.0)
	cs.shape = sh
	body.add_child(cs)
	_box(body, sh.size, Vector3.ZERO, color, 0.85)
	_box(body, Vector3(14.6, 0.5, 8.6), Vector3(0, 3.2, 0), Color(0.93, 0.95, 0.99), 1.0)   # snow on the roof
	_box(body, Vector3(14.3, 0.3, 8.3), Vector3(0, 2.85, 0), color.darkened(0.45))         # parapet trim
	_box(body, Vector3(14.1, 0.5, 8.1), Vector3(0, -2.75, 0), Color(0.3, 0.29, 0.3))       # footing
	var frame := Color(0.9, 0.9, 0.86)
	# name board over the door
	_box(body, Vector3(11.2, 1.7, 0.1), Vector3(0, 1.45, 4.05), color.darkened(0.6))
	var l := CharacterBuilder.label(body, sign_text, Vector3(0, 1.45, 4.12), 0.55, Color(1, 0.98, 0.92))
	l.visibility_range_end = 120.0
	if id == "fraud_clinic":
		# brick coursing, and a "door" that is only paint: no frame depth, no step, one drawn knob
		for row in 11:
			var y := -2.3 + row * 0.26
			_box(body, Vector3(13.9, 0.03, 0.02), Vector3(0, y, 4.01), color.darkened(0.35))
		_box(body, Vector3(1.5, 2.5, 0.03), Vector3(0, -1.75, 4.025), Color(0.05, 0.04, 0.04))
		_box(body, Vector3(1.34, 2.36, 0.03), Vector3(0, -1.78, 4.035), Color(0.55, 0.3, 0.16), 1.0)
		for py in [-1.2, -2.35]:
			_box(body, Vector3(0.95, 0.8, 0.02), Vector3(0, py, 4.052), Color(0.43, 0.23, 0.12), 1.0)
		_box(body, Vector3(0.14, 0.14, 0.02), Vector3(0.45, -1.75, 4.066), Color(0.95, 0.82, 0.35), 1.0)
	else:
		_box(body, Vector3(1.72, 2.6, 0.14), Vector3(0, -1.7, 4.03), frame)
		_box(body, Vector3(1.4, 2.4, 0.14), Vector3(0, -1.8, 4.07), Color(0.16, 0.1, 0.08), 0.7)
		_box(body, Vector3(0.9, 0.7, 0.03), Vector3(0, -1.1, 4.15), Color(0.3, 0.46, 0.6), 0.1)
		_box(body, Vector3(0.08, 0.24, 0.08), Vector3(0.5, -1.85, 4.18), Color(0.85, 0.72, 0.35), 0.3)
		_box(body, Vector3(2.4, 0.16, 0.9), Vector3(0, -2.92, 4.45), Color(0.55, 0.56, 0.6))   # step
	for sx in [-4.2, 4.2]:
		_box(body, Vector3(3.3, 2.1, 0.08), Vector3(sx, -1.1, 4.02), frame)
		_box(body, Vector3(3.0, 1.8, 0.08), Vector3(sx, -1.1, 4.05), Color(0.2, 0.32, 0.44), 0.1)
		if id == "fraud_daycare":   # the ninety cribs: flat-packs still wrapped, stacked to the glass
			for n in 9:
				_box(body, Vector3(0.82, 0.3, 0.02), Vector3(sx - 0.95 + (n % 3) * 0.95 + 0.04 * (n / 3), -1.8 + (n / 3) * 0.33, 4.1), Color(0.72, 0.6, 0.4))
				_box(body, Vector3(0.12, 0.3, 0.02), Vector3(sx - 0.95 + (n % 3) * 0.95, -1.8 + (n / 3) * 0.33, 4.115), Color(0.85, 0.88, 0.92), 0.2)
		_box(body, Vector3(0.09, 1.8, 0.05), Vector3(sx, -1.1, 4.12), frame)   # mullion and sill
		_box(body, Vector3(3.45, 0.14, 0.24), Vector3(sx, -2.17, 4.1), frame)


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color, rough := 0.85) -> void:
	CharacterBuilder.mesh(parent, CharacterBuilder.box(size), at, CharacterBuilder.mat(color, rough))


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
	if found.is_empty() and p.distance_to(Vector3(135.0, 0.0, 338.0)) < 45.0 and not done():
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
		_teased = true
		found[id] = true
		if found.size() < SITES.size():
			game.hud.show_hint("%s\nClue %d of %d. Next: %s." % [s["text"], found.size(), SITES.size(), _next_stop()])
			return
		SaveManager.flags["fraud_aired"] = true
		Economy.add_cash(PAY)
		SaveManager.save_game()
		game.hud.show_hint("Steel Toe exclusive: the Reimbursables. The tip line lights up. +$%d" % PAY)
