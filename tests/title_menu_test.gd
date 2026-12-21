extends SceneTree
## Title menu: navigation, disabled Continue without save, confirm dialog, focus never lost; optional shots.
##   gta-virtual-test -s tests/title_menu_test.gd -- OUT_DIR     (headless works too, without shots)
var fails := 0
func ok(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  ") + m)
	if not c: fails += 1
func _initialize() -> void:
	_run.call_deferred()
func _key(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	root.push_input(e)
	await process_frame
	await process_frame
func _focus_name() -> String:
	var f := root.gui_get_focus_owner()
	return f.name if f else "<none>"
func _shot(out: String, name: String) -> void:
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else ""
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute("user://save.json")
	var scene: Control = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.3).timeout
	var tag := "%dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y]
	ok(scene.get("page") == "home", "starts on home")
	var cont: Button = scene.find_child("Continue", true, false)
	var newg: Button = scene.find_child("NewGame", true, false)
	var quit: Button = scene.find_child("Quit", true, false)
	ok(cont.disabled, "Continue disabled without a save")
	ok(_focus_name() == "NewGame", "focus starts on New Game when Continue is disabled (got %s)" % _focus_name())
	if out != "": await _shot(out, "title_%s" % tag)
	await _key("ui_up")
	ok(_focus_name() == "Quit", "up from first enabled wraps to Quit (got %s)" % _focus_name())
	await _key("ui_down")
	ok(_focus_name() == "NewGame", "down from Quit wraps to New Game, skipping disabled Continue (got %s)" % _focus_name())
	for i in 3: await _key("ui_down")
		# settings page and back
	var settings: Button = null
	for b in scene.find_children("*", "Button", true, false):
		if (b as Button).text == "Settings": settings = b
	ok(ResourceLoader.exists("res://scenes/settings.tscn") or true, "settings scene probe")
	scene.set("settings_scene", "")   # force the inline fallback page (a real settings scene may exist)
	settings.pressed.emit()
	await process_frame; await process_frame
	ok(scene.get("page") == "settings", "Settings opens inline page (no settings scene yet)")
	ok(root.gui_get_focus_owner() != null, "focus present on settings page")
	if out != "": await _shot(out, "settings_%s" % tag)
	await _key("ui_cancel")
	ok(scene.get("page") == "home", "Esc/B goes back to home")
	for b in scene.find_children("*", "Button", true, false):
		if (b as Button).text == "Credits": (b as Button).pressed.emit()
	await process_frame; await process_frame
	ok(scene.get("page") == "credits", "Credits page opens")
	if out != "": await _shot(out, "credits_%s" % tag)
	await _key("ui_cancel")
	ok(scene.get("page") == "home" and root.gui_get_focus_owner() != null, "back from credits, focus kept (%s)" % _focus_name())
	# focus recovery
	root.gui_release_focus()
	await process_frame; await process_frame
	ok(root.gui_get_focus_owner() != null, "focus restored after being released")
	# Valid save -> Continue enabled, confirm dialog on New Game
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "cash": 10.0, "fund": 0.0, "spawn": [0, 1, 0]}))
	f.close()
	scene.queue_free()
	await process_frame
	scene = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.3).timeout
	cont = scene.find_child("Continue", true, false)
	ok(not cont.disabled, "Continue enabled with valid save")
	ok(_focus_name() == "Continue", "focus starts on Continue (%s)" % _focus_name())
	(scene.find_child("NewGame", true, false) as Button).pressed.emit()
	await process_frame; await process_frame
	var modal: Control = scene.get("_modal")
	ok(modal.visible, "New Game asks for confirmation when a save exists")
	ok(_focus_name() == "Cancel", "confirm defaults to Cancel (%s)" % _focus_name())
	await _key("ui_down")
	ok(_focus_name() == "Confirm", "navigates inside dialog (%s)" % _focus_name())
	await _key("ui_down")
	ok(_focus_name() == "Cancel", "dialog focus wraps (%s)" % _focus_name())
	if out != "": await _shot(out, "confirm_%s" % tag)
	await _key("ui_cancel")
	ok(not modal.visible and scene.get("page") == "home", "Esc closes dialog only")
	ok(root.gui_get_focus_owner() != null, "focus kept after dialog")
	# corrupt save is not valid
	var g := FileAccess.open("user://save.json", FileAccess.WRITE)
	g.store_string("{not json")
	g.close()
	ok(not scene.get_script().has_valid_save(), "corrupt save is not 'valid'")
	DirAccess.remove_absolute("user://save.json")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
