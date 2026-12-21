extends SceneTree
## Walks the whole "Past Due" mission headless using the real game systems.
##   godot --headless --path . -s tests/mission_test.gd

var fails := 0
var M: Node
var W: Node
var E: Node


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func wait_step(id: String, timeout := 25.0) -> bool:
	var t := 0.0
	while M.current_step_id() != id and t < timeout:
		await create_timer(0.2).timeout
		t += 0.2
	return M.current_step_id() == id


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	M = root.get_node("Missions")
	W = root.get_node("Wanted")
	E = root.get_node("Economy")
	GameConfig.start_mode = "new"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	check(not M.is_active(), "a new game starts free: Johnny's errand is optional")
	g.start_job()
	check(await wait_step("move"), "intro dialogue -> move")
	g.player.teleport_to(GameConfig.loc("start") + Vector3(12, 0, 0))
	g.player.global_position += Vector3(12, 0, 0)
	M.notify("moved") if M.current_step_id() == "move" else null
	check(await wait_step("look", 5), "move -> look")
	M.notify("looked")
	check(await wait_step("oz", 5), "look -> oz")
	g.dog.call_to_player()
	check(await wait_step("door", 5), "oz called -> door")
	trig(g, "station_door")
	check(await wait_step("travel", 5), "door -> travel")
	g.player.teleport_to(GameConfig.loc("pawn_approach"))
	check(await wait_step("distract", 8), "reached pawn shop -> distract")
	g.dog.distract_nearest()
	var t := 0.0
	while not g.lookout.is_distracted() and t < 10.0:
		await create_timer(0.2).timeout
		t += 0.2
	check(g.lookout.is_distracted(), "Oz distracted the lookout")
	check(await wait_step("grab", 8), "distract -> grab")
	g.player.teleport_to(GameConfig.loc("envelope") + Vector3(1, 0, 1))
	await create_timer(0.5).timeout
	var cash0 = E.cash
	trig(g, "envelope")
	check(await wait_step("escape", 5), "grab -> escape")
	check(E.cash == cash0 + GameConfig.ENVELOPE_CASH, "envelope cash added")
	await create_timer(3.0).timeout
	check(W.heat > 0, "robbery produced heat")
	# arrest mid-escape rolls back to the distract checkpoint
	W.emit_signal("busted")
	await create_timer(3.5).timeout
	check(M.current_step_id() == "distract", "arrest rolls back to checkpoint: " + M.current_step_id())
	check(E.cash < cash0 + GameConfig.ENVELOPE_CASH, "envelope cash rolled back / fined")
	check(W.heat == 0, "heat cleared after arrest")
	# redo the grab and deliver
	g.dog.distract_nearest()
	await wait_step("grab", 15)
	g.player.teleport_to(GameConfig.loc("envelope") + Vector3(1, 0, 1))
	trig(g, "envelope")
	await wait_step("escape", 5)
	W.reset()
	check(await wait_step("deliver", 10), "heat cleared -> deliver")
	E.add_cash(0)
	g.player.teleport_to(GameConfig.loc("johnny_door"))
	var fund0 = E.fund
	trig(g, "johnny_door")
	check(E.fund == fund0 + GameConfig.PAYMENT_DUE, "Johnny paid $%d" % GameConfig.PAYMENT_DUE)
	var w := 0.0
	while not M.completed.has("past_due") and w < 40.0:
		await create_timer(0.5).timeout
		w += 0.5
	check(M.completed.has("past_due"), "mission completed")
	print("RESULT: %d failure(s)" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	quit(1 if fails > 0 else 0)


func trig(g: Node, id: String) -> void:
	for it in g.actors.get_children():
		if it.has_method("trigger") and it.get("id") == id:
			it.call("trigger")
