extends SceneTree
## Cold on Arrival: vendor at The Clearing, hotdish from the Hut, both bridges, eat/arrest fail, single payout.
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
func _run() -> void:
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	var M: Node = root.get_node("Missions")
	var E: Node = root.get_node("Economy")
	var p: Node = g.player
	M.abort()
	ok(not g.vendor_it.is_shown(), "vendor hidden before Past Due") if g.vendor_it.has_method("is_shown") else null
	M.completed["past_due"] = true
	E.cash = 100
	# start via the interactable's own signal
	g.vendor_it.triggered.emit(g.vendor_it)
	ok(M.active.get("id", "") == "cold_arrival", "favor starts from vendor")
	M.notify("entered:diner")
	ok(M.current_step_id() == "cold_buy", "enter hut advances")
	# buy hotdish through the real purchase hook
	g._on_purchased({"kind": "food", "item": "hotdish", "name": "Tater Tot Hotdish", "gain": 0.1})
	ok(M.current_step_id() == "cold_deliver" and g._carrying_order, "hotdish bagged, no eating")
	# cross the Veterans bridge with it
	p.teleport_to(Vector3(137, 0.1, 2))
	await create_timer(0.3).timeout
	ok(g._cold_comment_done, "route comment fires on the bridge")
	# eating something else fails the job
	g._on_purchased({"kind": "food", "item": "pie", "name": "Pie", "gain": 0.05})
	ok(not M.is_active() and not g._carrying_order, "eating fails and clears the bag")
	ok(not M.completed.has("cold_arrival"), "not completed after failing")
	# clean retry, deliver across the NORTH bridge
	g.vendor_it.triggered.emit(g.vendor_it)
	M.notify("entered:diner")
	g._on_purchased({"kind": "food", "item": "hotdish", "name": "Tater Tot Hotdish", "gain": 0.1})
	ok(g._carrying_order, "retry bags exactly one order")
	p.teleport_to(Vector3(137, 0.1, -60))
	await create_timer(0.3).timeout
	var cash0: int = E.cash
	p.teleport_to(GameConfig.loc("cold_vendor") + Vector3(1, 0.1, 0))
	await _until(func(): return M.completed.has("cold_arrival"))
	ok(M.completed.has("cold_arrival"), "delivery completes")
	ok(E.cash == cash0 + 40, "paid once (+40)")
	ok(not g.vendor_it.availability_check.call(), "vendor offers nothing after payout")
	await create_timer(1.0).timeout
	ok(E.cash == cash0 + 40, "no second payout")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails else 0)
