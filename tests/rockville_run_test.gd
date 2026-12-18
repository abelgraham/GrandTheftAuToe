extends SceneTree
## Hot Hands Delivery: Hotdish Hut (St. Cloud) -> Cheeto at Stoney's (Rockville) -> Co-op envelope -> Johnny.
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
func _start(g: Node, M: Node) -> void:
	g.hot_it.triggered.emit(g.hot_it)
	M.notify("entered:diner")
	g._on_purchased({"kind": "food", "item": "hotdish", "name": "Tater Tot Hotdish", "gain": 0.1})
func _run() -> void:
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	var M: Node = root.get_node("Missions")
	var E: Node = root.get_node("Economy")
	var p: Node = g.player
	var TL: Script = load("res://scripts/core/town_layout.gd")
	M.abort()
	ok(TL.STONEYS_LOT.x < -400.0 and GameConfig.loc("rockville_coop").distance_to(TL.ROCKVILLE_COOP) < 10.0, "Stoney's and Co-op are in Rockville")
	ok(not g.hot_it.availability_check.call(), "offer hidden before Past Due")
	M.completed["past_due"] = true
	ok(g.hot_it.availability_check.call(), "offer available after Past Due")
	E.cash = 100
	# fail by eating
	_start(g, M)
	ok(M.active.get("id", "") == "hot_hands" and M.current_step_id() == "hot_bar" and g._carrying_order, "hotdish bagged, heading to Stoney's")
	g._on_purchased({"kind": "food", "item": "pie", "name": "Pie", "gain": 0.05})
	ok(not M.is_active() and M.target_position() == null and not g._carrying_order, "eating clears job and marker")
	ok(g.hot_it.availability_check.call(), "retry allowed after eating")
	# fail by arrest
	_start(g, M)
	M.on_arrest()
	ok(not M.is_active() and not g._carrying_order and not M.completed.has("hot_hands"), "arrest clears job, no completion")
	# clean run
	_start(g, M)
	M.notify("entered:stoneys")
	ok(M.current_step_id() == "hot_coop" and not g._carrying_order, "Cheeto takes the order, next the Co-op")
	var tp: Vector3 = M.target_position()
	ok(tp.x < -400.0, "objective marker is in Rockville")
	p.teleport_to(GameConfig.loc("rockville_coop") + Vector3(1, 0.1, 0))
	await _until(func(): return M.current_step_id() == "hot_return")
	ok(M.current_step_id() == "hot_return", "Co-op envelope picked up")
	var cash0: int = E.cash
	p.teleport_to(GameConfig.loc("johnny_home") + Vector3(1, 0.1, 0))
	await _until(func(): return M.completed.has("hot_hands"))
	ok(M.completed.has("hot_hands"), "delivery completes")
	ok(E.cash == cash0 + 60, "paid once (+60)")
	ok(not g.hot_it.availability_check.call(), "no repeat offer")
	root.get_node("SaveManager").save_game()
	await create_timer(1.0).timeout
	ok(E.cash == cash0 + 60, "no second payout")
	var SM: Node = root.get_node("SaveManager")
	M.completed.clear()
	SM.load_game()
	ok(M.completed.has("hot_hands"), "completion survives reload (no duplicate payout)")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails else 0)
