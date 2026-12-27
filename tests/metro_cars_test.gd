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
	var traffic: Node = get_first_node_in_group("metro_traffic")
	var total: int = traffic.cars.size()
	check(total >= 15, "metro traffic is made of cars (%d)" % total)
	var car: Node3D = traffic.cars[4][4]
	check(car.is_in_group("vehicles") and car.occupant != null and car.model != null, "each is a modelled car with a driver")
	var cam := Camera3D.new()
	g.add_child(cam)
	cam.make_current()
	cam.global_position = car.global_position + Vector3(8, 6, 8)
	for i in 10:
		await physics_frame
	var a := car.global_position
	var turn: float = car._wheels[0].rotation.x
	for i in 60:
		await physics_frame
	check(car.global_position.distance_to(a) > 4.0, "they drive (%.1f m in a second)" % car.global_position.distance_to(a))
	check(car._wheels.size() >= 4 and car._wheels[0].rotation.x != turn, "with turning wheels")
	g.player.teleport_to(car.global_position + car.global_basis.x * -2.2 + Vector3(0, 0.1, 0))
	for i in 20:
		await physics_frame
	check(car.can_be_jacked(), "it stops beside Aaron and can be carjacked")
	g.player.carjack(car)
	for i in 300:
		await physics_frame
	check(g.player.in_vehicle == car, "Aaron takes it")
	check(traffic.cars.size() == total - 1 and car.get_parent() == g.actors, "and it is an ordinary car from then on")
	var parked: Array = get_nodes_in_group("scenery_cars").filter(func(n: Node3D) -> bool: return n.global_position.z > 100.0)
	check(parked.size() > 20, "parked metro cars are real and can be taken (%d)" % parked.size())
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
