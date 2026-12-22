extends SceneTree
## Past Due's lookout step, played for real: walk up, press F, Oz lures Rick away, grab the envelope.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cfg: Script = load("res://scripts/core/game_config.gd")
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 40:
		await physics_frame
	var missions: Node = root.get_node("Missions")
	var p: Node3D = g.get("player")
	var dog: Node3D = g.get("dog")
	g.call("start_job")
	await create_timer(0.3).timeout
	var t0 := 0.0
	while t0 < 45.0 and missions.current_step_id() != "distract":
		match missions.current_step_id():
			"move": missions.notify("moved")
			"look": missions.notify("looked")
			"oz": missions.notify("oz_called")
			"door": missions.notify("interact:station_door")
			"travel": p.call("teleport_to", (cfg.loc("pawn_approach") as Vector3) + Vector3(0, 0.1, 0))
		await create_timer(0.5).timeout
		t0 += 0.5
	check(missions.current_step_id() == "distract", "at the lookout step (%s)" % missions.current_step_id())
	var spot: Vector3 = cfg.loc("pawn_approach")
	p.call("teleport_to", spot + Vector3(0, 0.1, 0))
	dog.global_position = spot + Vector3(1.0, 0, 0)
	for i in 30:
		await physics_frame
	var rick: Node3D = g.get("lookout")
	var from := rick.global_position
	dog.call("distract_nearest")
	check(dog.get("_task_target") == rick, "Oz goes for the lookout (%s)" % [dog.get("_task_target")])
	var t := 0.0
	while t < 20.0 and missions.current_step_id() == "distract":
		await create_timer(0.25).timeout
		t += 0.25
	print("     rick ", from.snappedf(0.1), " -> ", rick.global_position.snappedf(0.1), " oz ", dog.global_position.snappedf(0.1), " after ", t, " s")
	check(missions.current_step_id() == "grab", "Rick is distracted (%s)" % missions.current_step_id())
	t = 0.0
	while t < 12.0 and not g.call("_envelope_ready"):
		await create_timer(0.25).timeout
		t += 0.25
	print("     rick now ", rick.global_position.snappedf(0.1), " distracted=", rick.call("is_distracted"))
	check(g.call("_envelope_ready"), "Rick is far enough for the envelope")
	p.call("teleport_to", (cfg.loc("envelope") as Vector3) + Vector3(0, 0.1, -1.0))
	for i in 20:
		await physics_frame
	check(String(p.get("prompt")).contains("envelope"), "envelope prompt: '%s'" % p.get("prompt"))
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
