extends SceneTree
## Johnny's side jobs end to end: Curds Run (deliver / eat-it fail), Hold-Up, Getaway, plus the
## failure and reset paths. Headless-friendly (no screenshots).
##   godot --headless --path . -s tests/side_jobs_test.gd
var fails := 0
var _jacks := 0
var g: Node
var M: Node
var EC: Node
var WT: Node
var SM: Node


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _until(cond: Callable, timeout: float) -> void:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1


func _tap(action: String, secs := 0.15) -> void:
	Input.action_press(action)
	await create_timer(secs).timeout
	Input.action_release(action)
	await create_timer(0.1).timeout


func _start(kind_index: int) -> void:
	g._job_rotation = kind_index
	g.start_job()
	await create_timer(0.2).timeout


func _run() -> void:
	M = root.get_node("Missions")
	EC = root.get_node("Economy")
	WT = root.get_node("Wanted")
	SM = root.get_node("SaveManager")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	M.abort()
	M.completed["past_due"] = true
	var p: Node = g.player
	var cash_g := 0
	var fenced: Array = []
	M.mission_failed.connect(func(id: String, _r: String) -> void: fenced.append(id))
	var done: Array = []
	M.mission_completed.connect(func(id: String) -> void: done.append(id))

	print("--- Curds Run: deliver")
	EC.cash = 30
	await _start(1)
	check(M.is_active() and M.active["id"] == "job_curds_run" and M.current_step_id() == "curds_enter", "Johnny hands out the Curds Run")
	var door: Vector3 = GameConfig.BUILDINGS["curd_shop"]["door"]
	await _walk_into("curd_shop")
	check(M.current_step_id() == "curds_buy", "entering the Emporium advances the job (step %s)" % M.current_step_id())
	g.open_shop("curd_shop", true)
	var cash0: int = EC.cash
	g.shop_menu._buttons["curds_basket"].pressed.emit()
	check(g._carrying_curds and EC.cash == cash0 - 6 and SM.weight == 0.0, "the basket is bagged, paid for, not eaten")
	check(M.current_step_id() == "curds_deliver", "next: deliver to Johnny")
	g._exit_now()
	p.input_enabled = true
	p.teleport_to(GameConfig.loc("johnny_home") + Vector3(0, 0.1, 1.0))
	await _until(func(): return done.has("job_curds_run"), 5.0)
	check(done.has("job_curds_run") and EC.cash == cash0 - 6 + 45, "delivered: +$45 reward (cash %d)" % EC.cash)
	check(not g._carrying_curds, "carrying flag cleared")

	print("--- Curds Run: eating the delivery fails the job")
	await _start(1)
	p.teleport_to(door + Vector3(0, 0.1, 0))
	await create_timer(0.5).timeout
	await _walk_into("curd_shop")
	await create_timer(0.4).timeout
	g.open_shop("curd_shop", true)
	g.shop_menu._buttons["curds_basket"].pressed.emit()
	var cash1: int = EC.cash
	g.open_shop("curd_shop", true)
	g.shop_menu._buttons["curds_beer"].pressed.emit()
	check(fenced.has("job_curds_run") and not M.is_active(), "buying food while carrying the delivery fails the job")
	check(not g._carrying_curds and EC.cash == cash1 - 9, "reset: flag cleared, no reward")
	await _until(func(): return p.input_enabled, 8.0)
	g._exit_now()
	p.input_enabled = true

	print("--- Hold-Up")
	SM.arsenal.clear()
	await _start(2)
	check(not M.is_active(), "no gun: Johnny refuses the hold-up")
	p.grant_weapon("mitten_popper", 12)
	p.equip("mitten_popper")
	g._job_rotation = 2
	g.start_job()
	await create_timer(0.2).timeout
	check(M.is_active() and M.active["id"] == "job_hold_up", "with a gun the Hold-Up starts")
	p.teleport_to(door + Vector3(0, 0.1, 0))
	await create_timer(0.5).timeout
	await _tap("interact")
	await _until(func(): return g.interior_id == "curd_shop", 5.0)
	await create_timer(0.4).timeout
	var r: Node = g.robbery
	EC.tills["curd_shop"] = 140.0
	r._scare("curd_shop", r.clerk_of("curd_shop"))
	var cash2: int = EC.cash
	r._take_cash("curd_shop")
	check(EC.cash == cash2 + 140 and M.current_step_id() == "hold_escape", "robbery takes the till and advances to the escape")
	await _until(func(): return g.interior_id == "", 6.0)
	check(WT.heat >= 1, "the alarm raised heat (%d)" % WT.heat)
	WT.reset()
	await _until(func(): return M.current_step_id() == "hold_home", 20.0)
	check(M.current_step_id() == "hold_home", "heat gone: head home")
	var cash3: int = EC.cash
	p.teleport_to(GameConfig.loc("safehouse") + Vector3(0, 0, 1))
	await _until(func(): return done.has("job_hold_up"), 5.0)
	check(done.has("job_hold_up") and EC.cash == cash3 + 60, "Hold-Up paid +$60")

	print("--- Getaway")
	cash_g = EC.cash
	var car = await _jack_with_job(p)
	check(M.current_step_id() == "get_drive" and p.in_vehicle == car, "carjacking advances the job and Aaron is in the car")
	# on foot at the garage must not pay (the car is left far behind, which also fails the job)
	p.exit_vehicle()
	p.teleport_to(GameConfig.loc("garage_fence"))
	await create_timer(1.0).timeout
	check(not done.has("job_getaway") and M.current_step_id() != "get_cool" and EC.cash == cash_g, "arriving on foot does not complete or pay the job")
	check(fenced.has("job_getaway") and not M.is_active(), "abandoning the stolen car fails the job cleanly")
	fenced.clear()
	M.abort()
	# a different car at the garage does not count either
	car = await _jack_with_job(p)
	p.exit_vehicle()
	var other = null
	for n in get_nodes_in_group("vehicles"):
		if n != car and n.enterable and n.driver == null and not n.traffic and n.occupant == null:
			other = n
			break
	other.global_position = GameConfig.loc("garage_fence") + Vector3(0, 0.05, 0)
	p.teleport_to(GameConfig.loc("garage_fence"))
	p.enter_vehicle(other)
	await create_timer(1.0).timeout
	check(not done.has("job_getaway") and M.current_step_id() != "get_cool" and EC.cash == cash_g, "a different car at the garage does not count")
	p.exit_vehicle()
	other.global_position = Vector3(-60, 0.05, 60)   # take the wrong car away from the garage
	M.abort()
	fenced.clear()
	# the real thing: drive the carjacked car there
	car = await _jack_with_job(p)
	car.set_physics_process(true)
	car.global_position = GameConfig.loc("garage_fence") + Vector3(0, 0.05, 0)   # Aaron rides along
	await _until(func(): return M.current_step_id() != "get_drive", 5.0)
	check(M.current_step_id() == "get_cool", "driving the stolen car to the garage advances the job")
	WT.reset()
	await _until(func(): return done.has("job_getaway"), 25.0)
	check(done.has("job_getaway") and EC.cash == cash_g + 80, "Getaway pays +$80 only when done in the real car (cash %d)" % EC.cash)
	p.exit_vehicle()

	print("--- Curds Run is skipped cleanly when broke or stuffed")
	EC.cash = 3
	await _start(1)
	check(not M.is_active(), "too poor for curds: job not offered")
	EC.cash = 50
	SM.weight = 1.0
	await _start(1)
	check(not M.is_active(), "too stuffed for curds: job not offered")
	SM.weight = 0.0
	EC.cash = 20
	await _start(1)
	check(M.is_active(), "with cash and room it starts")
	EC.spend(EC.cash - 2)
	await create_timer(0.3).timeout
	check(not M.is_active() and fenced.has("job_curds_run"), "losing the cash mid-job fails it instead of softlocking")

	print("--- Past Due: rooster alternate ending")
	M.abort()
	M.completed.erase("past_due")
	SM.arsenal.clear()
	EC.cash = 300
	EC.fund = 0
	await _rooster_case(p, true)
	await _rooster_case(p, false)
	print("--- Past Due: E pressed during the rooster's arc")
	var rooster_old = g.johnny.get_node_or_null("RubberRooster")
	if rooster_old:
		rooster_old.queue_free()
	await create_timer(0.2).timeout
	M.abort()
	M.completed.erase("past_due")
	EC.cash = 300
	EC.fund = 0
	EC.contributions.clear()
	_past_due_at_deliver()
	p.teleport_to(GameConfig.loc("johnny_door") + Vector3(0, 0.1, 2.0))
	await create_timer(0.6).timeout
	_key_t()
	await create_timer(0.1).timeout
	await _tap("interact")
	await _until(func(): return M.completed.has("past_due"), 40.0)
	await create_timer(1.6).timeout
	check(EC.fund == GameConfig.PAYMENT_DUE, "E during the toss pays normally (fund %d)" % EC.fund)
	check(not g._rooster_kept and not M.skip_reward and not g._rooster_busy, "no rooster or reward state left behind")
	check(g.johnny.get_node_or_null("RubberRooster") == null, "the cancelled rooster never lands")
	M.completed.erase("past_due")
	_past_due_at_deliver()
	_key_t()
	await create_timer(0.1).timeout
	g._cancel_rooster()
	await create_timer(1.6).timeout
	check(M.current_step_id() == "deliver" and not g._rooster_kept and not M.skip_reward and g.johnny.get_node_or_null("RubberRooster") == null, "restart during the toss cancels it cleanly")

	print("--- arrest fails a side job")
	EC.cash = 50
	SM.weight = 0.0
	M.abort()
	M.completed["past_due"] = true
	fenced.clear()
	await _start(1)
	check(M.is_active(), "a job is running before the arrest")
	var before: Variant = M.on_arrest()
	check(not M.is_active() and fenced.has("job_curds_run"), "being arrested ends the job cleanly")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


