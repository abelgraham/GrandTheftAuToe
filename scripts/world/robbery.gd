extends Node
## Shop robberies (story mode). Aim a gun at the clerk (hold right mouse) for a moment and they put
## their hands up; the register then opens (hold E). Taking the cash trips the silent alarm: heat
## rises and the clerk shoves you out the door. The register holds at most TILL_CAP, empties when
## robbed and refills slowly (TILL_REFILL_SECONDS for a full till), so coming back later pays a
## little but is never unlimited money. Interrupting the threat resets it; leaving cleans up.
##
## Owned by the game scene: `game` provides player, hud, interior_id and _interiors.

const TILL_LOCAL := Vector3(2.4, 0, -2.0)
const AIM_CONE := 0.93          # cos of the half-angle the barrel must stay within
const AIM_RANGE := 8.0
const LINES := {
	"guns": ["Whoa, easy! It's all insured! Take it!", "Take it, take it! Just don't pop anyone!"],
	"curd_shop": ["Not the curds! ...Okay, the register. TAKE THE REGISTER.", "Oh geez. Oh geez oh geez. It's in the drawer!"],
	"diner": ["Hon, there's mostly tips in there!", "Easy, sweetheart. I've got a spatula and I'm not afraid to ask."],
}

var game: Node
var _intimidate := {}  # shop id -> seconds the barrel has been on the clerk
var _scared := {}      # shop id -> seconds left with hands up
var _interactables := {}


func setup(g: Node) -> void:
	game = g
	for id in GameConfig.BUILDINGS:
		_intimidate[id] = 0.0
		_scared[id] = 0.0
		var it: Interactable = game._make_interactable(id + "_till", "Empty the register", (GameConfig.BUILDINGS[id]["origin"] as Vector3) + TILL_LOCAL, 1.9, 1.2)
		it.availability_check = func() -> bool: return game.interior_id == id and is_scared(id) and till(id) > 0
		it.blocked_prompt = ""
		it.triggered.connect(func(_i: Interactable) -> void: _take_cash(id))
		_interactables[id] = it
		# a hint when the till is reachable but the clerk has not been threatened yet
		it.blocked_prompt = "Aim a gun at the clerk first (hold right mouse)"
		it.is_shown_override = func() -> bool: return game.interior_id == id and game.player.weapon_id != Weapons.FISTS


func till(id: String) -> int:
	return int(Economy.tills.get(id, GameConfig.TILL_CAP) if GameConfig.BUILDINGS.has(id) else 0)


func is_scared(id: String) -> bool:
	return float(_scared.get(id, 0.0)) > 0.0


func is_threatening(id: String) -> bool:
	return is_scared(id)


func clerk_of(id: String) -> Node3D:
	var root: Node = game._interiors.get(id)
	return root.get_node_or_null("Clerk") as Node3D if root else null


## Clean state after leaving (or being thrown out of) a shop.
func reset_visit(id: String) -> void:
	_intimidate[id] = 0.0
	_scared[id] = 0.0
	_set_hands(id, false)


func _physics_process(delta: float) -> void:
	if game == null:
		return
	for id in Economy.tills:
		Economy.tills[id] = minf(float(GameConfig.TILL_CAP), float(Economy.tills[id]) + GameConfig.TILL_CAP / GameConfig.TILL_REFILL_SECONDS * delta)
	var id: String = game.interior_id
	if id == "":
		for k in _scared:
			if float(_scared[k]) > 0.0 or float(_intimidate[k]) > 0.0:
				reset_visit(k)
		return
	var clerk := clerk_of(id)
	if clerk == null:
		return
	if is_scared(id):
		_scared[id] = float(_scared[id]) - delta
		if _scared[id] <= 0.0:
			reset_visit(id)   # the clerk calms down and puts their hands back
			game.hud.show_hint("The clerk has calmed down.")
		return
	var p: Player = game.player
	var aimed := p.aiming and _on_target(p, clerk)
	if aimed:
		_intimidate[id] = float(_intimidate[id]) + delta
		if float(_intimidate[id]) >= GameConfig.ROBBERY_INTIMIDATE_SECONDS:
			_scare(id, clerk)
	else:
		_intimidate[id] = maxf(0.0, float(_intimidate[id]) - delta * 2.0)   # lowering the gun breaks it off


func _on_target(p: Player, clerk: Node3D) -> bool:
	var to := clerk.global_position - p.global_position
	to.y = 0.0
	if to.length() > AIM_RANGE or to.length() < 0.2:
		return false
	return p.facing_forward().dot(to.normalized()) >= AIM_CONE


func _scare(id: String, clerk: Node3D) -> void:
	_scared[id] = GameConfig.ROBBERY_SCARED_SECONDS
	_set_hands(id, true)
	var lines: Array = LINES[GameConfig.BUILDINGS[id]["kind"] if GameConfig.BUILDINGS[id]["kind"] == "guns" else id]
	game.hud.show_subtitle("Clerk", str(lines[randi() % lines.size()]), 3.2)
	game.hud.show_hint("Hands up! Empty the register (hold E).")
	Missions.notify("threatened:" + id)


func _set_hands(id: String, up: bool) -> void:
	var clerk := clerk_of(id)
	if clerk == null or not clerk.has_meta("parts"):
		return
	var parts: Dictionary = clerk.get_meta("parts")
	for side in ["armL", "armR"]:
		(parts[side] as Node3D).rotation.x = 2.7 if up else 0.0
		(parts[side] as Node3D).rotation.z = (-0.25 if side == "armL" else 0.25) if up else 0.0
	for side in ["elbowL", "elbowR"]:
		(parts[side] as Node3D).rotation.x = 0.35 if up else 0.0
	var tag := clerk.get_node_or_null("HandsUp") as Label3D
	if up and tag == null:
		tag = CharacterBuilder.label(clerk, "HANDS UP!", Vector3(0, 2.4, 0), 0.4, Color(1, 0.85, 0.3))
		tag.name = "HandsUp"
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	if tag:
		tag.visible = up


func _take_cash(id: String) -> void:
	var amount := till(id)
	if amount <= 0 or not is_scared(id) or game.interior_id != id:
		return
	Economy.tills[id] = 0.0
	Economy.add_cash(amount)
	_scared[id] = maxf(float(_scared[id]), 6.0)
	game.hud.show_hint("Took $%d. The silent alarm is going off - get out!" % amount)
	Wanted.commit_crime("robbery", game.player.global_position, true, "the silent alarm")
	Missions.notify("robbed:" + id)
