extends SceneTree
## Presentation test. Structural checks run headless; screenshots need a real display:
##   gta-virtual-test -s tests/presentation_test.gd -- OUTDIR
var fails := 0
var out_dir := "/home/ag/.local/state/GrandTheftAuToe/presentation-shots"


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	run.call_deferred()


func find_buttons(n: Node, acc: Dictionary) -> void:
	if n is Button and not (n is OptionButton):
		acc[(n as Button).text] = n
	for c in n.get_children():
		find_buttons(c, acc)


func run() -> void:
	await process_frame
	# cover resource: real asset with its true aspect
	var tex: Texture2D = load("res://assets/cover.jpg")
	check(tex != null and absf(tex.get_size().x / tex.get_size().y - 1200.0 / 1097.0) < 0.001, "cover loads with 1200x1097 aspect")
	var sp: Texture2D = load("res://assets/ui/cover_splash_16x9.png")
	check(sp != null and sp.get_size().y == 1097, "splash derivative keeps cover height (no scaling)")
	check(ProjectSettings.get_setting("application/boot_splash/image") == "res://assets/ui/cover_splash_16x9.png", "boot splash set")
	check(str(ProjectSettings.get_setting("application/config/icon")).begins_with("res://assets/ui/cover_icon"), "icon set")
	# menu
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	var b := {}
	find_buttons(menu, b)
	for k in ["Story Mode", "Multiplayer", "Controls", "Quit", "New Game", "Continue", "Back"]:
		check(b.has(k), "menu button: " + k)
	if b.has("Story Mode"):
		var conns: Array = b["Story Mode"].pressed.get_connections()
		check(conns.size() == 1, "Story Mode wired once")
	check(b.has("Continue") and b["Continue"].disabled == not root.get_node("SaveManager").has_save(), "Continue follows save state")
	check(menu.has_method("_multiplayer") and menu.has_method("_new_game") and menu.has_method("_continue_game"), "menu handlers kept")
	# loading screen builds (does not start loading until frames pass; just check structure)
	var load_scene: Control = (load("res://scenes/loading.tscn") as PackedScene).instantiate()
	check(load_scene != null and load_scene.get_script() != null, "loading scene instantiates")
	load_scene.free()
	if DisplayServer.get_name() == "headless":
		menu.queue_free()
		print("shots skipped (headless)")
		quit(1 if fails else 0)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	await shoot(menu, "menu_home", Vector2i(1280, 720))
	b["Story Mode"].pressed.emit()
	await shoot(menu, "menu_story", Vector2i(1280, 720))
	b["Back"].pressed.emit()
	b["Controls"].pressed.emit()
	await shoot(menu, "menu_controls", Vector2i(1280, 720))
	b["Controls"].pressed.emit()
	for sz in [Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(700, 1000)]:
		await shoot(menu, "menu_%dx%d" % [sz.x, sz.y], sz)
	menu.queue_free()
	await process_frame
	var ld: Control = (load("res://scenes/loading.tscn") as PackedScene).instantiate()
	root.add_child(ld)
	ld.set_process(false)
	ld._bar.value = 0.55
	await shoot(ld, "loading", Vector2i(1280, 720))
	await shoot(ld, "loading_1024x768", Vector2i(1024, 768))
	ld.queue_free()
	await process_frame
	var lobby: Control = (load("res://scenes/lobby.tscn") as PackedScene).instantiate()
	root.add_child(lobby)
	await process_frame
	await shoot(lobby, "lobby_guest", Vector2i(1280, 720))
	lobby._mode.select(1)
	lobby._change_mode(1)
	lobby._error.text = "Enter a fresh code from game-login."
	await shoot(lobby, "lobby_account_1920x1080", Vector2i(1920, 1080))
	lobby._fields.hide()
	lobby._pending.show()
	lobby._phase.text = "Connecting..."
	await shoot(lobby, "lobby_pending_1024x768", Vector2i(1024, 768))
	lobby.queue_free()
	print("FAILS: ", fails)
	quit(1 if fails else 0)


func shoot(_n: Node, name: String, sz: Vector2i) -> void:
	get_root().size = sz
	DisplayServer.window_set_size(sz)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name, " window=", DisplayServer.window_get_size(), " img=", img.get_size())
