extends SceneTree
## Sitting on a counter stool in the food shops: sit (E), the waitress's menu opens, eat while
## seated, stand up (E), and the cops forcing Aaron out clears the seat.
##   godot --headless --path . -s tests/stool_test.gd
var fails := 0
var g: Node
var EC: Node
var SM: Node
var WT: Node
var out := ""


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _until(cond: Callable, timeout: float) -> void:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1


func _tap(action: String, secs := 0.15) -> void:
	Input.action_press(action)
	await create_timer(secs).timeout
	Input.action_release(action)
	await create_timer(0.1).timeout


func _shot(name: String) -> void:
	if out.is_empty():
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	EC = root.get_node("Economy")
	SM = root.get_node("SaveManager")
	WT = root.get_node("Wanted")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	root.get_node("Missions").abort()
	var p: Node = g.player
	for id in ["diner", "curd_shop"]:
		var b: Dictionary = GameConfig.BUILDINGS[id]
		p.teleport_to((b["door"] as Vector3) + Vector3(0, 0.1, 0))
		await create_timer(0.5).timeout
		await _tap("interact")
		await _until(func(): return g.interior_id == id, 5.0)
		await create_timer(0.4).timeout
		var o: Vector3 = b["origin"]
		p.teleport_to(o + Vector3(-1.2, 0.1, -0.9))
		await create_timer(0.6).timeout
		check(p.prompt.contains("Sit at the counter"), "%s: stool prompt '%s'" % [id, p.prompt])
		EC.cash = 40
		SM.weight = 0.0
		await _tap("interact")
		check(p.seated and g.shop_menu.visible, "%s: seated and the menu opens" % id)
		var pos: Vector3 = p.global_position
		check(absf(pos.z - (o.z - 1.65)) < 0.2 and absf(p.model.position.y + 0.27) < 0.01, "%s: Aaron sits at the stool facing the counter (z %.2f, model y %.2f)" % [id, pos.z - o.z, p.model.position.y])
		g.shop_menu.close_menu()
		await create_timer(0.3).timeout
		await _shot("seated_" + id)
		g.open_shop(id)
		var item: String = "curds_basket" if id == "curd_shop" else "hotdish"
		g.shop_menu._buttons[item].pressed.emit()
		await _until(func(): return SM.weight > 0.0, 8.0)
		check(SM.weight > 0.0 and p.seated and not p.input_enabled, "%s: ate while seated, still seated and held" % id)
		g.shop_menu.close_menu()
		check(not p.input_enabled, "%s: closing the menu does not free a seated Aaron" % id)
		await _key(KEY_E)   # a real key event: the stand-up is handled in _unhandled_input
		await create_timer(0.2).timeout
		check(not p.seated and p.input_enabled and absf(p.model.position.y) < 0.01, "%s: E stands him up (seated=%s input=%s y=%.2f)" % [id, p.seated, p.input_enabled, p.model.position.y])
		# sit again and let the cops throw him out
		p.teleport_to(o + Vector3(0, 0.1, -0.9))
		await create_timer(0.5).timeout
		await _tap("interact")
		check(p.seated, "%s: sat down again" % id)
		WT.commit_crime("robbery", p.global_position, true, "test")
		await _until(func(): return g.interior_id == "", 6.0)
		check(g.interior_id == "" and not p.seated and p.input_enabled and absf(p.model.position.y) < 0.01, "%s: cops outside: thrown out, seat cleared" % id)
		WT.reset()
		await create_timer(0.5).timeout
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await create_timer(0.1).timeout
