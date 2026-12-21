extends SceneTree
## Headless ragdoll check: builds a ped on a floor, launches the ragdoll, asserts it falls, settles, stays above
## ground, never explodes, and that finish() restores every pivot to its original parent and transform.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	current_scene = root
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	cs.shape = box
	cs.position.y = -0.5
	floor_body.add_child(cs)
	root.add_child(floor_body)
	var model: Node3D = CharacterBuilder.build_person(Color(0.3, 0.4, 0.6), Color(0.2, 0.2, 0.3), Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 7, "ped")
	check(model != null, "model built")
	root.add_child(model)
	var parts: Dictionary = model.get_meta("parts")
	var before := {}
	for k in parts:
		before[k] = [(parts[k] as Node3D).get_parent(), (parts[k] as Node3D).transform]
	var r := Ragdoll.start(model, Vector3(0, 2, -6), Vector3(0, 0, 1))
	check(r != null, "ragdoll started")
	var peak := 0.0
	var low := 9.0
	for i in 420:
		await physics_frame
		peak = maxf(peak, r.speed())
		for k in r.bodies:
			low = minf(low, (r.bodies[k] as RigidBody3D).global_position.y)
		if r.settled():
			break
	check(peak <= Ragdoll.MAX_SPEED + 0.5, "speed stays clamped (peak %.1f)" % peak)
	check(low > -0.1, "never sinks through the floor (lowest %.2f)" % low)
	check(r.settled(), "settles within 7 s (speed %.2f)" % r.speed())
	check(r.torso_position().y < 0.6, "torso lies low (y %.2f)" % r.torso_position().y)
	var d := 0.0
	for k in r.bodies:
		d = maxf(d, (r.bodies[k] as RigidBody3D).global_position.distance_to(r.torso_position()))
	check(d < 1.6, "limbs stay connected (max distance %.2f)" % d)
	r.finish()
	await process_frame
	var ok := true
	for k in before:
		var piv: Node3D = parts[k]
		if piv.get_parent() != before[k][0] or not piv.transform.is_equal_approx(before[k][1]):
			ok = false
			print("  not restored: ", k)
	check(ok, "pivots restored to original parents and transforms")
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