func _past_due_at_deliver() -> void:
	var data: Dictionary = load("res://scripts/core/mission_data.gd").PAST_DUE.duplicate(true)
	M.start(data)
	var idx := 0
	for i in (data["steps"] as Array).size():
		if data["steps"][i]["id"] == "deliver":
			idx = i
	M._enter_step(idx, true)


func _rooster_case(p: Node, rooster: bool) -> void:
	M.abort()
	M.completed.erase("past_due")
	EC.cash = 300
	EC.fund = 0
	EC.contributions.clear()
	_past_due_at_deliver()
	p.teleport_to(GameConfig.loc("johnny_door") + Vector3(0, 0.1, 2.0))
	await create_timer(0.6).timeout
	check(M.current_step_id() == "deliver", "at the delivery step")
	if rooster:
		check(g._rooster_available(), "the rooster control is offered near Johnny")
		_key_t()
		await create_timer(0.1).timeout
		_key_t()   # mashing the key must not double fire
		await create_timer(0.2).timeout
		check(g._rooster_busy, "the rooster is in the air (visible arc)")
		await _until(func(): return M.completed.has("past_due"), 40.0)
		check(M.completed.has("past_due"), "alternate ending marks Past Due completed")
		await create_timer(0.5).timeout
		check(EC.cash == 300 and EC.fund == 0, "money kept, no payment, no bonus (cash %d fund %d)" % [EC.cash, EC.fund])
		check(johnny_has_rooster(), "Johnny is wearing the rubber rooster")
		var f := FileAccess.get_file_as_string("user://save.json")
		var d: Dictionary = JSON.parse_string(f)
		check((d["completed"] as Array).has("past_due") if d["completed"] is Array else d["completed"].has("past_due"), "completion is saved")
		g._toss_rooster()
		check(not g._rooster_busy and EC.cash == 300, "tossing again after the ending does nothing")
	else:
		await _tap("interact")
		await _until(func(): return M.completed.has("past_due"), 40.0)
		check(M.completed.has("past_due") and EC.fund == GameConfig.PAYMENT_DUE and EC.cash == 300 - GameConfig.PAYMENT_DUE + int(load("res://scripts/core/mission_data.gd").PAST_DUE.get("reward", 0)), "normal E delivery still pays Johnny (fund %d cash %d)" % [EC.fund, EC.cash])
		check(not g._rooster_kept, "no rooster state leaks into the normal ending")


