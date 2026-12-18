extends SceneTree
## Aspect ratio check (virtual monitor): no letterboxing (project stretch aspect = expand), menus and HUD adapt.
##   ~/.local/bin/gta-virtual-test -s tests/aspect_ratio_test.gd -- OUT_DIR
var fails := 0
func ok(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  ") + m)
	if not c: fails += 1
func _initialize() -> void:
	_run.call_deferred()
func _shot(out: String, name: String) -> void:
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(out)
	ok(ProjectSettings.get_setting("display/window/stretch/aspect") == "expand", "project stretch aspect is expand (no black bars)")
	# The window size comes from the virtual monitor: GTA_MONITOR_MODE=2560x1080 gta-virtual-test ... (default 1920x1080)
	var win := DisplayServer.window_get_size()
	var tag := "%dx%d" % [win.x, win.y]
	var sizes := {tag: win}
	for scene_name in ["main_menu", "lobby"]:
		var scene: Node = load("res://scenes/%s.tscn" % scene_name).instantiate()
		root.add_child(scene)
		for key in sizes:
			await create_timer(0.4).timeout
			var vis := root.get_visible_rect()
			ok(vis.size.x >= 1280.0 and vis.size.y >= 720.0, "%s %s: logical viewport %s is never smaller than the 1280x720 design" % [scene_name, key, vis.size])
			ok(absf(vis.size.x / vis.size.y - float(sizes[key].x) / float(sizes[key].y)) < 0.01, "%s %s: logical viewport follows the window aspect (%s)" % [scene_name, key, vis.size])
			await _shot(out, "%s_%s" % [scene_name, key])
		scene.queue_free()
		await process_frame
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.8).timeout
	root.get_node("Missions").abort()
	for key in sizes:
		await create_timer(0.4).timeout
		await _shot(out, "game_%s" % key)
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
