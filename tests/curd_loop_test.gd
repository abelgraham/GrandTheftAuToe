extends SceneTree
## The overnight "curd loop" with real input: enter the Cheese Curd Emporium, buy and eat (weight
## gag, body change, save), aim with right mouse, rob the register (alarm, heat, thrown out, till
## refill limits), plus the Hotdish Hut door and menu.
##   ~/.local/bin/gta-virtual-test -s tests/curd_loop_test.gd -- OUT_DIR   (OUT_DIR optional)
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


func _until(cond: Callable, timeout: float) -> float:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return t


func _press(id: String) -> void:
	(g.shop_menu._buttons[id] as Button).pressed.emit()


func _enter(id: String) -> void:
	var b: Dictionary = GameConfig.BUILDINGS[id]
	g.player.teleport_to((b["door"] as Vector3) + Vector3(0, 0.1, 0))
	await create_timer(0.5).timeout
	await _tap("interact")
	await _until(func(): return g.interior_id == id, 4.0)
	await create_timer(0.5).timeout


func _leave() -> void:
	if g.shop_menu.visible:
		g.shop_menu.close_menu()
	var id: String = g.interior_id
	var b: Dictionary = GameConfig.BUILDINGS[id]
	g.player.teleport_to((b["origin"] as Vector3) + Vector3(0, 0.1, 3.9))
	await create_timer(0.6).timeout
	await _tap("interact")
	await _until(func(): return g.interior_id == "", 4.0)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0] if args[0] != "fast" else ""
		if out == "":
			pass
		else:
			pass
		if out != "":
			DirAccess.make_dir_recursive_absolute(out)
	EC = root.get_node("Economy")
	WT = root.get_node("Wanted")
	MS = root.get_node("Missions")
	SM = root.get_node("SaveManager")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	MS.abort()
	MS.completed["past_due"] = true
	var p: Node = g.player
	if not args_has("fast"):
		await _doors(p)
	await _food(p)
	print("DBG after food input=%s" % p.input_enabled)
	await _weight_body(p)
	print("DBG after weight input=%s" % p.input_enabled)
	await _aim(p)
	await _rob(p)
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


func args_has(a: String) -> bool:
	return OS.get_cmdline_user_args().has(a)


func _doors(p: Node) -> void:
	print("--- A: doors and interiors")
	for id in ["curd_shop", "diner"]:
		var b: Dictionary = GameConfig.BUILDINGS[id]
		var shape := CapsuleShape3D.new()
		shape.radius = 0.4
		shape.height = 1.7
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis.IDENTITY, (b["door"] as Vector3) + Vector3(0, 1.0, 0))
		q.collision_mask = 1
		p.teleport_to((b["door"] as Vector3) + Vector3(0, 0.1, 0))
		await create_timer(0.4).timeout
		check(g.get_world_3d().direct_space_state.intersect_shape(q, 8).is_empty(), "%s: door spot is not inside geometry" % id)
		g.cam_rig.yaw = PI if id == "curd_shop" else 0.0
		await create_timer(1.0).timeout
		check(p.prompt.contains("Enter " + str(b["name"])), "%s: prompt '%s'" % [id, p.prompt])
		if id == "curd_shop":
			await _shot("1_curd_door")
		await _tap("interact")
		await _until(func(): return g.interior_id == id, 4.0)
		check(g.interior_id == id and p.global_position.distance_to((b["origin"] as Vector3) + (b["inside"] as Vector3)) < 1.0, "%s: entered the interior" % id)
		await create_timer(0.6).timeout
		check(p.prompt.contains("Leave"), "%s: exit prompt '%s'" % [id, p.prompt])
		if id == "curd_shop":
			await _shot("2_curd_inside")
		await _tap("interact")
		await _until(func(): return g.interior_id == "", 4.0)
		check(g.interior_id == "" and p.global_position.distance_to(b["door"]) < 2.0, "%s: left to the street" % id)
		var yaw_ok: bool = absf(angle_difference(p.model.rotation.y, g._out_yaw(id))) < 0.1
		check(yaw_ok, "%s: Aaron faces away from the door" % id)


