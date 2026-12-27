extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _fly(a: Node, frames: int, gas: float, turn: float, lift: float) -> void:
	for i in frames:
		a.drive(1.0 / 60.0, gas, turn, lift)
		await physics_frame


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
	var w: Node = root.get_node("Wanted")
	for i in 420:   # loiter on the apron: the warning, then the report
		await physics_frame
	check(w.heat >= 2, "loitering on the airfield brings stars (%d)" % w.heat)
	w.reset()
	g.dog.place_near(plane.global_position + Vector3(2, 0.2, 2))
	p.enter_aircraft(plane)
	for i in 120:
		await physics_frame
	check(w.heat >= 3, "taking the plane is worse (%d)" % w.heat)
	check(g.dog.get_parent() == plane, "Oz is aboard")
	w.reset()
	w.enabled = false
	plane.set_physics_process(false)
	# cruise, then bank: it turns, and level flight holds height
	plane.global_position = Vector3(-200, 60, 0)
	plane.speed = 34.0
	plane.throttle = 0.8
	var heading: float = plane.rotation.y
	await _fly(plane, 120, 0.0, 1.0, 0.0)
	check(absf(angle_difference(heading, plane.rotation.y)) > 0.6 and plane.roll > 0.5, "banking turns the plane (roll %.2f)" % plane.roll)
	# pull the power and hold the nose up: it stalls and drops
	plane.speed = 14.0
	plane.throttle = 0.0
	var y: float = plane.global_position.y
	await _fly(plane, 90, 0.0, 0.0, 1.0)
	check(plane.global_position.y < y - 5.0 and plane.attitude < 0.0, "a stall drops the nose and the plane (%.1f to %.1f)" % [y, plane.global_position.y])
	# a gentle landing hurts nothing
	plane.global_position = Vector3(320, 16, 40)
	plane.rotation.y = -PI / 2.0
	plane.speed = 24.0
	plane.roll = 0.0
	plane.attitude = 0.0
	plane.climb = 0.0
	plane.throttle = 0.35
	await _fly(plane, 420, 0.0, 0.0, -1.0)
	check(not plane.airborne() and not plane.wrecked and plane.hp == 100.0, "an easy approach lands clean (hp %.0f y %.1f)" % [plane.hp, plane.global_position.y])
	# nose into the ground flat out
	plane.global_position = Vector3(-200, 40, 0)
	plane.speed = 45.0
	plane.throttle = 1.0
	await _fly(plane, 420, 1.0, 0.0, -1.0)
	for i in 30:
		await physics_frame
	check(plane.wrecked, "a dive into the ground wrecks it (hp %.0f y %.1f)" % [plane.hp, plane.global_position.y])
	check(p.flying == null and plane.pilot == null, "Aaron is out of the wreck")
	check(p.tumble.health < 100.0, "and hurt (%.0f)" % p.tumble.health)
	check(g.dog.get_parent() != plane, "Oz got out too")
	plane.repair()
	await physics_frame
	check(not plane.wrecked and plane.hp == 100.0 and plane.global_position.distance_to(Vector3(330, 0.1, 40)) < 2.0, "the wreck is hauled home whole")
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
