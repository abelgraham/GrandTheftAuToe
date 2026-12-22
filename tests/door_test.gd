extends SceneTree
## Doors hang in Stoney's and in walk-in rooms, swing open when Aaron walks through, and close behind him.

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
	var p: Node3D = g.get("player")
	var bar: Node3D = g.get("world").get_extra("stoneys")
	var doors := bar.find_children("SwingDoor*", "Node3D", true, false)
	check(doors.size() == 2 and doors[0].style == "glass", "Stoney's has a pair of glass doors (%d)" % doors.size())
	var home: Node3D = g.get("world").get_extra("aaron_home")
	var hd := home.find_children("SwingDoor*", "Node3D", true, false)
	check(not hd.is_empty() and hd[0].style == "wood", "Aaron's house has a wooden door")
	var d: float = bar.size.y * 0.5
	var cam := Camera3D.new()
	g.add_child(cam)
	cam.global_position = bar.to_global(Vector3(0, 3, d + 6))
	cam.make_current()
	var peak := 0.0
	for i in 60:
		p.global_position = bar.to_global(Vector3(0.3, 0.05, d + 1.2 - i * 0.04))
		await physics_frame
		for door in doors:
			peak = maxf(peak, absf(door.angle))
	check(peak > 0.8, "doors swing open for Aaron (%.2f rad)" % peak)
	p.global_position = bar.to_global(Vector3(0, 0.05, d - 5.0))
	for i in 360:
		await physics_frame
	var rest := 0.0
	for door in doors:
		rest = maxf(rest, absf(door.angle))
	check(rest < 0.06, "doors swing shut and settle (%.3f)" % rest)
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
