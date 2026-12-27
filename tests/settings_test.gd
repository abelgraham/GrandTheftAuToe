extends SceneTree
## Settings: defaults, clamping, config round trip (incl. [ui] ui_scale read by UiKit), audio buses, screen wiring,
## display keep/revert confirmation.   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s tests/settings_test.gd
## With a display and OUT_DIR:  ~/.local/bin/gta-virtual-test -s tests/settings_test.gd -- OUT_DIR   (screenshots)
var fails := 0


func ok(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  ") + m)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var backup := FileAccess.get_file_as_bytes(GameSettings.DEFAULT_CFG)   # never clobber a real settings.cfg
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.DEFAULT_CFG))
	# defaults with no file
	GameSettings.load_all()
	for k: String in GameSettings.DEFAULTS:
		ok(GameSettings.get_value(k) == GameSettings.default_of(k), "default %s = %s" % [k, GameSettings.default_of(k)])
	# clamps
	GameSettings.set_value("ui_scale", 5.0)
	ok(is_equal_approx(float(GameSettings.get_value("ui_scale")), 1.5), "ui_scale clamps high to 1.5")
	GameSettings.set_value("ui_scale", 0.2)
	ok(is_equal_approx(float(GameSettings.get_value("ui_scale")), 1.0), "ui_scale clamps low to 1.0")
	GameSettings.set_value("render_scale", 0.01)
	ok(is_equal_approx(float(GameSettings.get_value("render_scale")), 0.5), "render_scale clamps low to 0.5")
	GameSettings.set_value("render_scale", NAN)
	ok(is_equal_approx(float(GameSettings.get_value("render_scale")), 1.0), "NaN falls back to default")
	GameSettings.set_value("master", 9.0)
	ok(is_equal_approx(float(GameSettings.get_value("master")), 1.0), "volume clamps to 1")
	GameSettings.set_value("msaa", 99)
	ok(int(GameSettings.get_value("msaa")) == 3, "msaa index clamps")
	GameSettings.set_value("resolution", -4)
	ok(int(GameSettings.get_value("resolution")) == 0, "resolution index clamps")
	GameSettings.set_value("shadows", 99)
	ok(int(GameSettings.get_value("shadows")) == 3, "shadows index clamps")
	GameSettings.set_value("fps_cap", -1)
	ok(int(GameSettings.get_value("fps_cap")) == 0, "fps_cap index clamps")
	# presets
	GameSettings.reset_defaults()
	ok(GameSettings.preset() == 1, "defaults are the Medium preset")
	for i in GameSettings.PRESETS.size():
		GameSettings.set_preset(i)
		ok(GameSettings.preset() == i, "preset %s round-trips" % GameSettings.PRESET_NAMES[i])
	GameSettings.set_value("shadows", 0)
	ok(GameSettings.preset() == 3, "a single change reads as Custom")
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	var far_mesh := MeshInstance3D.new()
	far_mesh.visibility_range_end = 100.0
	root.add_child(far_mesh)
	GameSettings.set_preset(0)
	GameSettings.set_value("fps_cap", 2)
	GameSettings.apply_graphics(self)
	ok(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance, 35.0), "Low shortens sun shadows")
	ok(is_equal_approx(far_mesh.visibility_range_end, 65.0), "Low shortens detail ranges")
	ok(Engine.max_fps == 60, "fps cap applied")
	await process_frame
	var cam := Camera3D.new()
	cam.far = 400.0
	root.add_child(cam)
	cam.current = true
	await process_frame
	await process_frame
	ok(is_equal_approx(cam.far, 300.0), "Low clamps the camera far plane")
	GameSettings.set_value("shadows", 0)
	GameSettings.apply_graphics(self)
	ok(not sun.shadow_enabled, "shadows off")
	GameSettings.reset_defaults()
	GameSettings.apply_graphics(self)
	ok(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance, 55.0), "Medium restores shadows")
	ok(is_equal_approx(far_mesh.visibility_range_end, 100.0) and Engine.max_fps == 0, "Medium restores ranges and uncaps")
	for n: Node in [sun, far_mesh, cam]:
		n.queue_free()
	# round trip
	GameSettings.reset_defaults()
	var want := {"master": 0.4, "music": 0.25, "sfx": 0.6, "voice": 0.9, "msaa": 1, "render_scale": 0.75, "vsync": false,
		"fullscreen": true, "resolution": 3, "mouse_sens": 1.6, "pad_sens": 0.5, "pad_invert_y": true,
		"subtitles": false, "subtitle_size": 2, "subtitle_speakers": false, "ui_scale": 1.25,
		"shadows": 1, "draw_distance": 2, "texture_quality": 0, "fps_cap": 3}
	for k: String in want:
		GameSettings.set_value(k, want[k])
	RetroLook.enabled = false
	GameSettings.save_all()
	GameSettings.reset_defaults()
	ok(GameSettings.get_value("master") == 1.0, "memory reset before reload")
	GameSettings.load_all()
	for k: String in want:
		ok(is_equal_approx(float(GameSettings.get_value(k)), float(want[k])) if want[k] is float else GameSettings.get_value(k) == want[k], "round-trip %s" % k)
	var cf := ConfigFile.new()
	ok(cf.load(GameSettings.DEFAULT_CFG) == OK, "settings.cfg written")
	ok(cf.get_value("graphics", "retro_look", true) == false, "[graphics] retro_look persisted")
	ok(is_equal_approx(float(cf.get_value("ui", "ui_scale", 0.0)), 1.25), "[ui] ui_scale written")
	ok(is_equal_approx(UiKit.load_scale(), 1.25), "UiKit.load_scale reads what the settings screen wrote")
	# a bad file value is sanitised, unknown keys survive a save
	cf.set_value("audio", "master", 7.0)
	cf.set_value("custom", "keep_me", 42)
	cf.save(GameSettings.DEFAULT_CFG)
	GameSettings.load_all()
	ok(is_equal_approx(float(GameSettings.get_value("master")), 1.0), "out-of-range file value clamps on load")
	GameSettings.save_all()
	cf = ConfigFile.new()
	cf.load(GameSettings.DEFAULT_CFG)
	ok(int(cf.get_value("custom", "keep_me", 0)) == 42, "unrelated config keys preserved")
	# audio buses + apply at startup
	GameSettings.reset_defaults()
	GameSettings.set_value("music", 0.5)
	GameSettings.apply_all(self, false)
	for b: String in GameSettings.BUSES:
		ok(AudioServer.get_bus_index(b) >= 0, "bus %s exists" % b)
	ok(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) - linear_to_db(0.5)) < 0.01, "music bus volume applied")
	ok(is_equal_approx(root.content_scale_factor, 1.0), "ui scale applied to window")
	var p := AudioStreamPlayer.new()
	root.add_child(p)
	ok(p.bus == &"SFX", "unrouted players land on SFX bus")
	p.queue_free()
	ok(GameSettings.subtitle_font(20) == 20, "subtitle font medium = base")
	# screen
	GameSettings.reset_defaults()
	var s := SettingsScreen.new()
	root.add_child(s)
	s.open(0)
	await process_frame
	var sliders := s.find_children("*", "HSlider", true, false)
	ok(sliders.size() >= 7, "screen has sliders (%d)" % sliders.size())
	(sliders[0] as HSlider).value = 0.3
	ok(is_equal_approx(float(GameSettings.get_value("master")), 0.3), "master slider drives setting")
	ok(AudioServer.get_bus_volume_db(0) < -9.0, "master slider drives the Master bus")
	await create_timer(0.6).timeout
	var cf2 := ConfigFile.new()
	cf2.load(GameSettings.DEFAULT_CFG)
	ok(is_equal_approx(float(cf2.get_value("audio", "master", 1.0)), 0.3), "debounced autosave wrote master=0.3")
	s.open(1)
	s._preset_opt.item_selected.emit(0)
	ok(GameSettings.preset() == 0 and (s._quality["shadows"] as OptionButton).selected == 1 \
		and is_equal_approx((s._quality["render_scale"] as HSlider).value, 0.75), "preset menu updates settings and rows")
	(s._quality["shadows"] as OptionButton).item_selected.emit(3)
	ok(GameSettings.preset() == 3, "changing a row turns the preset to Custom")
	s._preset_opt.item_selected.emit(1)
	# display confirm + revert (headless: window calls are skipped, state machine still runs)
	s.open(2)
	var fs := s._fs_check as CheckButton
	fs.button_pressed = true
	ok(s._confirm.visible, "fullscreen change asks for confirmation")
	s._revert_display()
	ok(not bool(GameSettings.get_value("fullscreen")) and not s._confirm.visible and not fs.button_pressed, "revert restores windowed + checkbox")
	fs.button_pressed = true
	s._confirm_t = 0.05
	await create_timer(0.3).timeout
	ok(not s._confirm.visible and not bool(GameSettings.get_value("fullscreen")), "unconfirmed change auto-reverts after the timeout")
	fs.button_pressed = true
	s._keep_display()
	var cf3 := ConfigFile.new()
	cf3.load(GameSettings.DEFAULT_CFG)
	ok(bool(cf3.get_value("display", "fullscreen", false)), "kept display change is saved")
	ok(GameSettings.action_keys("jump").contains("Space"), "key list reads InputMap")
	# screenshots
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	if out != "" and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(out)
		var tag := "%dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y]
		for i in [0, 1, 2, 3, 4, 5]:
			s.open(i)
			await create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/settings_%d_%s.png" % [out, i, tag])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.DEFAULT_CFG))
	if not backup.is_empty():
		var f := FileAccess.open(GameSettings.DEFAULT_CFG, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
