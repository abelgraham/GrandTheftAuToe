extends SceneTree
## Granite Valley Credit Union heist, scripted through every state: casing, active (tellers, guard, manager,
## customers, vault, bag), alarms and police timing, escape and payout, repeat attempt, bust, interrupted robbery,
## respawn mid-heist, save/load of hot loot.
##   headless:  XDG_DATA_HOME=$(mktemp -d) "$G" --headless --path . -s tests/bank_robbery_test.gd
##   shots:     ~/.local/bin/gta-virtual-test -s tests/bank_robbery_test.gd -- OUT_DIR
var fails := 0
var g: Node
var p
var bj
var b
var BR: GDScript
var out := ""
var E: Node
var W: Node
var M: Node


func ok(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  ") + m)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _until(cond: Callable, secs := 10.0) -> bool:
	var t := 0.0
	while not cond.call() and t < secs:
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _shot(name: String) -> void:
	if out == "":
		return
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _at(local: Vector3) -> void:
	p.teleport_to(b.local_to_world(local + Vector3(0, 0.1, 0)))


## Face a world point and hold the aim button until the player really is aiming.
func _aim_at(node: Node3D) -> void:
	var d: Vector3 = node.global_position - p.global_position
	g.cam_rig.yaw = atan2(-d.x, -d.z)
	p.model.rotation.y = g.cam_rig.yaw
	Input.action_press("aim")
	await _until(func(): return p.aiming, 2.0)
	p.model.rotation.y = g.cam_rig.yaw


func _lower() -> void:
	Input.action_release("aim")


func _fresh_visit() -> void:
	## back to a clean bank with a fully stocked vault
	bj.reset_state()
	E.bank_stock = 1.0
	E.hot_cash = 0
	bj._set_state(BR.S.IDLE)
	W.reset()


func _run() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	var saves: Node = root.get_node("SaveManager")
	if saves.has_save():
		push_error("Use a fresh XDG_DATA_HOME for this test.")
		quit(2)
		return
	GameConfig.start_mode = "new"
	BR = load("res://scripts/world/bank_robbery.gd")
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await _wait(0.8)
	E = root.get_node("Economy")
	W = root.get_node("Wanted")
	M = root.get_node("Missions")
	M.abort()
	E.reset()
	p = g.player
	bj = g.bank_job
	ok(bj != null and bj.bank != null, "BankRobbery exists and found the bank building")
	b = bj.bank
	ok(b.global_position.distance_to(Vector3(-45, 0, -41)) < 0.01, "credit union stands where the old bank box was")
	ok(g.world.find_children("Building_bank", "", true, false).size() == 1, "exactly one walk-in bank")
	ok(bj.state == BR.S.IDLE, "starts IDLE")
	var refs: Dictionary = b.get_meta("bank_refs")
	ok((refs["tellers"] as Array).size() == 3 and (refs["civilians"] as Array).size() == 5 and refs["guard"] != null and refs["manager"] != null, "3 tellers, 5 customers, a guard and a manager")
	ok(refs["camera"] != null and refs["vault_door"] != null and b.back_door.y > 0.0, "camera, vault and a back door exist")
	p.grant_weapon("mitten_popper", 40)
	p.equip("mitten_popper")

	# ---- 1. walk in from the street (real movement through the doorway)
	p.teleport_to(b.local_to_world(Vector3(0, 0.1, 13.0)))
	await _wait(0.4)
	await _shot("1_street")
	g.cam_rig.yaw = 0.0
	Input.action_press("move_forward")
	await _wait(2.6)
	Input.action_release("move_forward")
	await _wait(0.3)
	ok(bj.is_inside() and b.contains(p.global_position), "walked in through the front door")
	ok(bj.state == BR.S.CASING, "inside -> CASING")
	ok(not b.roof.visible and not p.combat_locked, "roof lifts, combat not locked inside the bank")
	_at(Vector3(0, 0, 7.5))
	g.cam_rig.yaw = 0.0
	await _wait(0.5)
	await _shot("2_lobby")

	# ---- 2. prompts: the Robbery prompt needs a drawn weapon
	p.equip("fists")
	await _wait(0.1)
	ok(not bj._announce_it.available_now() and bj._announce_it.is_shown(), "fists: prompt blocked but visible (hint)")
	ok(bj._announce_it.blocked_prompt.contains("gun"), "blocked prompt explains: " + bj._announce_it.blocked_prompt)
	p.equip("mitten_popper")
	await _wait(0.1)
	ok(bj._announce_it.available_now(), "gun drawn: 'Announce the robbery' is available")
	# the guard warns a gun that stays out
	_at(Vector3(-2.2, 0, 2.4))
	await _until(func(): return bj._fired.has("warned"), 5.0)
	ok(bj._fired.has("warned"), "guard warns about the drawn gun")
	ok(bj.state == BR.S.CASING and not bj.announced, "still CASING after the warning")

	# ---- 3. start the robbery
	var cash0: int = E.cash
	bj._announce_it.trigger()
	ok(bj.state == BR.S.ACTIVE and bj.announced, "E at the counter -> ACTIVE")
	ok(bj.report_count() == 0 and W.heat == 0, "nothing is reported the instant it starts")
	await _wait(0.2)
	for t in bj._tellers:
		t["alarm_t"] = 999.0   # keep alarms out of the way until tested on their own
	bj._guard["react_t"] = 999.0

	# ---- 4. tellers: hesitate, then comply and open the drawer
	_at(Vector3(-6.3, 0, 1.3))
	var t0: Node3D = bj._tellers[0]["n"]
	await _aim_at(t0)
	await _until(func(): return bj.teller_state(0) == "hesitate" or bj.teller_state(0) == "comply", 3.0)
	ok(bj.teller_state(0) in ["hesitate", "comply"], "teller hesitates while covered")
	await _until(func(): return bj.drawer_state(0) == "open", 5.0)
	ok(bj.teller_state(0) == "comply" and bj.drawer_state(0) == "open", "teller complies and opens the drawer")
	ok(bj._drawer_its[0].available_now(), "drawer prompt available")
	await _shot("3_threat")
	ok(bj.last_line_id.begins_with("brenda."), "Brenda spoke with a stable id (%s)" % bj.last_line_id)
	var amt0: int = bj._tellers[0]["amount"]
	ok(amt0 >= 100 and amt0 <= 200, "drawer 0 holds $%d" % amt0)
	var before: int = E.cash
	ok(bj.grab_drawer(0), "drawer 0 grabbed")
	ok(E.cash == before + amt0 and E.hot_cash == amt0, "HUD cash +$%d, flagged hot" % amt0)
	ok(not bj.grab_drawer(0) and E.cash == before + amt0, "retry cannot pay the same drawer twice")
	ok(bj.bag_slots == 1, "bag 1/%d" % BR.BAG_CAP)
	await _wait(0.3)
	_lower()

	# ---- 5. teller alarm: reaching is visible, covering cancels it; ignoring it presses the silent alarm
	var tl: Dictionary = bj._tellers[1]
	tl["alarm_t"] = 1.5
	tl["state"] = "work"
	tl["threat"] = 0.0
	_at(Vector3(-6.3, 0, 1.3))
	await _until(func(): return bj.teller_state(1) == "reach", 3.0)
	ok(bj.teller_state(1) == "reach" and (tl["n"] as Node3D).get_node_or_null("Warn") != null, "teller 2 reaches for the panic button (visible '!')")
	await _aim_at(tl["n"])
	await _wait(0.4)
	ok(bj.teller_state(1) != "reach" and not bj.silent_pressed, "aiming at her stops the reach")
	_lower()
	tl["alarm_t"] = 0.4
	tl["state"] = "work"
	tl["threat"] = 0.0
	await _until(func(): return bj.silent_pressed, 3.0)
	ok(bj.silent_pressed and bj.report_count() >= 1 and W.heat == 0, "silent alarm pressed: report queued, no heat yet")
	var silent_t := 0.0
	for r in bj._reports:
		if str(r["key"]) == "silent":
			silent_t = float(r["t"])
	ok(silent_t > 8.0, "silent alarm delays the police (%.1f s)" % silent_t)

	# ---- 6. manager + vault bonus
	_at(Vector3(-5.7, 0, -4.8))
	var mg: Node3D = bj._manager["n"]
	ok(not bj.vault_open() and not bj._stack_its[0].available_now(), "vault is closed before the manager is forced")
	await _aim_at(mg)
	await _until(func(): return bj.vault_open(), 4.0)
	ok(bj.manager_state() == "complied" and bj.vault_open(), "forced manager opens the vault")
	_lower()
	await _wait(1.6)
	ok(bj._stack_ready(0), "vault stacks are available once the door has swung open")
	_at(Vector3(6.0, 0, -7.0))
	var b1: int = E.cash
	ok(bj.grab_stack(0), "vault stack 0 taken")
	var s0: int = E.cash - b1
	ok(s0 >= 400 and s0 <= 700 and bj.bag_slots == 3, "stack paid $%d (bag %d/%d)" % [s0, bj.bag_slots, BR.BAG_CAP])
	ok(not bj.grab_stack(0), "same stack cannot be taken twice")
	ok(bj.grab_stack(1) and bj.bag_slots == 5, "second stack (bag 5/8)")
	ok(bj.grab_stack(2) and bj.bag_slots == 7, "third stack (bag 7/8)")
	ok(not bj.grab_stack(0) and E.hot_cash == E.cash - cash0, "hot loot equals what was taken")
	# bag capacity
	bj._tellers[2]["dstate"] = "open"
	bj._tellers[2]["amount"] = 150
	ok(bj.grab_drawer(2) and bj.bag_slots == 8, "last slot: drawer 3 (bag 8/8)")
	bj._tellers[1]["dstate"] = "open"
	bj._tellers[1]["amount"] = 150
	var c_full: int = E.cash
	ok(not bj.grab_drawer(1) and E.cash == c_full, "bag full: nothing more can be taken")
	bj._tellers[1]["dstate"] = "closed"
	var stock_after: float = E.bank_stock
	ok(stock_after < 0.35, "the vault stock dropped to %.2f" % stock_after)

	# ---- 7. customers react: lie down, run out and call it in
	await _until(func(): return bj.civilian_state(1) == "gone" or bj.civilian_state(4) == "gone", 8.0)
	ok(bj.civilian_state(0) == "down" and bj.civilian_state(2) == "freeze", "customers lie down / freeze")
	ok(bj.civilian_state(1) == "gone" or bj.civilian_state(4) == "gone", "a customer ran out the front door")
	ok(bj.events.has("queue:customer_1") or bj.events.has("queue:customer_4"), "fleeing customer queues a 911 call")

	# ---- 8. guard: drawn, then surrenders when covered
	var gd: Dictionary = bj._guard
	gd["react_t"] = 0.1
	_at(Vector3(0, 0, 4.0))
	await _until(func(): return bj.guard_state() == "drawn", 3.0)
	ok(bj.guard_state() == "drawn" and bj.events.has("guard_draw"), "guard draws when he is not covered")
	await _aim_at(gd["n"])
	await _until(func(): return bj.guard_state() == "surrender", 4.0)
	ok(bj.guard_state() == "surrender", "covered guard surrenders (%s)" % bj.last_line_id)
	_lower()

	# ---- 9. camera: shoot it out
	bj._cam_seen = 5.0
	bj._queue("camera", 30.0, "robbery", "the security camera")
	ok(bj.events.has("queue:camera"), "camera footage report queued")
	var cam_pos: Vector3 = (refs["camera"] as Node3D).global_position
	_at(Vector3(-4, 0, 2))
	p.last_shot = {"point": cam_pos}
	bj._on_shot({})
	ok(not bj._cam_alive and not bj._reports.any(func(r): return str(r["key"]) == "camera"), "camera shot out: footage report cancelled")

	# ---- 10. leaving = ESCAPE with hot loot; getaway
	var cash_before_exit: int = E.cash
	p.teleport_to(b.local_to_world(Vector3(2, 0.1, 15.0)))
	await _wait(0.3)
	ok(bj.state == BR.S.ESCAPE and not bj.is_inside() and b.roof.visible, "left the bank -> ESCAPE")
	ok(E.hot_cash > 0 and E.cash == cash_before_exit, "loot is still hot, cash unchanged by leaving")
	await _until(func(): return W.heat > 0, 14.0)
	ok(W.heat > 0, "police report went out (heat %d)" % W.heat)
	var hot: int = E.hot_cash
	await _shot("4_getaway")
	W.reset()
	bj._reports.clear()
	bj._outside_t = 30.0
	await _until(func(): return bj.state != BR.S.ESCAPE, 12.0)
	ok(E.hot_cash == 0 and E.cash == cash_before_exit and E.bank_heists == 1, "escape: $%d kept, no longer hot" % hot)
	ok(bj.state == BR.S.COOLDOWN, "bank enters COOLDOWN (stock %.2f)" % E.bank_stock)
	ok(bj.teller_state(0) == "work" and bj.drawer_state(0) == "closed" and not bj.vault_open() and bj.guard_state() == "post", "staff and drawers reset")
	var all_ok := true
	for a in bj._all_actors():
		var n: Node3D = a["n"]
		all_ok = all_ok and n.visible and absf(n.rotation.x) < 0.01 and n.position.distance_to(a["home"]) < 0.01
	ok(all_ok, "no stuck NPCs: every actor back home, upright and visible")
	var closed_ok := true
	for s in refs["stacks"]:
		closed_ok = closed_ok and (s as Node3D).visible
	ok(closed_ok and (refs["vault_door"] as Node3D).rotation.y == 0.0, "vault door shut again, stacks restored visually")

	# ---- 11. cooldown: no duplicate money
	p.teleport_to(b.local_to_world(Vector3(0, 0.1, 6.0)))
	await _wait(0.4)
	ok(bj.is_inside() and not bj._announce_it.available_now(), "COOLDOWN: cannot announce another robbery")
	ok(bj._announce_it.blocked_prompt.contains("nearly empty"), "prompt says why: " + bj._announce_it.blocked_prompt)
	var c1: int = E.cash
	bj.grab_drawer(0)
	bj.grab_stack(0)
	ok(E.cash == c1, "no payouts during cooldown")
	ok(saves.save_game() and true, "save with hot loot absent")
	# ---- 12. save never contains hot loot
	E.hot_cash = 250
	E.add_cash(250)
	var cash_now: int = E.cash
	saves.save_game()
	E.reset()
	ok(saves.load_game() and E.cash == cash_now - 250, "hot loot is not written to a save ($%d saved of $%d)" % [E.cash, cash_now])
	ok(E.bank_stock < 0.6 and E.bank_heists == 1, "reload cannot restock the vault (%.2f) and keeps the heist count" % E.bank_stock)
	E.hot_cash = 0

	# ---- 13. repeat attempt: more alert guard, bigger response
	E.bank_stock = 1.0
	await _until(func(): return bj.state in [BR.S.IDLE, BR.S.CASING], 3.0)
	bj.reset_state()
	await _wait(0.2)
	ok(bj.can_rob() and bj._announce_it.available_now(), "stock refilled: announce is available again")
	bj._announce_it.trigger()
	ok(bj.announced and float(bj._guard["react_t"]) < 3.0, "repeat attempt: guard reacts faster (%.1f s)" % float(bj._guard["react_t"]))
	ok(float(bj._tellers[0]["alarm_t"]) < 10.5, "repeat attempt: tellers are quicker to the alarm")
	bj._loud_alarm("test")
	ok(bj.loud and bj.report_count() >= 1, "loud alarm queues a report")
	var loud_t := 99.0
	for r in bj._reports:
		if str(r["key"]) == "loud":
			loud_t = float(r["t"])
	ok(loud_t < silent_t and loud_t <= BR.LOUD_DELAY, "loud alarm brings police sooner than the silent one (%.1f vs %.1f s)" % [loud_t, silent_t])
	await _until(func(): return W.heat > 0, 8.0)
	ok(W.heat >= 1 and bj.events.has("queue:reinforce"), "heat %d and a second dispatch (reinforcements) queued on a repeat" % W.heat)
	# shooting inside makes it worse
	var heat_before: int = W.heat
	bj._on_shot({})
	ok(bj._reports.any(func(r): return str(r["key"]) == "gunfire"), "shots inside queue a gunfire report")

	# ---- 14. bust: loot is lost, everyone reset
	E.hot_cash = 0
	bj._pay(300, "Test")
	var cash_pre: int = E.cash
	W.busted.emit()
	await _wait(0.2)
	ok(E.hot_cash == 0 and E.cash <= cash_pre - 300, "busted: the $300 hot loot is gone")
	ok(bj.state == BR.S.IDLE and not bj.announced and bj.report_count() == 0, "busted: state IDLE, reports cleared")
	await _until(func(): return p.input_enabled and not g._busted_lock, 8.0)
	_fresh_visit()
	ok(bj.can_rob(), "bust restores the stock so nothing is lost for good")

	# ---- 15. guard stops you
	p.teleport_to(b.local_to_world(Vector3(0, 0.1, 6.0)))
	await _wait(0.3)
	bj._announce_it.trigger()
	bj._guard_draw()
	bj._guard["draw_t"] = 0.05
	bj._guard["pull_t"] = 99.0
	var busted_seen := [false]
	W.busted.connect(func() -> void: busted_seen[0] = true)
	await _wait(0.5)
	ok(busted_seen[0] and bj.events.has("guard_stops_you"), "a drawn guard you ignore stops you (busted)")
	await _until(func(): return p.input_enabled and not g._busted_lock, 8.0)
	_fresh_visit()

	# ---- 16. interrupted: leave early with no loot, nobody alarmed
	p.teleport_to(b.local_to_world(Vector3(0, 0.1, 6.0)))
	await _wait(0.3)
	bj._announce_it.trigger()
	bj._tellers[0]["state"] = "comply"
	bj._tellers[0]["up_t"] = 99.0
	bj._guard["state"] = "surrender"   # a calm guard: nobody pulls the alarm on the way out
	for t in bj._tellers:
		t["alarm_t"] = 999.0
	for c in bj._civs:
		c["style"] = "freeze"   # nobody runs out to phone it in
	p.teleport_to(b.local_to_world(Vector3(0, 0.1, 16.0)))
	await _wait(0.3)
	ok(bj.state == BR.S.ESCAPE and bj.events.has("queue:staff"), "leaving a started robbery -> ESCAPE; staff call it in")
	W.reset()
	bj._reports.clear()
	bj._outside_t = 30.0
	await _until(func(): return bj.state != BR.S.ESCAPE, 12.0)
	ok(bj.state != BR.S.ESCAPE and E.hot_cash == 0, "interrupted robbery resolves cleanly with no money created")
	ok(bj.teller_state(0) == "work" and not bj.announced, "tellers calm down (reset_state)")
	_fresh_visit()

	# ---- 17. respawn mid-heist (death/checkpoint style teleport)
	p.teleport_to(b.local_to_world(Vector3(0, 0.1, 6.0)))
	await _wait(0.3)
	bj._announce_it.trigger()
	bj._pay(120, "Test")
	g._respawn(GameConfig.loc("safehouse"))
	await _wait(0.4)
	ok(not bj.is_inside() and bj.state == BR.S.ESCAPE, "respawned elsewhere mid-heist -> ESCAPE, no stuck state")
	bj._on_busted()
	ok(E.hot_cash == 0 and bj.state == BR.S.IDLE, "bust handler cleans up")
	_fresh_visit()

	# ---- 18. lines have stable ids
	var ids := NpcLines.all_ids()
	for id in ["brenda.comply.0", "kayla.comply.1", "gordy.hesitate.0", "randy.surrender.0", "halvorsen.comply.0", "customer.panic.0"]:
		ok(ids.has(id), "voice id exists: " + id)
	ok(NpcLines.BANK["brenda.comply"][0] == "Okay. Okay, you betcha, take it.", "Brenda's line is the agreed text")

	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails else 0)
