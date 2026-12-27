extends SceneTree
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
	b.collision_layer = 1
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
	await _wait(30)
	var p: Node3D = g.player
	var at := Vector3(-240, 0.05, -60)   # open snow
	var try := func(size: Vector3) -> Vector3:
		var b: Node = _block(g, Vector3(at.x, 0, at.z - 1.0 - size.z * 0.5), size)
		p.teleport_to(at)
		p.cam_rig.yaw = 0.0
		p.model.rotation.y = 0.0
		await _wait(20)
		Input.action_press("jump")
		await _wait(2)
		Input.action_release("jump")
		await _wait(90)
		var end: Vector3 = p.global_position
		b.free()
		return end
	var over: Vector3 = await try.call(Vector3(4, 1.0, 0.3))
	check(over.z < at.z - 1.4 and over.y < 0.3, "a waist-high fence is vaulted (%s)" % over.snapped(Vector3.ONE * 0.1))
	var up: Vector3 = await try.call(Vector3(4, 1.5, 4.0))
	check(up.y > 1.4 and up.z < at.z - 1.0, "a chest-high block is climbed (%s)" % up.snapped(Vector3.ONE * 0.1))
	var wall: Vector3 = await try.call(Vector3(4, 4.0, 0.3))
	check(wall.z > at.z - 1.0 and wall.y < 0.3, "a tall wall is still a wall (%s)" % wall.snapped(Vector3.ONE * 0.1))
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
