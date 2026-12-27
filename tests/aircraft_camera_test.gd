extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var p: Node3D = g.player
	var plane: Node3D = get_nodes_in_group("aircraft")[0]
	p.teleport_to(plane.global_position + Vector3(0, 0.2, 3))
	for i in 10:
		await physics_frame
	p.enter_aircraft(plane)
	plane.global_position = Vector3(-300, 60, 0)
	plane.rotation.y = -PI / 2.0
	plane.speed = 46.0
	plane.throttle = 1.0
	for i in 120:   # game time, however fast the headless frames run
		await physics_frame
	var probe: Node = load("res://tests/sample_after.gd").new()
	probe.rig = p.cam_rig
	probe.target = plane
	g.add_child(probe)
	for i in 240:
		await process_frame
	var lo: float = probe.lo
	var hi: float = probe.hi
	check(hi - lo < 0.6, "at top speed the camera holds its distance (%.2f to %.2f m)" % [lo, hi])
	check(plane.get_node_or_null(".") != null and plane._motor.playing and plane._motor.volume_db > -12.0, "the engine is running and audible")
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
