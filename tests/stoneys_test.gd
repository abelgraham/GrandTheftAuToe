extends SceneTree
## Stoney's Bar and Grill (seamless building in Rockville, door facing Cross Street): walk straight in from the parking lot, order, drink, sit, recover, leave.
##   headless:  "$G" --headless --path . -s tests/stoneys_test.gd      (virtual monitor shots: -- OUT_DIR)
var fails := 0
func ok(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  ") + m)
	if not c: fails += 1
func _initialize() -> void:
	_run.call_deferred()
func _until(cond: Callable, secs := 20.0) -> bool:
	var t := 0.0
	while not cond.call() and t < secs:
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()
func _walk(p: Node, g: Node, yaw: float, secs: float) -> void:
	g.cam_rig.yaw = yaw
	Input.action_press("move_forward")
	await create_timer(secs).timeout
	Input.action_release("move_forward")
	await create_timer(0.3).timeout
func _shot(out: String, name: String) -> void:
	if out == "":
		return
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.8).timeout
	var BS = load("res://scripts/core/bar_shop.gd")   # loaded after the autoloads exist (it uses SaveManager/Economy)
	var M: Node = root.get_node("Missions")
	var E: Node = root.get_node("Economy")
	var W: Node = root.get_node("Wanted")
	M.abort()
	var p: Node = g.player
	var b = g.bar
	ok(b != null, "Stoney's exists as a walk-in building")
	ok(g.world.find_children("Building_stoneys", "", true, false).size() == 1, "exactly one Building_stoneys in the world")
	ok(b.global_position.distance_to(TownLayout.STONEYS_BUILDING) < 0.01 and b.global_position.x < -400.0, "Stoney's stands in Rockville, not Sauk Rapids")
	E.cash = 100
	# 1. the walls are solid: walking east into the front wall beside the doorway stays outside
	var door_world: Vector3 = b.local_to_world(b.anchors["door"])
	p.teleport_to(Vector3(door_world.x - 1.0, 0.1, door_world.z - 3.5))
	await create_timer(0.3).timeout
	await _walk(p, g, -PI / 2.0, 1.5)   # east, into the front wall left of the door
	ok(not g._in_bar, "side wall keeps you out")
	# 2. walk in through the doorway with real movement, no fade/teleport
	p.teleport_to(Vector3(door_world.x - 3.0, 0.1, door_world.z))
	await create_timer(0.3).timeout
	var start_x: float = p.global_position.x
	await _shot(out, "1_street")
	await _walk(p, g, -PI / 2.0, 2.2)
	ok(g._in_bar, "walked in through the door (x %.1f -> %.1f)" % [start_x, p.global_position.x])
	ok(not b.roof.visible, "roof lifts while inside")
	ok(p.combat_locked, "no fighting inside")
	await _shot(out, "2_inside")
	# 3. drinks
	var order = g.actors.get_node("stoneys_counter")
	ok(order != null, "bar counter interactable")
	p.teleport_to(order.global_position + Vector3(0, 0.1, 0))
	g.open_bar()
	ok(g.shop_menu.visible, "bar menu opens")
	await _shot(out, "3_menu")
	var cash0: int = E.cash
	var r: Dictionary = BS.buy("light_lager", "stoneys")
	ok(r["ok"] and E.cash == cash0 - 4, "lager costs $4")
	g._on_purchased(r)
	ok(p.drunk > 0.17 and p.drunk < 0.19, "lager adds intoxication (%.2f)" % p.drunk)
	await _until(func(): return p.input_enabled)
	for i in 3:
		g._on_purchased(BS.buy("hotdish_shot", "stoneys"))
		await _until(func(): return p.input_enabled)
	ok(p.drunk >= BS.CUT_OFF, "three shots: drunk %.2f" % p.drunk)
	var cut: Dictionary = BS.buy("light_lager", "stoneys")
	ok(not cut["ok"], "cut off: " + str(cut["message"]))
	var c0: int = E.cash
	ok(BS.buy("coffee", "stoneys")["ok"] and E.cash == c0 - 2, "coffee still served")
	var d0: float = p.drunk
	p.sober_up(0.25)
	ok(p.drunk < d0, "coffee sobers up")
	await _shot(out, "4_drunk")
	# 4. natural recovery
	var before: float = p.drunk
	for i in 30:
		p._tick_drunk(1.0)
	ok(p.drunk < before - 0.2, "time sobers you (%.2f -> %.2f)" % [before, p.drunk])
	p.sober_up(1.0)
	ok(p.drunk == 0.0 and not g.drunk_fx.visible, "fully sober, screen effect off")
	# 5. sit and stand
	var st = g.actors.get_node("stoneys_stool_1")
	p.teleport_to(st.global_position + Vector3(0, 0.1, 0))
	g._sit_bar(1)
	ok(p.seated and g.shop_menu.visible, "sat on a stool, menu open")
	await _shot(out, "5_seated")
	g.shop_menu.close_menu()
	g._stand_up()
	ok(not p.seated and g._bar_seat == -1, "stood up")
	# 6. heat: Cheeto won't serve
	W.add_heat(100) if W.has_method("add_heat") else null
	if W.heat > 0:
		g.open_bar()
		ok(not g.shop_menu.visible, "no service with cops circling")
		W.reset()
	# 7. walk out
	await _walk(p, g, PI / 2.0, 4.0)
	ok(not g._in_bar and b.roof.visible and not p.combat_locked, "walked out: roof back, combat unlocked")
	await _shot(out, "6_outside")
	# 8. respawn while drunk and seated clears everything
	p.teleport_to(b.local_to_world(Vector3(0, 0.1, 1)))
	await create_timer(0.3).timeout
	p.add_drunk(0.6)
	g._sit_bar(2)
	g._respawn(Vector3(0, 0.1, 0))
	await create_timer(0.3).timeout
	ok(p.drunk == 0.0 and not p.seated and not g._in_bar and b.roof.visible, "respawn clears drunk, seat and bar state")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails else 0)
