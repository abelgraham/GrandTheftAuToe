extends SceneTree
## US driving conventions: left-hand driver seat, left-door entry/exit, traffic keeps
## to the right lane (including after turns), and player steering stays free.
##   godot --headless --fixed-fps 60 --path . -s tests/driving_test.gd

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GameConfig.start_mode = "new"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	_lane_path_unit()
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	_layout_and_doors(g)
	await _traffic_lanes(g)
	await _free_steering(g)
	print("RESULT: %d failure(s)" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	quit(1 if fails > 0 else 0)


func _lane_path_unit() -> void:
	# straight north (-Z): right-hand lane is +X
	var north := RoadGraph.lane_path(PackedVector3Array([Vector3(0, 0, 40), Vector3(0, 0, 0), Vector3(0, 0, -40)]))
	check(north[1].x > 2.0, "northbound traffic uses the east (right) lane")
	var south := RoadGraph.lane_path(PackedVector3Array([Vector3(0, 0, -40), Vector3(0, 0, 40)]))
	check(south[0].x < -2.0 and south[1].x < -2.0, "southbound traffic uses the west (right) lane")
	var east := RoadGraph.lane_path(PackedVector3Array([Vector3(-40, 0, 0), Vector3(40, 0, 0)]))
	check(east[0].z > 2.0, "eastbound traffic uses the south (right) lane")
	# right turn: north then east. The corner point must already sit in the new lane
	var rt := RoadGraph.lane_path(PackedVector3Array([Vector3(0, 0, 40), Vector3(0, 0, 0), Vector3(40, 0, 0)]))
	check(rt[0].x > 2.0 and rt[2].z > 2.0 and rt[1].x > 2.0 and rt[1].z > 2.0, "right turn keeps both lanes right-hand")
	var lt := RoadGraph.lane_path(PackedVector3Array([Vector3(0, 0, 40), Vector3(0, 0, 0), Vector3(-40, 0, 0)]))
	check(lt[0].x > 2.0 and lt[lt.size() - 1].z < -2.0, "left turn ends in the westbound (north) lane")


func _layout_and_doors(g: Node) -> void:
	var car = g.mission_car
	check(car.driver_seat.position.x < -0.3 and car.passenger_seat.position.x > 0.3, "driver seat left, passenger seat right")
	check(car.wheel != null and car.wheel.position.x < -0.3, "steering wheel in front of the left seat")
	var p = g.player
	p.teleport_to(car.global_position + Vector3(0, 0, 8))
	p.enter_vehicle(car)
	check(p.model.get_parent() == car.driver_seat and p.model.visible, "driver visible in the left seat")
	p.exit_vehicle()
	var l = car.to_local(p.global_position)
	check(l.x < -1.2, "exit via left door (local x %.2f)" % l.x)
	check(p.model.get_parent() == p and p.model.scale.is_equal_approx(Vector3.ONE), "model restored after exit")
	# entry prefers the left door: same distance, right side is rejected
	var edge := 0.98 + 1.1
	p.global_position = car.to_global(Vector3(-edge, 0, 0))
	check(p._nearest_vehicle() == car, "enter from the left door")
	p.global_position = car.to_global(Vector3(edge, 0, 0))
	check(p._nearest_vehicle() != car, "right door is less preferred than left")
	p.global_position = car.to_global(Vector3(0.98 + 0.4, 0, 0))
	check(p._nearest_vehicle() == car, "right door still works when close")


func _lane_ok(heading: Vector3, pos: Vector3) -> int:
	# returns 1 correct, 0 wrong, -1 not on a straight stretch of a lane road
	for x: float in WorldBuilder.X_LINES:
		if absf(pos.x - x) < 4.8 and not _near(pos.z, WorldBuilder.Z_LINES, 9.0) and absf(heading.z) > 0.9:
			return 1 if (pos.x - x) * -heading.z > 0.0 else 0
	for z: float in WorldBuilder.Z_LINES:
		if absf(pos.z - z) < 4.8 and not _near(pos.x, WorldBuilder.X_LINES, 9.0) and absf(heading.x) > 0.9:
			return 1 if (pos.z - z) * heading.x > 0.0 else 0
	return -1


func _near(v: float, lines: Array, d: float) -> bool:
	for l: float in lines:
		if absf(v - l) < d:
			return true
	return false


func _traffic_lanes(g: Node) -> void:
	var cars: Array = []
	for n in g.get_tree().get_nodes_in_group("vehicles"):
		if n.get("traffic"):
			cars.append(n)
	check(cars.size() >= 4, "traffic present (%d cars)" % cars.size())
	g.player.teleport_to(Vector3(0, 0.1, 0))
	var good := 0
	var bad := 0
	var dirs := {}
	var last_head := {}
	var turns := 0
	for f in 60 * 90:
		await physics_frame
		if f % 6 != 0:
			continue
		for c in cars:
			if c.speed < 3.0:
				continue
			var h = -c.global_transform.basis.z
			h.y = 0.0
			h = h.normalized()
			var key = c.get_instance_id()
			if last_head.has(key) and (last_head[key] as Vector3).dot(h) < 0.5:
				turns += 1
			last_head[key] = h
			var r := _lane_ok(h, c.global_position)
			if r == 1:
				good += 1
				dirs[Vector2(roundf(h.x), roundf(h.z))] = true
			elif r == 0:
				bad += 1
				print("wrong lane at ", c.global_position, " heading ", h, " speed ", c.speed)
	print("lane samples good=%d bad=%d dirs=%d" % [good, bad, dirs.size()])
	check(good > 300, "enough lane samples collected")
	check(bad <= good * 0.02, "traffic keeps right (%d wrong of %d)" % [bad, good + bad])
	check(dirs.size() >= 3, "lanes verified in %d travel directions" % dirs.size())


func _free_steering(g: Node) -> void:
	var v = g.mission_car
	var p = g.player
	for n in g.get_tree().get_nodes_in_group("vehicles"):
		if n != v:  # clear parked cars and traffic out of the test lane
			n.process_mode = Node.PROCESS_MODE_DISABLED
			n.position = Vector3(500, 0, 500)
	v.global_transform = Transform3D(Basis.IDENTITY, Vector3(2.5, 0.1, 40))  # northbound right lane
	v.speed = 0.0
	p.teleport_to(v.global_position + Vector3(0, 0, 6))
	p.enter_vehicle(v)
	Input.action_press("move_forward")
	for i in 150:
		await physics_frame
	var min_x = v.global_position.x
	Input.action_press("move_left")
	for i in 90:
		await physics_frame
		min_x = minf(min_x, v.global_position.x)
	Input.action_release("move_left")
	check(min_x < -0.5, "player can steer across the centre line (min x %.1f)" % min_x)
	var yaw0 = v.rotation.y
	Input.action_press("move_right")
	for i in 40:
		await physics_frame
	Input.action_release("move_right")
	Input.action_release("move_forward")
	check(v.rotation.y < yaw0 - 0.1, "player can steer right as well (yaw %.2f -> %.2f)" % [yaw0, v.rotation.y])
	p.exit_vehicle()
	v.reset_home()
