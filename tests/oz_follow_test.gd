extends SceneTree
## Oz keeps up like a dog: over what Aaron vaults, round what Aaron walks round, never snapping about,
## and down from the sky on his own canopy.
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


func _block(g: Node, pos: Vector3, size: Vector3) -> Node:
	var b := StaticBody3D.new()
	b.position = pos + Vector3(0, size.y * 0.5, 0)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	g.add_child(b)
	return b


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	await _wait(40)
	var p: Node3D = g.player
	var dog: Node3D = g.dog
	var at := Vector3(-240, 0.05, -60)
	# a long fence between them: the only way is over
	p.teleport_to(at + Vector3(0, 0, -8))
	dog.place_near(at + Vector3(-1.2, 0, -1.2))
	var fence := _block(g, at + Vector3(0, 0, -4), Vector3(60, 1.0, 0.3))
	var top := 0.0
	var jump := 0.0
	var last := dog.global_position
	for i in 420:
		await physics_frame
		top = maxf(top, dog.global_position.y)
		jump = maxf(jump, dog.global_position.distance_to(last))
		last = dog.global_position
	check(dog.global_position.z < at.z - 4.3 and top > 0.8, "Oz scrambles over the fence (z %.1f, highest %.1f)" % [dog.global_position.z - at.z, top])
	check(jump < 0.6, "without ever snapping (largest step %.2f m)" % jump)
	fence.free()
	# the jump: aboard the helicopter, out at height, both under canopies
	var heli: Node3D = get_nodes_in_group("aircraft")[1]
	p.teleport_to(heli.global_position + Vector3(-3, 0.2, 0))
	dog.place_near(p.global_position)
	await _wait(20)
	p.enter_aircraft(heli)
	await _wait(100)
	check(dog.get_parent() == heli and dog.position.distance_to(Vector3(0.78, 1.1, -0.7)) < 0.1, "he runs over and hops into the seat")
	heli.global_position.y = 60.0
	await _wait(2)
	p.leave_aircraft()
	await _wait(120)
	check(dog.mode == dog.Mode.CHUTE and dog._chute != null and dog._goggles != null, "he follows Aaron out with his own canopy and goggles")
	check(dog.get_parent() != p and dog.global_position.distance_to(p.global_position) > 1.0, "flying his own line, not strapped to Aaron")
	var mine := -1
	var his := -1
	for i in 2400:
		await physics_frame
		if mine < 0 and p.is_on_floor():
			mine = i
		if his < 0 and dog._land_t >= 0.0:
			his = i
		if mine >= 0 and his >= 0:
			break
	check(mine >= 0 and his > mine and his - mine < 300, "he lands a moment after Aaron (%d, %d)" % [mine, his])
	await _wait(400)
	check(dog.mode == dog.Mode.FOLLOW and dog._chute == null and dog._goggles == null, "then stows the lot and follows again")
	check(dog.global_position.distance_to(p.global_position) < 4.5, "having trotted over (%.1f m)" % dog.global_position.distance_to(p.global_position))
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