func _food(p: Node) -> void:
	print("--- B: buy and eat")
	EC.cash = 40
	SM.weight = 0.0
	p.refresh_weight()
	await _enter("curd_shop")
	await _hold_to_counter(p)
	check(p.prompt.contains("Order at the counter"), "counter prompt '%s'" % p.prompt)
	await _tap("interact")
	check(g.shop_menu.visible and g.shop_menu._title == "CHEESE CURD EMPORIUM", "menu open for the curd shop")
	await _shot("3_curd_menu")
	var before: int = EC.cash
	_press("curds_basket")
	check(EC.cash == before - 6, "basket of curds cost $6 (cash %d)" % EC.cash)
	check(not g.shop_menu.visible and not p.input_enabled, "menu closes and Aaron starts eating")
	await create_timer(0.6).timeout
	await _shot("4_eating")
	await _until(func(): return p.input_enabled, 8.0)
	check(p.input_enabled and absf(SM.weight - 0.06) < 0.001, "after eating weight is +0.06 (%.3f)" % SM.weight)
	check(absf(float(JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))["weight"]) - 0.06) < 0.001, "weight is saved")
	# too poor
	EC.cash = 2
	await _tap("interact")
	check(g.shop_menu.visible, "menu reopened")
	var w0: float = SM.weight
	_press("curds_family")
	check(EC.cash == 2 and SM.weight == w0 and "Not enough cash" in g.shop_menu._msg.text, "too poor: nothing eaten, nothing charged")
	# stuffed: weight clamps and refuses further food
	EC.cash = 500
	SM.weight = 0.95
	g.shop_menu.refresh()
	_press("curds_family")
	await _until(func(): return p.input_enabled, 8.0)
	check(is_equal_approx(SM.weight, 1.0), "weight clamps at the maximum (%.3f)" % SM.weight)
	await _tap("interact")
	var cash_full: int = EC.cash
	_press("curds_basket")
	check(EC.cash == cash_full and SM.weight == 1.0, "too stuffed to buy more food")
	check(g.shop_menu._buttons["curds_basket"].disabled, "button is disabled when stuffed")
	_press("choc_milk")
	check(EC.cash == cash_full, "even chocolate milk is refused at the maximum")
	g.shop_menu.close_menu()
	await _leave()


func _hold_to_counter(p: Node) -> void:
	Input.action_press("move_forward")
	await create_timer(1.2).timeout
	Input.action_release("move_forward")
	await create_timer(0.3).timeout


func _weight_body(p: Node) -> void:
	print("--- C: weight changes the body")
	var parts: Dictionary = p.model.get_meta("parts")
	SM.weight = 0.0
	p.refresh_weight()
	var slim: float = (parts["torso"] as Node3D).scale.x
	SM.weight = 0.6
	p.refresh_weight()
	var mid: float = (parts["torso"] as Node3D).scale.x
	SM.weight = 1.0
	p.refresh_weight()
	var big: float = (parts["torso"] as Node3D).scale.x
	check(slim == 1.0 and mid > slim and big > mid, "torso widens with weight (%.2f / %.2f / %.2f)" % [slim, mid, big])
	var head: Node3D = parts["head"]
	var arm: Node3D = parts["armR"]
	check(absf(head.scale.x * big - 1.22) < 0.01 and absf(arm.scale.x * big - 1.0) < 0.01, "head and arms are counter-scaled, so face and hands keep their size")
	check(p.model.get_meta("weight") == 1.0, "weight recorded on the rig")
	# the same function works on NPC humanoids, and never exceeds bounds
	var npc := CharacterBuilder.build_person(Color.RED, Color.BLUE)
	CharacterBuilder.apply_weight(npc, 5.0)
	check(is_equal_approx((npc.get_meta("parts")["torso"] as Node3D).scale.x, 1.0 + GameConfig.WEIGHT_WIDTH), "NPC rig takes weight too; out-of-range input is clamped")
	npc.free()
	# collision capsule is untouched
	check(absf((p._col.shape as CapsuleShape3D).radius - 0.35) < 0.001, "collision capsule is unchanged at full weight")
	await _shot("5_big_aaron")
	# burning: walking works it off, never below zero
	SM.weight = 0.5
	var start: float = SM.weight
	for i in 1500:
		p._burn_weight(0.5)
	check(SM.weight < start and SM.weight > 0.0, "activity burns weight (%.3f -> %.3f)" % [start, SM.weight])
	for i in 20000:
		p._burn_weight(2.0)
	check(SM.weight == 0.0, "weight never goes below zero")
	p._burn_weight(50.0)   # a teleport is not exercise
	SM.weight = 0.4
	p._burn_weight(50.0)
	check(SM.weight == 0.4, "a teleport does not count as exercise")
	SM.weight = 0.0
	p.refresh_weight()


