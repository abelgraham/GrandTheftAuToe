extends SceneTree
## Exercise the actual story callbacks, UI and proximity audio with a fresh save.
var failures := 0


func check(value: bool, title: String) -> void:
	print(("PASS " if value else "FAIL ") + title)
	if not value:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GameConfig.start_mode = "new"
	var game: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await create_timer(0.8).timeout
	var m := root.get_node("Missions")
	m.abort()
	m.clear_subtitles()
	for category in ["johnny.job", "johnny.react", "cheeto.greet", "cheeto.serve", "cop.chase",
			"cop.warning", "cop.arrest", "vendor.thanks", "doris.thanks", "ped_m.greet",
			"ped_f.greet", "ped_m.weather", "ped_f.weather"]:
		for i in NpcLines.BANK[category].size():
			var msg: String = NpcLines.BANK[category][i]
			var clip := MissionData.voice_for(category.get_slice(".", 0).capitalize(), msg)
			if not clip or clip.get_meta("dialogue_id", "") != NpcLines.id_for(category, i):
				check(false, "unrouted " + category + str(i))
	for event in ["job_test", "cold_arrival"]:
		m.clear_subtitles()
		game._on_mission_completed(event)
		m._update_subtitles(0)
		var stream: AudioStream = game.hud._voice.stream
		var prefix := "johnny.react" if event == "job_test" else "vendor.thanks"
		check(stream != null and str(stream.get_meta("dialogue_id", "")).begins_with(prefix)
			and is_equal_approx(m._say_timer, stream.get_length() + 0.15), event + " callback")
	m.clear_subtitles()
	game.player.input_enabled = true
	game._police_warning(root.get_node("Wanted").State.PURSUIT)
	m._update_subtitles(0)
	check(game.hud._voice.playing and game.hud._voice.stream.resource_path.contains("/cop/"), "pursuit")
	game._cheeto_says("cheeto.greet", "")
	check(game.hud._voice.playing and game.hud._voice.stream.resource_path.contains("/cheeto/"), "Cheeto")
	game.favors._root()
	check(game.favors.menu._speech.playing, "Doris greeting")
	game.favors.menu.close_menu()
	check(not game.favors.menu._speech.playing, "closing conversation stops voice")
	if get_first_node_in_group("ambient_peds") == null:
		game.crowd.spawn_one()  # the crowd fills over time; this test needs one now
		await process_frame
	var ped: Node = get_first_node_in_group("ambient_peds")
	check(ped != null, "local pedestrian")
	if ped:
		var group := "ped_m" if int(ped.look_seed) % 2 == 0 else "ped_f"
		ped.say_line(NpcLines.pick(group + ".greet")["text"])
		var source := ped.get_node_or_null("Speech") as AudioStreamPlayer3D
		check(source != null and source.playing and is_equal_approx(ped._bark_t, source.stream.get_length() + 0.15), "3D voice and label")
	quit(1 if failures else 0)
