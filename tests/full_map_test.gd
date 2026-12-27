extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await process_frame
		await process_frame


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var map: Node = root.get_node_or_null("FullMap")
	check(map != null, "the map is added at startup")
	await _key(KEY_M)
	check(map.open and paused, "M opens the map and story mode pauses")
	check(map.markers().any(func(m: Array) -> bool: return m[3] == "YOU"), "you are on it")
	await _key(KEY_M)
	check(not map.open and not paused, "M closes it and play resumes")
	await _key(KEY_M)
	await _key(KEY_ESCAPE)
	check(not map.open and not paused and not g.pause_menu.visible, "Esc closes the map without opening the pause menu")
	await _key(KEY_ESCAPE)
	await _key(KEY_M)
	check(paused and not map.open, "the map does not open over the pause menu")
	paused = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		g.pause_menu.visible = false
		await _key(KEY_M)
		for i in 4:
			await process_frame
		root.get_texture().get_image().save_png(a[0] + "/fullmap.png")
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
