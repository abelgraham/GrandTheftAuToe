extends SceneTree
## Signals alternate, never show two greens, and traffic waits on red.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var lights: Node = g.get_node("TrafficLights")
	check(lights.junctions.size() >= 3, "signals at %d junctions" % lights.junctions.size())
	var both := false
	var seen := {}
	for i in 260:
		lights._clock = i * 0.1
		var a: int = lights.colour(0)
		var b: int = lights.colour(1)
		both = both or (a != 2 and b != 2)
		seen[[a, b]] = true
	check(not both, "the two directions are never both moving")
	check(seen.size() >= 4, "cycle passes through %d states" % seen.size())
	var c: Vector3 = lights.junctions[0]
	lights._clock = 15.0   # north-south red
	check(lights.colour(0) == 2 and lights.must_stop(c + Vector3(2.5, 0, 10.5), Vector3(0, 0, -1), 6.0), "approaching car stops on red")
	check(not lights.must_stop(c + Vector3(2.5, 0, 3), Vector3(0, 0, -1), 6.0), "a car already in the junction clears it")
	check(not lights.must_stop(c + Vector3(12, 0, 2.5), Vector3(-1, 0, 0), 6.0), "the green direction drives on")
	# a real traffic car held at a red light
	for v in get_nodes_in_group("vehicles"):
		if v.traffic:
			v.global_position = c + Vector3(2.5, 0.1, 24)
			v.rotation = Vector3.ZERO
			v.speed = 0.0
			v.set_path(PackedVector3Array([c + Vector3(2.5, 0, 0), c + Vector3(2.5, 0, -30)]))
			g.player.teleport_to(c + Vector3(20, 0.1, 30))
			for i in 600:
				lights._clock = 15.0
				await physics_frame
			var short: float = v.global_position.z - c.z
			check(short > 6.5 and short < 13.0 and absf(v.speed) < 0.5, "traffic waits at the line (%.1f m short, %.1f m/s)" % [short, v.speed])
			for i in 300:
				lights._clock = 2.0
				await physics_frame
			check(v.global_position.z < c.z + 4.0, "and goes on green (z %.1f)" % (v.global_position.z - c.z))
			break
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
