extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	await _frames(20)
	var craft := get_nodes_in_group("aircraft")
	check(craft.size() == 4, "four aircraft are parked (%d)" % craft.size())
	var plane: Node3D = craft[0]
	var heli: Node3D = craft[1]
	await _frames(30)
	check(absf(plane.global_position.y) < 0.4 and not plane.airborne(), "the plane sits on its wheels")
	g.player.teleport_to(plane.global_position + Vector3(0, 0.2, 3.0))
	await _frames(5)
	g.player.enter_aircraft(plane)
	plane.set_physics_process(false)   # the test holds the controls
	for i in 420:   # full throttle down the runway, pulling up
		plane.drive(1.0 / 60.0, 1.0, 0.0, 1.0)
		await physics_frame
	check(plane.global_position.y > 10.0, "the plane takes off (y=%.1f x=%.0f)" % [plane.global_position.y, plane.global_position.x])
	check(g.player.global_position.distance_to(plane.global_position) < 4.0, "Aaron rides along")
	g.player.leave_aircraft()
	var high: float = g.player.global_position.y
	await _frames(240)
	check(g.player.global_position.y < high - 8.0, "the parachute brings Aaron down (%.1f to %.1f)" % [high, g.player.global_position.y])
	g.player.teleport_to(heli.global_position + Vector3(3.0, 0.2, 0))
	await _frames(5)
	g.player.enter_aircraft(heli)
	heli.set_physics_process(false)
	for i in 150:
		heli.drive(1.0 / 60.0, 0.0, 0.0, 1.0)
		await physics_frame
	check(heli.global_position.y > 8.0, "the helicopter lifts straight up (y=%.1f)" % heli.global_position.y)
	g.player.leave_aircraft()

	# the drive from Sauk Rapids to Minneapolis is open ground all the way
	var space: PhysicsDirectSpaceState3D = g.player.get_world_3d().direct_space_state
	var blocked := ""
	var at := Vector3(186, 1.0, 40)
	g.get_tree().call_group("metro_traffic", "set_physics_process", false)
	var row: float = SouthMetro.ROWS[0]
	var route: Array[Vector3] = []
	for p: Vector2 in SouthMetro.highway():
		route.append(Vector3(p.x, 1.0, p.y))
	route.append_array([Vector3(280, 1.0, 520), Vector3(280, 1.0, 690)])
	for next: Vector3 in route:
		var q := PhysicsRayQueryParameters3D.create(at, next, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and not (hit["collider"] is CharacterBody3D):
			var col: Node3D = hit["collider"]
			blocked = "%s hits centre %s shape %s at %s" % [at, col.global_position, col.get_child(0).shape.get("size"), hit["position"]]
			break
		at = next
	check(blocked == "", "the road to Minneapolis and MSP is clear " + blocked)
	var east := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(200, 1.0, 0), Vector3(300, 1.0, 0), 1))
	check(east.is_empty(), "the road to Sky Central is clear %s" % str(east.get("position", "")))
	# the old pine at (186, 1, 89.7) and anything like it: the whole width of US 10 is clear, bends and all
	var line := SouthMetro.highway()
	for off: float in [-4.0, -2.0, 2.0, 4.0]:
		var what := ""
		var d := 0.0
		while d < 300.0 and what == "":
			var a: Array = preload("res://scripts/world/metro_kit.gd").at_length(line, d)
			var b: Array = preload("res://scripts/world/metro_kit.gd").at_length(line, d + 6.0)
			var pa: Vector2 = (a[0] as Vector2) + Vector2(-(a[1] as Vector2).y, (a[1] as Vector2).x) * off
			var pb: Vector2 = (b[0] as Vector2) + Vector2(-(b[1] as Vector2).y, (b[1] as Vector2).x) * off
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(pa.x, 1.0, pa.y), Vector3(pb.x, 1.0, pb.y), 1))
			if not hit.is_empty() and not hit["collider"] is AnimatableBody3D:
				what = str(hit["position"])
			d += 6.0
		check(what == "", "US 10 lane %d is clear round the bends %s" % [int(off), what])
	var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(186, 3, 200), Vector3(186, -3, 200), 1))
	check(not under.is_empty(), "there is ground under the highway")

	var cash: int = root.get_node("Economy").cash
	var story: Node = g.find_children("*", "", false, false).filter(func(n: Node) -> bool: return n.has_method("look"))[0]
	for id in ["fraud_daycare", "fraud_daycare", "fraud_care", "fraud_clinic", "fraud_clinic"]:
		story.look(id)
	check(root.get_node("Economy").cash == cash + 150, "the Reimbursables story pays once, after all three doors")
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
