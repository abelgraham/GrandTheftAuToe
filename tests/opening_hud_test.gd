extends SceneTree
## Launch a real new game, without forcing a single step or subtitle.
var lines: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var missions = root.get_node("Missions")
	GameConfig.start_mode = "new"
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1280, 720)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	missions.subtitle.connect(func(who, words, duration):
		var voice = game.hud._voice
		var good: bool = voice.playing and voice.stream != null and game.hud._sub.text.contains(words)
		if good:
			good = voice.stream == MissionData.voice_for(who, words) and absf(duration - voice.stream.get_length() - 0.15) < 0.01
		print(who, " playing and matching subtitle=", good)
		lines.append(good))
	var end := Time.get_ticks_msec() + 150000
	var captured := false
	while missions.current_step_id() == "call" and Time.get_ticks_msec() < end:
		await process_frame
		if not captured and lines.size() >= 1 and OS.get_cmdline_user_args().size() > 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
			captured = true
	var overlay = game.hud.overlay
	var ok: bool = overlay != null and overlay.is_visible_in_tree() and overlay.player == game.player and overlay.cam_rig != null
	ok = ok and lines.size() == 4 and not lines.has(false) and missions.current_step_id() == "move"
	print("Opening HUD ", "PASS" if ok else "FAIL", " lines=", lines.size(), " next=", missions.current_step_id())
	quit(0 if ok else 1)