func johnny_has_rooster() -> bool:
	return g.johnny.get_node_or_null("RubberRooster") != null


func _key_t() -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_T
		ev.physical_keycode = KEY_T
		ev.pressed = pressed
		Input.parse_input_event(ev)


## Starts the Getaway job and carjacks a fresh ambient car with real input; returns that car.
func _jack_with_job(p: Node) -> Node:
	M.abort()
	_jacks += 1
	if p.last_jacked != null and is_instance_valid(p.last_jacked):
		p.last_jacked.set_physics_process(false)   # park the previous stolen car well clear of the fixture
		p.last_jacked.global_position = Vector3(-70, 0.05, -50.0 + 8.0 * _jacks)
	await _start(3)
	var car = null
	for n in get_nodes_in_group("vehicles"):
		if n.traffic and n.occupant != null:
			car = n
			break
	car.set_physics_process(false)
	car.global_position = Vector3(-26, 0.05, -2.5)
	car.rotation.y = -PI / 2.0
	car.speed = 0.0
	p.teleport_to(car.to_global(Vector3(-1.9, 0.1, 0.2)))
	await create_timer(0.8).timeout
	await _tap("interact")
	car.set_physics_process(true)
	return car


## Shops are walk-in: step off the street into the building.
func _walk_into(id: String) -> void:
	var door: Vector3 = GameConfig.BUILDINGS[id]["door"]
	for site: Dictionary in g.world.interiors.sites:
		if g.world.interiors.distance_to_site(site, door) <= 3.0:
			g.player.teleport_to((site["xf"] as Transform3D) * Vector3(0, 0.1, 0))
			await create_timer(1.0).timeout
			return
