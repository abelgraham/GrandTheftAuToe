extends SceneTree
## HUD screenshots of the real game: calm, objective update, shop prompt, driving, wanted 3, gun + ammo, long subtitle.
##   GTA_MONITOR_MODE=3440x1440 ~/.local/bin/gta-virtual-test -s tests/hud_shots_test.gd -- OUTDIR
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


var _hold := false


func _hold_wanted(w: Node, heat: int, state: int, hidden: float) -> void:
	_hold = true
	var tick := func() -> void:
		if _hold:
			w._set_heat(heat)
			w._set_state(state)
			w.hidden_timer = hidden
	process_frame.connect(tick)


func _shot(out: String, tag: String, name: String, wait := 0.7) -> void:
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, name, tag])


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(out)
	var win := DisplayServer.window_get_size()
	var tag := "%dx%d" % [win.x, win.y]
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	var t0 := Time.get_ticks_msec()
	while (g.get("hud") == null or g.get("player") == null) and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	await create_timer(1.5).timeout
	var missions: Node = root.get_node("Missions")
	var Economy_: Node = root.get_node("Economy")
	var Wanted_: Node = root.get_node("Wanted")
	missions.abort()
	var hud = g.hud
	var p = g.player
	hud._on_objective("")
	await _shot(out, tag, "1_calm", 1.0)
	# objective update + money ticks
	Economy_.add_cash(40)
	Economy_.spend(12)
	hud._on_objective("Take the hotdish to Johnny at the Clearing, and keep it hot")
	hud.show_hint("Cold front moving in. Roads are slick.")
	await _shot(out, tag, "2_objective", 0.35)
	# shop prompt next to the gun store
	var door: Vector3 = GameConfig.BUILDINGS["gun_store"]["door"]
	var outv: Vector3 = GameConfig.BUILDINGS["gun_store"].get("out", Vector3(0, 0, -1))
	p.teleport_to(door + outv * 1.2)
	g.cam_rig.yaw = atan2(outv.x, outv.z)
	for i in 10:
		await process_frame
	print("prompt text: '", hud._prompt.text, "'")
	if hud._prompt.text == "":
		hud._prompt.text = "[E] Browse Prairie Arms"
	await _shot(out, tag, "3_shop_prompt", 0.5)
	# gamepad glyph variant of the same prompt
	var jb := InputEventJoypadButton.new()   # the game ships no gamepad bindings yet; add one just for this shot
	jb.button_index = JOY_BUTTON_A
	InputMap.action_add_event("interact", jb)
	InputGlyphs.pad_active = true
	await _shot(out, tag, "3b_prompt_pad", 0.4)
	InputGlyphs.pad_active = false
	InputMap.action_erase_event("interact", jb)
	# gun equipped
	p.grant_weapon("mitten_popper", 9)
	p.equip("mitten_popper")
	hud._prompt.text = ""
	await _shot(out, tag, "4_gun", 0.6)
	# wanted 3, pursuit then searching
	_hold_wanted(Wanted_, 3, 1, 0.0)
	await _shot(out, tag, "5_wanted3_pursuit", 0.7)
	_hold_wanted(Wanted_, 2, 2, 6.0)
	await _shot(out, tag, "5b_wanted2_evading", 0.5)
	_hold = false
	Wanted_.reset()
	# long subtitle
	hud.show_subtitle("Johnny", "Listen, Aaron. I need that hotdish at the Clearing before it goes cold, and I mean before the second snowplow comes through, because Doris will not eat it lukewarm and I am not explaining that to her again.", 8.0)
	await _shot(out, tag, "6_subtitle", 0.5)
	hud._sub_t = 0.0
	# driving
	var car = g.mission_car
	p.teleport_to(car.global_position + Vector3(0, 0, 3))
	await process_frame
	p.enter_vehicle(car)
	car.speed = 13.0
	await _shot(out, tag, "7_driving", 0.8)
	car.speed = 13.0
	hud.show_subtitle("Aaron", "Short line while driving.", 4.0)
	await _shot(out, tag, "7b_driving_subtitle", 0.5)
	print("RESULT: done ", tag)
	quit(0)