func _aim(p: Node) -> void:
	print("--- D: aiming with the right mouse button")
	p.teleport_to(Vector3(20, 0.1, 0))
	await create_timer(0.6).timeout
	SM.arsenal.clear()
	p.grant_weapon("mitten_popper", 10)
	g.cam_rig.yaw = 1.0
	Input.action_press("aim")
	await create_timer(0.4).timeout
	check(not p.aiming, "right mouse does nothing with fists equipped")
	Input.action_release("aim")
	p.equip("mitten_popper")
	Input.action_press("aim")
	await create_timer(0.8).timeout
	print("DBG input=%s wheel=%s eat=%s paused=%s veh=%s wid=%s own=%s interior=%s" % [p.input_enabled, p.wheel_open, p._eat_t, paused, p.in_vehicle, p.weapon_id, p.owns(p.weapon_id), g.interior_id])
	check(p.aiming and g.cam_rig.aiming, "holding right mouse aims (player and camera)")
	check(absf(angle_difference(p.model.rotation.y, 1.0)) < 0.15, "Aaron turns to face where the camera looks (%.2f vs 1.00)" % p.model.rotation.y)
	check(absf((p.model.get_meta("parts")["armR"] as Node3D).rotation.x - 1.5) < 0.05, "gun arm is raised in the aim pose")
	check(g.cam_rig.cam.fov < 66.0, "camera tightens while aiming (fov %.1f)" % g.cam_rig.cam.fov)
	await _until(func(): return g.cam_rig._aim_k > 0.98, 15.0)
	await create_timer(0.5).timeout
	await _shot("6_aiming")
	Input.action_press("move_forward")
	await create_timer(0.7).timeout
	var slow: float = Vector2(p.velocity.x, p.velocity.z).length()
	Input.action_release("move_forward")
	check(slow > 0.5 and slow < GameConfig.WALK_SPEED * 0.6, "movement is slower while aiming (%.1f m/s)" % slow)
	var rounds: int = SM.arsenal["mitten_popper"]
	await _tap("attack")
	check(SM.arsenal["mitten_popper"] == rounds - 1, "left click still fires while aiming")
	Input.action_release("aim")
	await create_timer(0.5).timeout
	check(not p.aiming and not g.cam_rig.aiming, "releasing returns to normal")
	# menus drop the aim
	Input.action_press("aim")
	await create_timer(0.3).timeout
	p.input_enabled = false
	await create_timer(0.2).timeout
	check(not p.aiming, "disabling controls (menu or dialogue) drops the aim")
	p.input_enabled = true
	Input.action_release("aim")
	p.equip("fists")


func _rob(p: Node) -> void:
	print("--- E: robbing the curd shop")
	WT.reset()
	EC.cash = 20
	SM.arsenal.clear()
	p.grant_weapon("mitten_popper", 10)
	p.equip("mitten_popper")
	await _enter("curd_shop")
	var r: Node = g.robbery
	var clerk: Node3D = r.clerk_of("curd_shop")
	check(clerk != null and r.till("curd_shop") == GameConfig.TILL_CAP, "clerk present, till full ($%d)" % r.till("curd_shop"))
	# interrupted: a brief aim does not scare anyone
	Input.action_press("aim")
	await create_timer(0.5).timeout
	Input.action_release("aim")
	await create_timer(1.5).timeout
	check(not r.is_scared("curd_shop"), "a half-second threat, then lowering the gun, scares nobody")
	# held aim
	Input.action_press("aim")
	await _until(func(): return r.is_scared("curd_shop"), 8.0)
	check(r.is_scared("curd_shop"), "aiming at the clerk puts their hands up")
	check(absf((clerk.get_meta("parts")["armR"] as Node3D).rotation.x - 2.7) < 0.05, "clerk's arms are raised")
	await _shot("7_hands_up")
	Input.action_release("aim")
	check(not (g.get_node("Interior_curd_shop") == null), "interior still present")
	# the counter will not serve a terrified clerk
	check(not g.actors.get_node("curd_shop_counter").available_now(), "no ordering from a clerk with their hands up")
	# take the cash
	p.teleport_to((GameConfig.BUILDINGS["curd_shop"]["origin"] as Vector3) + Vector3(2.4, 0.1, -0.7))
	await create_timer(0.5).timeout
	check(p.prompt.contains("Empty the register"), "register prompt '%s'" % p.prompt)
	var cash0: int = EC.cash
	Input.action_press("interact")
	await _until(func(): return EC.cash > cash0, 6.0)
	Input.action_release("interact")
	check(EC.cash == cash0 + GameConfig.TILL_CAP, "took the till: +$%d" % (EC.cash - cash0))
	check(r.till("curd_shop") == 0, "the register is now empty")
	await _until(func(): return g.interior_id == "", 8.0)
	check(g.interior_id == "" and WT.heat >= 1, "silent alarm: heat %d and thrown out onto the street" % WT.heat)
	check(not r.is_scared("curd_shop"), "robbery state is cleaned up after leaving")
	# coming back later pays almost nothing
	WT.reset()
	await create_timer(0.5).timeout
	await _enter("curd_shop")
	var again: int = r.till("curd_shop")
	check(again < 40, "returning immediately: the till has only refilled to $%d" % again)
	# the register still holds a bounded amount: it can never exceed the cap
	for i in 200:
		r._physics_process(5.0)
	check(r.till("curd_shop") == GameConfig.TILL_CAP, "the till refills only up to the cap ($%d)" % r.till("curd_shop"))
	await _leave()
