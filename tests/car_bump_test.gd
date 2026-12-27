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
	for i in 20:
		await physics_frame
	var at := Vector3(-30, 0.05, -3)
	var hitter: Node3D = g._make_car(at, PI / 2.0, Color.RED, "Hitter")   # faces -X
	var parked: Node3D = g._make_car(at + Vector3(-9, 0, 0.6), PI / 2.0, Color.BLUE, "Parked")
	for i in 90:
		await physics_frame
	var was := parked.global_position
	var yaw := parked.rotation.y
	hitter.set_path(PackedVector3Array())
	for i in 90:
		if i < 40:
			hitter.speed = 14.0
		await physics_frame
	var moved := parked.global_position.distance_to(was)
	check(moved > 2.0, "the parked car is pushed (%.1f m)" % moved)
	check(absf(angle_difference(yaw, parked.rotation.y)) > 0.02, "an off-centre hit turns it")
	check(hitter.global_position.x < at.x - 5.0, "and the hitting car keeps going (%.1f m)" % (at.x - hitter.global_position.x))
	for i in 240:
		await physics_frame
	check(not parked.shoved(), "both come to rest")
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
