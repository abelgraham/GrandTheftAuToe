extends SceneTree
## Bailing out at speed hurts, a hard enough head-on goes through the windshield, and too much puts Aaron out.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	await _ticks(30)
	var p: Node3D = g.player
	var car: Node3D = g.mission_car
	var road := Vector3(-30, 0.1, 2.5)
	var drive := func(speed: float) -> void:
		car.global_position = road
		car.rotation = Vector3(0, -PI / 2.0, 0)
		car.reset_physics_interpolation()
		p.teleport_to(road + Vector3(0, 0, 2))
		p.enter_vehicle(car)
		await _ticks(20)
		car.speed = speed
		await _ticks(2)

	await drive.call(22.0)
	p.exit_vehicle()
	check(p.in_vehicle == null and p.tumble.tumbling, "jumps out of a moving car")
	check(p.tumble.health < 75.0 and p.tumble.health > 0.0, "and gets hurt (%.0f)" % p.tumble.health)
	await _ticks(540)
	check(not p.tumble.tumbling and p.input_enabled and p.global_position.y < 1.5, "gets back up (y %.2f)" % p.global_position.y)

	p.tumble.health = 100.0
	await drive.call(3.0)
	p.exit_vehicle()
	check(not p.tumble.tumbling and p.tumble.health == 100.0, "stepping out slowly is harmless")

	await drive.call(25.0)
	car.global_position = road
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 3, 8)
	cs.shape = box
	wall.add_child(cs)
	g.add_child(wall)
	wall.global_position = car.global_position - car.global_basis.z * 8.0 + Vector3(0, 1.5, 0)
	var thrown := false
	for i in 90:
		if p.in_vehicle != null:
			car.speed = 25.0 if car.global_position.distance_to(wall.global_position) > 3.5 else car.speed
		await physics_frame
		thrown = thrown or (p.tumble.tumbling and p.in_vehicle == null)
	check(thrown, "a hard head-on goes through the windshield")
	check(p.tumble.health < 70.0, "which hurts a lot (%.0f)" % p.tumble.health)
	await _ticks(540)
	wall.queue_free()
	check(not p.tumble.tumbling, "and he comes to rest")

	p.tumble.health = 100.0
	var cash: int = root.get_node("Economy").cash
	p.tumble.hurt(200.0)
	check(p.tumble.out_cold, "too much and he is out cold")
	await create_timer(4.2).timeout
	check(not p.tumble.out_cold and p.input_enabled and p.global_position.distance_to(p.home_spot) < 3.0, "wakes up at home")
	check(root.get_node("Economy").cash <= cash and p.tumble.health > 50.0, "with a bill and most of his health")
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
