extends SceneTree
## Six-level wanted system: crime calibration, per-level response, roadblock, helicopter, cooling.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s tests/six_stars_test.gd [-- SHOTDIR]
var fails := 0
var W: Node
var g: Node
var shots := ""


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(t: float) -> void:
	await create_timer(t).timeout


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots, name])


func _report(kind: String) -> void:
	W._heat_cooldown = 0.0
	W._apply_report({"kind": kind, "pos": g.player.global_position, "heat": GameConfig.CRIMES[kind]["heat"]})


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		shots = args[0]
		DirAccess.make_dir_recursive_absolute(shots)
	W = root.get_node("Wanted")
	var missions := root.get_node("Missions")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await _wait(0.8)
	missions.abort()
	W.enabled = false  # sections 1-2 drive the rules by hand

	check(GameConfig.MAX_HEAT == 6, "six stars")
	for t in [GameConfig.HIDE_TIME_TO_CLEAR, GameConfig.MAX_CARS, GameConfig.MAX_OFFICERS, GameConfig.SEARCH_RADIUS,
			GameConfig.SEARCH_GAP, GameConfig.SPAWN_INTERVALS, GameConfig.POLICE_SPEED_STEPS, GameConfig.LEVEL_POINTS]:
		check(t.size() == GameConfig.MAX_HEAT + 1, "per-level table covers 0..6")

	W.reset()
	for i in 12:
		_report(["theft_job", "car_theft", "hit_and_run"][i % 3])
		if i % 3 == 2:
			W._violent.clear()  # spread out over the day, not a spree
	check(W.heat == 2, "ordinary mischief tops out at 2 (%d)" % W.heat)
	W.reset()
	for i in 14:
		_report("assault")
	check(W.heat >= 5, "a spree reaches 5+ (%d)" % W.heat)
	W.reset()
	_report("bank_robbery")
	check(W.heat == 3, "bank job starts at 3 (%d)" % W.heat)
	_report("bank_robbery")
	_report("bank_robbery")
	check(W.heat >= 4 and W.heat <= 5, "reinforced bank job reaches 4-5 (%d)" % W.heat)
	W.reset()
	for i in 12:
		_report("officer_down")
	check(W.heat == 6, "repeatedly downing officers reaches 6 (%d)" % W.heat)
	W.reset()
	check(W.heat == 0 and W._points == 0.0, "reset wipes crime points")
	W._set_heat(3)
	check(W.armed() == (3 >= GameConfig.ARMED_HEAT), "level 3 officers follow ARMED_HEAT")
	W._set_heat(4)
	check(W.armed(), "level 4 officers are armed")

	# fines scale with level
	var eco := root.get_node("Economy")
	eco.cash = 1000
	var low: int = eco.apply_arrest_penalty(1)
	eco.cash = 1000
	check(eco.apply_arrest_penalty(6) > low, "six-star fine is bigger")

	# cooling: a different car while unseen
	W.reset()
	W._set_heat(3)
	W.report_sighting(g.player.global_position)
	W._last_seen_msec = -100000
	W._set_state(W.State.SEARCH)
	g.player.in_vehicle = g.mission_car
	W._check_car_swap()
	check(W.hidden_timer >= GameConfig.HIDE_TIME_TO_CLEAR[3] * 0.5, "unseen car swap cools half the timer")
	var before: float = W.hidden_timer
	W._check_car_swap()
	check(W.hidden_timer == before, "only once per search")
	g.player.in_vehicle = null
	check(not W.player_indoors(), "street is not indoors")
	g.interior_id = "test"
	check(W.player_indoors(), "a shop interior hides")
	g.interior_id = ""

	# live response
	W.reset()
	W.enabled = true
	g.player.teleport_to(Vector3(20, 0.1, 0))
	for level in ([6] if shots != "" else [1, 2, 5, 6]):  # software rendering is slow
		W._spawn_timer = 0.0   # do not inherit the previous level's spawn delay
		W._set_heat(level)
		var t := 0.0
		while t < 20.0:
			await _wait(0.5)
			t += 0.5
			W.report_sighting(g.player.global_position)
			W._arrest_t = 0.0  # keep the suspect free for the whole measurement
			W._arrest_hold = 1.0  # and their corks from ending the chase: officers are armed from one star
			var driven := get_nodes_in_group("police_cars").filter(func(c): return c.has_driver)
			if t >= 10.0 and (level < 5 or not get_nodes_in_group("police_air").is_empty()):
				break
		var cars := get_nodes_in_group("police_cars")
		var live := cars.filter(func(c): return c.has_driver)
		var vans := cars.filter(func(c): return c.variant == "van")
		print("  level %d: cars=%d driven=%d officers=%d vans=%d air=%d" % [level, cars.size(), live.size(),
			get_nodes_in_group("officers").size(), vans.size(), get_nodes_in_group("police_air").size()])
		check(live.size() <= GameConfig.MAX_CARS[level] and get_nodes_in_group("officers").size() <= GameConfig.MAX_OFFICERS[level], "level %d stays under the unit caps" % level)
		check(cars.size() >= 1, "level %d sends a cruiser" % level)
		if level >= 5:
			check(not vans.is_empty(), "level %d brings a tactical van" % level)
			check(get_nodes_in_group("police_air").size() == 1, "level %d has one helicopter" % level)
		else:
			check(get_nodes_in_group("police_air").is_empty(), "no helicopter below 5")
	W.enabled = false
	var heli: Node3D = get_first_node_in_group("police_air")
	g.player.teleport_to(Vector3(20, 0.1, 0))
	heli.spot = g.player.global_position
	heli.global_position = heli.spot + Vector3(6, heli.ALTITUDE, 6)
	await _wait(0.5)
	check(heli.can_see(g.player), "searchlight keeps sight in the open")
	g.interior_id = "test"
	check(not heli.can_see(g.player), "indoors breaks the helicopter's sight")
	g.interior_id = ""
	await _wait(0.6)
	await _shot("1_level6_heli")
	if shots != "":
		var cam := Camera3D.new()
		root.add_child(cam)
		cam.global_position = heli.global_position + Vector3(7, -1, -9)
		cam.look_at(heli.global_position)
		cam.current = true
		await _wait(0.15)
		await _shot("2_helicopter")
		var i := 0
		for c in get_nodes_in_group("police_cars"):
			if c.variant != "cruiser" and i < 2:
				cam.global_position = c.global_position + c.global_transform.basis * Vector3(5.5, 2.8, -4.5)
				cam.look_at(c.global_position + Vector3.UP)
				await _wait(0.15)
				await _shot("3_variant_%d_%s" % [i, c.variant])
				i += 1
		cam.queue_free()

	# roadblock
	W.reset()
	await _wait(0.3)
	W._set_heat(4)
	g.player.teleport_to(Vector3(-60, 0.1, 0))
	g.player.model.rotation.y = -PI / 2.0  # facing +X
	var ok := false
	for yaw: float in [-PI / 2.0, PI / 2.0, 0.0, PI]:
		g.player.model.rotation.y = yaw
		ok = g.spawn_roadblock()
		if ok:
			break
	await _wait(0.5)
	var block := get_nodes_in_group("police_roadblock")
	check(ok and block.size() == 2, "roadblock of two parked cruisers (%d)" % block.size())
	if block.size() == 2:
		var d: float = block[0].global_position.distance_to(g.player.global_position)
		check(d > 45.0 and d < 145.0 and not block[0].has_driver, "it is ahead at a distance and parked (%.0f m)" % d)
		if shots != "":
			var cam := Camera3D.new()
			root.add_child(cam)
			var mid: Vector3 = (block[0].global_position + block[1].global_position) * 0.5
			cam.global_position = mid + Vector3(9, 8, 9)
			cam.look_at(mid)
			cam.current = true
			await _wait(0.15)
			await _shot("4_roadblock")
			cam.queue_free()

	# search circle + HUD
	W.report_sighting(g.player.global_position + Vector3(12, 0, 8))
	W._last_seen_msec = -100000
	W._set_state(W.State.SEARCH)
	W.hidden_timer = 9.0
	await _wait(1.8)
	await _shot("5_search_hud")
	W.busted.emit()
	await _wait(0.6)
	await _shot("6_busted")
	await _wait(2.5)
	check(W.heat == 0 and get_nodes_in_group("police_air").is_empty(), "arrest clears heat and the helicopter")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
