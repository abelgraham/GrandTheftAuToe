extends SceneTree
## The edge of the map: up high the plane banks itself back, on the ground it can still turn round.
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
	var plane: Aircraft = get_nodes_in_group("aircraft")[0]
	root.get_node("Wanted").enabled = false
	p.teleport_to(plane.global_position + Vector3(0, 0.2, 3))
	p.enter_aircraft(plane)
	plane.set_physics_process(false)
	plane.global_position = Vector3(420, 30, 400)
	plane.rotation.y = -PI / 2.0
	plane.speed = 34.0
	plane.throttle = 0.8
	var pinned := 0
	for i in 900:
		plane.drive(1.0 / 60.0, 0.0, 0.0, 0.0)
		await physics_frame
		if plane.global_position.x > 539.5:
			pinned += 1
	var back := -plane.global_basis.z.x
	check(pinned < 180 and back < 0.0 and plane.global_position.x < 500.0, "flown at the edge, it comes round (pinned %d frames, now x %.0f)" % [pinned, plane.global_position.x])
	plane.global_position = Vector3(535, 0.05, 40)
	plane.rotation.y = -PI / 2.0
	plane.speed = 12.0
	plane.climb = 0.0
	plane.attitude = 0.0
	plane.roll = 0.0
	plane.throttle = 0.35
	for i in 500:
		plane.drive(1.0 / 60.0, 0.0, 1.0 if i > 90 and i < 300 else 0.0, 0.0)
		await physics_frame
	check(plane.global_position.x < 535.0 and -plane.global_basis.z.x < 0.0, "rolled into the edge, it turns round and drives off (x %.0f)" % plane.global_position.x)
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
