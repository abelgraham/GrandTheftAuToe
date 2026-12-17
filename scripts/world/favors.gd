extends Node
## NPC conversations and favors (story mode). Doris, the neighbour at the snowbank, will chat, remark
## on Aaron's weight, and ask for a slice of pie from the Hotdish Hut. The favor has a start, an
## objective, a reward and consequences: eat the pie and she remembers (no more favors this
## session, a frostier greeting); refuse and she sulks; deliver it and she becomes friendly.
##
## Owned by the game scene (`game` gives player, hud, doris, shop logic). All state is per session;
## nothing here touches the save file or the online server.

const PIE_ITEM := "pie"
const REWARD := 35

var game: Node
var menu: Node
var talk_it: Interactable
var angry := false       # ate the delivery
var refused := 0         # times Aaron turned the favor down
var favor_done := false  # delivered
var carrying_pie := false
var _state := "root"


func setup(g: Node) -> void:
	game = g
	menu = load("res://scripts/ui/dialogue_menu.gd").new()
	game.add_child(menu)
	menu.chosen.connect(_on_choice)
	menu.closed.connect(func() -> void: game.player.input_enabled = true)
	talk_it = game._make_interactable("doris_talk", "Talk to Doris", game.doris.global_position, 2.4)
	talk_it.availability_check = func() -> bool: return not menu.visible and game.interior_id == "" and Missions.current_step_id() != "pie_deliver" or false
	talk_it.triggered.connect(func(_i: Interactable) -> void: talk())
	Missions.register_hook("pie_delivered", _pie_delivered)
	Missions.mission_failed.connect(func(_id: String, _r: String) -> void: carrying_pie = false)


func _unhandled_input(event: InputEvent) -> void:
	if menu != null and menu.visible and event.is_action_pressed("pause"):
		menu.close_menu()
		get_viewport().set_input_as_handled()


func _weight_tier() -> int:
	return FoodShop.tier(SaveManager.weight)


func talk() -> void:
	if menu.visible or game.player.in_vehicle != null:
		return
	game.player.input_enabled = false
	game.player.velocity = Vector3.ZERO
	_root()


func _root() -> void:
	_state = "root"
	var line: String = NpcLines.pick("doris.greet")["text"]
	if angry:
		line = "Oh. It's YOU. I know what you did to that pie."
	elif favor_done:
		line = "My hero! Come in any time, dear."
	elif refused > 0:
		line = "Oh, it's you. Changed your mind about the pie?"
	elif _weight_tier() >= 2:
		line = "Dear, you're looking... well-fed. The curds, I assume?"
	menu.open("Doris", line, ["Just chatting", "Need anything?", "Goodbye"])


func _on_choice(i: int) -> void:
	match _state:
		"root":
			match i:
				0:
					_chat()
				1:
					_ask()
				_:
					menu.close_menu()
		"offer":
			if i == 0:
				_accept()
			else:
				refused += 1
				menu.open("Doris", "Hmph. Young people. Never a minute for the elderly.", ["Sorry, Doris", "Goodbye"])
				_state = "after"
		_:
			if i == 0 and _state == "chat":
				_root()
			else:
				menu.close_menu()


func _chat() -> void:
	_state = "chat"
	var tier := _weight_tier()
	var line: String = NpcLines.pick("doris_chat")["text"]
	if tier > 0:
		line = str(NpcLines.pick("clerk_weight_%d" % mini(tier, 3))["text"])
	menu.open("Doris", line, ["Ha. Anything else?", "Goodbye"])


func _ask() -> void:
	if angry:
		menu.open("Doris", "Not after the pie incident. Go ask the dog.", ["...Fair", "Goodbye"])
		_state = "after"
	elif favor_done:
		menu.open("Doris", "Nothing, dear. You've done plenty.", ["Anytime", "Goodbye"])
		_state = "after"
	elif Missions.is_active():
		menu.open("Doris", "You look busy, dear. Finish what you're doing first.", ["Okay", "Goodbye"])
		_state = "after"
	else:
		_state = "offer"
		menu.open("Doris", "I'd do anything for a slice of sour cream raisin from the Hotdish Hut. I'll pay you $%d, and it costs you $5." % REWARD,
			["Sure, I'll get it", "No thanks"])


func _accept() -> void:
	menu.close_menu()
	carrying_pie = false
	Missions.start(MissionData.make_favor("doris_pie"))
	game.hud.show_hint("Favor: pie for Doris")


## Called by Game._on_purchased with the shop result. Returns true when the favor consumed it.
func on_purchase(result: Dictionary) -> bool:
	if str(result.get("kind", "")) != "food":
		return false
	if Missions.current_step_id() == "pie_buy" and str(result.get("item", "")) == PIE_ITEM:
		carrying_pie = true
		game.shop_menu.close_menu()
		game.hud.show_hint("Pie bagged. Take it to Doris, uneaten.")
		Missions.notify("bagged:pie")
		return true
	if carrying_pie:
		carrying_pie = false
		angry = true
		Missions.fail("You ate Doris's pie. She will remember this.", "FAVOR FAILED")
	return false


func _pie_delivered() -> void:
	carrying_pie = false
	favor_done = true
	game.doris.say_line(NpcLines.pick("doris.thanks")["text"])
