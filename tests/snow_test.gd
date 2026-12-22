extends SceneTree
## Snow piles exist, flatten when Aaron walks through, and Oz pushes a door.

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
	var piles: Node = g.get("world").get_node("SnowPiles")
	var item: Dictionary = {}
	var count := 0
	for key in piles._chunks:
		count += piles._chunks[key].size()
		if item.is_empty():
			item = piles._chunks[key][0]
	check(count > 20, "snow piles placed (%d)" % count)
	var at: Vector3 = (item["t"] as Transform3D).origin
	for i in 20:
		p.global_position = Vector3(at.x, 0.05, at.z)
		await physics_frame
	check(float(item["squash"]) < 0.3, "walking through flattens it (%.2f)" % item["squash"])
	var bar: Node3D = g.get("world").get_extra("stoneys")
	var doors := bar.find_children("SwingDoor*", "Node3D", true, false)
	var oz: Node3D = g.get("dog")
	var cam := Camera3D.new()
	g.add_child(cam)
	var d: float = bar.size.y * 0.5
	cam.global_position = bar.to_global(Vector3(0, 3, d + 6))
	cam.make_current()
	p.global_position = bar.to_global(Vector3(8, 0.05, d + 8))
	oz.set_physics_process(false)
	var peak := 0.0
	for i in 60:
		oz.global_position = bar.to_global(Vector3(0.4, 0.05, d + 1.2 - i * 0.04))
		await physics_frame
		for door in doors:
			peak = maxf(peak, absf(door.angle))
	check(peak > 0.6, "Oz pushes the door open (%.2f rad)" % peak)
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
