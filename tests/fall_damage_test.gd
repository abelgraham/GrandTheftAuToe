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
	var drop := func(h: float) -> float:
		p.tumble.health = 100.0
		p.teleport_to(Vector3(-30, h, -6.5))
		for i in 200:
			await physics_frame
		return 100.0 - p.tumble.health
	check(await drop.call(1.5) < 1.0, "a hop off a step is free")
	var mid: float = await drop.call(8.0)
	check(mid > 5.0, "a two-storey drop hurts (%.0f)" % mid)
	var high: float = await drop.call(14.0)
	check(high > mid + 10.0, "higher hurts more (%.0f)" % high)
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
