extends SceneTree
## F12 mod menu: opens, pauses, and its buttons do what they say.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _press(menu: Node, text: String) -> void:
	for b in menu.find_children("*", "Button", true, false):
		if b.text == text:
			b.pressed.emit()
			return
	check(false, "button exists: " + text)


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var menu: Node = g.get_node("ModMenu")
	var eco: Node = root.get_node("Economy")
	var wanted: Node = root.get_node("Wanted")
	var key := InputEventKey.new()
	key.keycode = KEY_F12
	key.pressed = true
	Input.parse_input_event(key)
	for i in 3:
		await process_frame
	check(menu.is_open and paused, "F12 opens it and pauses")
	var cash: int = eco.cash
	_press(menu, "+$100")
	check(eco.cash == cash + 100, "money")
	_press(menu, "All guns, full ammo")
	check(g.player.weapon_id != "fists", "guns (%s)" % g.player.weapon_id)
	_press(menu, "6 stars")
	check(wanted.heat == 6, "six stars (%d)" % wanted.heat)
	_press(menu, "Clear stars")
	check(wanted.heat == 0, "cleared")
	var cars := get_nodes_in_group("vehicles").size()
	for style in ["Sedan", "Muscle", "Supercar", "Wagon"]:
		_press(menu, style)
	check(get_nodes_in_group("vehicles").size() == cars + 4, "cars spawned (%d)" % (get_nodes_in_group("vehicles").size() - cars))
	_press(menu, "Rockville")
	check(g.player.global_position.x < -300.0, "teleport")
	_press(menu, "Bigger")
	_press(menu, "Close (F12)")
	check(not menu.is_open and not paused, "closes and unpauses")
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
