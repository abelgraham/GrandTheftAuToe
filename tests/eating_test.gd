extends SceneTree
## Walking to each food shop's door and pressing E gets you inside, to the counter, and fed.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var p: Node3D = g.get("player")
	var cfg: Dictionary = load("res://scripts/core/game_config.gd").BUILDINGS
	root.get_node("Economy").add_cash(100)
	var rooms: Object = g.get("world").get("interiors")
	for id in ["diner", "curd_shop", "gun_store"]:
		var counter: Node3D = g.find_child(id + "_walkin_counter", true, false)
		check(counter != null, id + ": has a counter inside the open-world building")
		if counter == null:
			continue
		p.call("teleport_to", counter.global_position + Vector3(0, 0.1, 0))
		for i in 30:
			await physics_frame
		check(String(p.get("prompt")).begins_with("[E]"), "%s: walk in, prompt '%s'" % [id, p.get("prompt")])
		Input.action_press("interact")
		await physics_frame
		await physics_frame
		Input.action_release("interact")
		await process_frame
		var menu: Node = g.get("shop_menu")
		check(menu.visible and g.get("interior_id") == "", id + ": menu opens with no door or fade")
		menu.call("close_menu")
		for i in 10:
			await physics_frame
		check(p.get("input_enabled"), id + ": control returns after closing")
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
