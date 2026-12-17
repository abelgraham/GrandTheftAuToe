extends SceneTree
## Doris's conversation and pie favor: chat, weight remark, refusal, acceptance, the bagged pie,
## delivery (reward, friendly greeting) and the eat-it failure (anger, no repeat favors).
##   godot --headless --path . -s tests/favors_test.gd
var fails := 0
var g: Node
var M: Node
var EC: Node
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


func _enter_diner() -> void:
	var b: Dictionary = GameConfig.BUILDINGS["diner"]
	g.player.teleport_to((b["door"] as Vector3) + Vector3(0, 0.1, 0))
	await create_timer(0.5).timeout
	await _tap("interact")
	await _until(func(): return g.interior_id == "diner", 5.0)
	await create_timer(0.4).timeout


func _run() -> void:
	M = root.get_node("Missions")
	EC = root.get_node("Economy")
	SM = root.get_node("SaveManager")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	M.abort()
	M.completed["past_due"] = true
	var p: Node = g.player
	var f: Node = g.favors
	var menu: Node = f.menu
	var doris_pos: Vector3 = g.doris.global_position
	print("--- talking")
	p.teleport_to(doris_pos + Vector3(1.5, 0.1, 0))
	await create_timer(0.8).timeout
	check(p.prompt.contains("Talk to Doris"), "prompt '%s'" % p.prompt)
	await _tap("interact")
	check(menu.visible and not p.input_enabled and menu.option_count() == 3, "conversation opens with three choices; Aaron is held still")
	menu.press(0)
	check(menu.visible, "chat shows a line")
	menu.press(1)   # goodbye from chat
	check(not menu.visible and p.input_enabled, "goodbye closes the box and frees Aaron")
	SM.weight = 0.5
	f.talk()
	check("well-fed" in menu._text.text, "Doris remarks on Aaron's weight (%s)" % menu._text.text.left(40))
	menu.close_menu()
	SM.weight = 0.0
	print("--- refusing")
	f.talk()
	menu.press(1)   # need anything?
	check("slice of sour cream raisin" in menu._text.text and menu.option_count() == 2, "she asks for a pie")
	menu.press(1)   # no thanks
	check(f.refused == 1 and not M.is_active(), "refusal is remembered and nothing starts")
	menu.close_menu()
	print("--- accepting and delivering")
	EC.cash = 50
	f.talk()
	check("Changed your mind" in menu._text.text, "greeting acknowledges the refusal")
	menu.press(1)
	menu.press(0)   # sure
	check(M.is_active() and M.active["id"] == "favor_doris_pie" and not menu.visible, "favor starts")
	await _enter_diner()
	check(M.current_step_id() == "pie_buy", "entering the Hotdish Hut advances (step %s)" % M.current_step_id())
	g.open_shop("diner")
	var cash0: int = EC.cash
	g.shop_menu._buttons["pie"].pressed.emit()
	check(f.carrying_pie and EC.cash == cash0 - 5 and SM.weight == 0.0, "pie is paid for, bagged, not eaten")
	check(M.current_step_id() == "pie_deliver", "next: take it to Doris")
	g._exit_now()
	p.input_enabled = true
	p.teleport_to(doris_pos + Vector3(1.5, 0.1, 0))
	await _until(func(): return not M.is_active(), 5.0)
	check(not M.is_active() and EC.cash == cash0 - 5 + 35 and f.favor_done, "delivered: +$35 (cash %d), Doris is friendly" % EC.cash)
	f.talk()
	check("My hero" in menu._text.text, "friendly greeting")
	menu.press(1)
	check("done plenty" in menu._text.text, "no second favor once done")
	menu.close_menu()
	print("--- eating the pie fails the favor")
	f.favor_done = false
	f.refused = 0
	EC.cash = 50
	M.start(MissionData_make("doris_pie"))
	await _enter_diner()
	g.open_shop("diner")
	g.shop_menu._buttons["pie"].pressed.emit()
	check(f.carrying_pie, "pie bagged again")
	g.open_shop("diner")
	var c1: int = EC.cash
	g.shop_menu._buttons["hotdish"].pressed.emit()
	check(not M.is_active() and f.angry and not f.carrying_pie, "ordering food while carrying the pie ruins the favor")
	await _until(func(): return p.input_enabled, 8.0)
	g._exit_now()
	p.input_enabled = true
	f.talk()
	check("know what you did" in menu._text.text, "Doris is angry")
	menu.press(1)
	check("Not after the pie incident" in menu._text.text, "no more favors this session")
	menu.close_menu()
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


func MissionData_make(kind: String) -> Dictionary:
	return load("res://scripts/core/mission_data.gd").make_favor("doris_" + "pie" if kind == "doris_pie" else kind)
