extends SceneTree
## Walleye Arms end to end with real input: door, wanted lock, walking in, counter, prices,
## insufficient funds, ownership and ammo caps, saves, leaving, forced exits and Continue.
##   ~/.local/bin/gta-virtual-test -s tests/shop_test.gd -- OUT_DIR     (screenshots; OUT_DIR optional)
var fails := 0
var out := ""
var EC: Node
var WT: Node
var MS: Node
var SM: Node
var g: Node


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	if out.is_empty():
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _tap(action: String, secs := 0.15) -> void:
	Input.action_press(action)
	await create_timer(secs).timeout
	Input.action_release(action)
	await create_timer(0.1).timeout


func _hold(action: String, secs: float) -> void:
	Input.action_press(action)
	await create_timer(secs).timeout
	Input.action_release(action)
	await create_timer(0.25).timeout


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await create_timer(0.2).timeout


func _press(id: String) -> void:
	(g.shop_menu._buttons[id] as Button).pressed.emit()


func _save() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))


func _new_game(mode: String) -> void:
	GameConfig.start_mode = mode
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	MS.abort()
	MS.completed["past_due"] = true


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	EC = root.get_node("Economy")
	WT = root.get_node("Wanted")
	MS = root.get_node("Missions")
	SM = root.get_node("SaveManager")
	var shop: Script = load("res://scripts/core/gun_shop.gd")
	await _new_game("new")
	var b: Dictionary = GameConfig.BUILDINGS["gun_store"]
	var origin: Vector3 = b["origin"]
	check(EC.cash == GameConfig.START_CASH and SM.arsenal.is_empty(), "new game: starting cash %d, no guns" % EC.cash)

	# --- outside: the door spot is standable and shows the prompt
	g.player.teleport_to((b["door"] as Vector3) + Vector3(0, 0.1, 0))
	g.cam_rig.yaw = PI   # look at the storefront
	await create_timer(1.2).timeout
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, (b["door"] as Vector3) + Vector3(0, 1.0, 0))
	q.collision_mask = 1
	check(g.get_world_3d().direct_space_state.intersect_shape(q, 8).is_empty(), "door spot is not inside geometry")
	check(g.player.prompt.contains("Enter Walleye Arms"), "door prompt: '%s'" % g.player.prompt)
	await _shot("1_outside_door")

	# --- wanted lock
	WT._set_heat(1)
	await create_timer(0.3).timeout
	await _tap("interact")
	await create_timer(0.5).timeout
	check(g.interior_id == "" and g.player.global_position.distance_to(origin) > 100.0, "with heat the clerk keeps the door locked ('%s')" % g.player.prompt)
	WT.reset()
	await create_timer(0.3).timeout

	# --- enter
	await _tap("interact")
	await create_timer(1.0).timeout
	check(g.interior_id == "gun_store", "interact at the door enters the shop")
	var inside: Vector3 = g.player.global_position
	check(inside.distance_to(origin + (b["inside"] as Vector3)) < 1.0, "player stands inside the shop room %s" % str(inside))
	check(g.player.combat_locked and g.player.is_on_floor(), "combat locked and standing on the shop floor")
	check(g.dog.global_position.distance_to(b["door"]) < 8.0, "Oz waits outside the door")
	check(g.player.prompt.contains("Leave Walleye Arms"), "exit prompt inside: '%s'" % g.player.prompt)
	await _shot("2_inside_entry")
	await _tap("attack")
	check(g.player.get_node_or_null("x") == null and not g.hud._hint.text.is_empty() and "No fighting" in g.hud._hint.text, "punching is refused inside ('%s')" % g.hud._hint.text)

	# --- walk to the counter with real movement
	await _hold("move_forward", 1.2)
	check(g.player.global_position.z < origin.z + 0.5 and g.player.global_position.z > origin.z - 3.0, "walked up to the counter z=%.2f" % (g.player.global_position.z - origin.z))
	check(g.player.prompt.contains("Browse the guns"), "counter prompt: '%s'" % g.player.prompt)
	await _tap("interact")
	check(g.shop_menu.visible and not g.player.input_enabled, "interact opens the menu and freezes Aaron")
	await _shot("3_menu_broke")
	# a browser drops pointer lock when the menu shows the cursor: that must not pause the game or freeze the shop
	g._on_browser_release()
	check(not g.get_tree().paused and g.shop_menu.visible, "browser pointer-lock release while shopping does not pause (menu stays usable)")
	g._toggle_pause()   # any other pause attempt behind the counter just leaves the menu
	check(not g.get_tree().paused and not g.shop_menu.visible, "pausing behind the counter leaves the menu instead of freezing it")
	g.shop_menu.open_menu()
	g.player.input_enabled = false
	check(g.shop_menu.process_mode == Node.PROCESS_MODE_ALWAYS, "shop menu keeps processing input even if the tree is paused")

	# --- insufficient funds: $40 cannot buy a $60 gun
	var cash0: int = EC.cash
	_press("gun:mitten_popper")
	check(EC.cash == cash0 and SM.arsenal.is_empty(), "too poor: cash and guns unchanged")
	check("Not enough cash" in g.shop_menu._msg.text, "too poor message: '%s'" % g.shop_menu._msg.text)
	check(shop.status("gun:mitten_popper")["text"] == "Need $20 more", "button says what is missing")
	await _shot("4_insufficient_funds")

	# --- buy
	EC.add_cash(300)
	_press("gun:mitten_popper")
	check(EC.cash == 340 - 60 and SM.arsenal.get("mitten_popper", 0) == 12, "bought the Mitten Popper: cash %d, rounds %s" % [EC.cash, str(SM.arsenal.get("mitten_popper"))])
	check(g.player.weapon_id == "mitten_popper", "new gun is equipped")
	var saved := _save()
	check(int(saved["cash"]) == 280 and int(saved["arsenal"].get("mitten_popper", 0)) == 12, "purchase written to the save immediately")
	check(not (saved["spawn"] as Array).is_empty() and float(saved["spawn"][0]) < 100.0, "saved spawn is not inside the shop room %s" % str(saved["spawn"]))
	await _shot("5_bought")
	_press("gun:mitten_popper")
	check(EC.cash == 280 and SM.arsenal["mitten_popper"] == 12, "cannot buy a gun twice")
	_press("ammo:mitten_popper")
	check(EC.cash == 265 and SM.arsenal["mitten_popper"] == 24, "ammo pack: cash %d rounds %d" % [EC.cash, SM.arsenal["mitten_popper"]])
	for i in 3:
		_press("ammo:mitten_popper")
	check(SM.arsenal["mitten_popper"] == 60 and EC.cash == 220, "ammo stops at the cap 60 (cash %d)" % EC.cash)
	var before: int = EC.cash
	_press("ammo:mitten_popper")
	check(EC.cash == before and shop.status("ammo:mitten_popper")["state"] == "full", "full ammo costs nothing")
	_press("ammo:hotdish_hose")
	check(EC.cash == before and not SM.arsenal.has("hotdish_hose"), "ammo for a gun you don't own is refused")
	_press("gun:walleye_scattergun")
	check(EC.cash == 70 and SM.arsenal["walleye_scattergun"] == 8, "bought the Scattergun for $150")
	check(shop.status("gun:hotdish_hose")["text"] == "Need $170 more", "hose is $170 out of reach")
	check(not bool(shop.buy("gun:rocket_launcher")["ok"]) and EC.cash == 70, "unknown item refused")
	check(not bool(shop.buy("")["ok"]) and not bool(shop.buy("gun:../../etc")["ok"]), "malformed ids refused")
	await _shot("6_menu_after")

	# --- Esc leaves the counter, not the game
	await _key(KEY_ESCAPE)
	check(not g.shop_menu.visible and not paused and g.player.input_enabled, "Esc closes the menu without pausing")

	# --- leave through the door
	await _hold("move_back", 1.6)
	check(g.player.prompt.contains("Leave Walleye Arms"), "back at the door: '%s'" % g.player.prompt)
	await _tap("interact")
	await create_timer(1.0).timeout
	check(g.interior_id == "" and g.player.global_position.distance_to(b["door"]) < 2.0, "exit returns to the street %s" % str(g.player.global_position))
	check(not g.player.combat_locked and g.player.input_enabled, "controls and combat restored outside")
	check(g.dog.global_position.distance_to(g.player.global_position) < 6.0, "Oz is back beside Aaron")
	check(g.player.facing_forward().z < -0.9, "Aaron faces away from the shop after leaving")
	await _shot("7_outside_after")

	# --- cops or arrest while inside never strand the player
	await _tap("interact")
	await create_timer(1.0).timeout
	check(g.interior_id == "gun_store", "re-entered")
	WT._set_heat(1)
	await create_timer(0.3).timeout
	check(g.interior_id == "" and g.player.global_position.distance_to(origin) > 100.0, "police heat shoves the player out of the shop")
	WT.reset()
	await create_timer(0.3).timeout
	await _tap("interact")
	await create_timer(1.0).timeout
	check(g.interior_id == "gun_store", "entered a third time")
	g._respawn(GameConfig.loc("safehouse"))
	await create_timer(0.3).timeout
	check(g.interior_id == "" and not g.player.combat_locked and g.player.global_position.distance_to(origin) > 100.0, "respawn from inside clears the shop state")

	# --- persistence: a fresh game with Continue has the cash, guns and ammo
	var spawn_ok := float(_save()["spawn"][0]) < 100.0
	g.queue_free()
	await create_timer(0.3).timeout
	EC.reset()
	SM.arsenal.clear()
	await _new_game("continue")
	check(EC.cash == 70 and SM.arsenal.get("mitten_popper") == 60 and SM.arsenal.get("walleye_scattergun") == 8, "Continue restores cash %d and guns %s" % [EC.cash, str(SM.arsenal)])
	check(g.player.owns("mitten_popper") and g.player.owns("walleye_scattergun") and not g.player.owns("hotdish_hose"), "wheel ownership matches the save")
	check(spawn_ok and g.player.global_position.distance_to(origin) > 100.0, "Continue spawns outdoors")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
