extends SceneTree
## Every car in the story world can be entered when approached, parked ones are promoted in place
## without jumping, demote when untouched, stay where left, and traffic can be carjacked.
var fails := 0
var g: Node


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _door(car: Node3D) -> Vector3:
	var p: Vector3 = car.to_global(Vector3(-1.9, 0, 0.2))
	p.y = car.global_position.y + 0.1
	return p


## Scenery meshes that are vehicle tyres but belong to no tagged car.
func _untagged_wheels(world: Node) -> int:
	var tyres := [ShapeKit.tyre(0.335, 0.24), ShapeKit.tyre(0.85, 0.5), ShapeKit.tyre(0.5, 0.3)]
	var n := 0
	for m in world.find_children("*", "MeshInstance3D", true, false):
		if not tyres.has(m.mesh):
			continue
		var p: Node = m
		while p != world and not p.has_meta("car_kind"):
			p = p.get_parent()
		if p == world:
			n += 1
	return n


func _run() -> void:
	var WT: Node = root.get_node("Wanted")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await _wait(0.8)
	root.get_node("Missions").abort()
	WT.enabled = false
	var p: Node = g.player
	var mgr: Node = g.get_node("SceneryCars")
	var live := get_nodes_in_group("vehicles").size()
	var slots: Array = mgr.slots.duplicate()
	print("cars enterable before (spawned vehicles): %d   scenery cars: %d" % [live, slots.size()])
	check(_untagged_wheels(g.world) == 0, "no untagged car model left in the world (%d loose wheels)" % _untagged_wheels(g.world))
	var ok := 0
	for s in slots:
		var vis: Node3D = s["visual"]
		var label := "%s %s at %s" % [vis.name, vis.get_meta("car_kind"), vis.global_position.snapped(Vector3.ONE * 0.1)]
		var home := vis.global_position
		var yaw := vis.global_rotation.y
		p.teleport_to(_door(vis))
		var t := 0.0
		while s["car"] == null and t < 3.0:
			await _wait(0.1)
			t += 0.1
		var car: Vehicle = s["car"]
		if car == null:
			check(false, label + ": not promoted")
			continue
		await _wait(0.8)
		var drift := Vector2(car.global_position.x - home.x, car.global_position.z - home.z).length()
		var dy := car.global_position.y - home.y
		var good: bool = drift < 0.05 and dy < 0.15 and dy > -0.3 and absf(wrapf(car.global_rotation.y - yaw, -PI, PI)) < 0.01
		p.teleport_to(_door(car))
		await _wait(0.3)
		var prompt_ok: bool = p.prompt.begins_with("[E] Steal")
		Input.action_press("interact")
		await _wait(0.15)
		Input.action_release("interact")
		await _wait(0.2)
		var inside: bool = p.in_vehicle == car
		if inside:
			p.exit_vehicle()
			await _wait(0.3)
		check(good and prompt_ok and inside, "%s: drift %.3f dy %.2f prompt '%s' entered %s" % [label, drift, dy, p.prompt, inside])
		if inside:
			ok += 1
		# leave: a car that was taken stays a car and its scenery copy is gone
		p.teleport_to(home + Vector3(60, 0.2, 0))
		await _wait(0.3)
		check(is_instance_valid(car) and not mgr.slots.has(s) and not is_instance_valid(vis), label + ": stays where left, no duplicate")
	print("scenery cars entered: %d / %d   total enterable: %d" % [ok, slots.size(), live + ok])
	# ---- untouched ones demote, and drive-offs work
	g.queue_free()
	await _wait(0.3)
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await _wait(0.8)
	root.get_node("Missions").abort()
	WT.enabled = false
	p = g.player
	mgr = g.get_node("SceneryCars")
	for s in mgr.slots.duplicate():
		var vis: Node3D = s["visual"]
		p.teleport_to(vis.global_position + Vector3(0, 0.2, 8.0))
		await _wait(0.9)
		var had: bool = s["car"] != null
		p.teleport_to(vis.global_position + Vector3(90, 0.2, 0))
		await _wait(0.4)
		var shape := (s["body"] as Node).get_child(0) as CollisionShape3D
		check(had and s["car"] == null and vis.visible and not shape.disabled, "%s demotes untouched" % vis.name)
	for s in mgr.slots.duplicate():
		var vis: Node3D = s["visual"]
		var home := vis.global_position
		p.teleport_to(_door(vis))
		await _wait(1.0)
		var car: Vehicle = s["car"]
		p.teleport_to(_door(car))
		p.enter_vehicle(car)
		var moved := 0.0
		for action in ["move_forward", "move_back"]:
			Input.action_press(action)
			await _wait(1.0)
			Input.action_release(action)
			moved = maxf(moved, car.global_position.distance_to(home))
			if moved > 1.0:
				break
		check(moved > 1.0, "%s drives (%.1f m)" % [car.display_name, moved])
		car.speed = 0.0
		car.velocity = Vector3.ZERO
		p.exit_vehicle()
	# ---- traffic: stops for someone in front of it, then can be jacked
	var mover: Vehicle = null
	for car in get_nodes_in_group("vehicles"):
		if car.traffic:
			mover = car
			break
	p.teleport_to(mover.global_position - mover.global_transform.basis.z * 11.0)
	var waited := 0.0
	while absf(mover.speed) > Vehicle.JACK_MAX_SPEED and waited < 4.0:
		await _wait(0.1)
		waited += 0.1
	check(absf(mover.speed) <= Vehicle.JACK_MAX_SPEED, "moving traffic brakes for Aaron in the road (%.1f m/s)" % mover.speed)
	var n := 0
	var jacked := 0
	for car in get_nodes_in_group("vehicles"):
		if not car.traffic:
			continue
		n += 1
		car.speed = 0.0
		car.set_physics_process(false)
		p.teleport_to(_door(car))
		await _wait(0.3)
		if p.prompt.begins_with("[E] Carjack"):
			p.carjack(car)
			await _wait(0.8)   # the jack animation takes 0.5 s
			if p.in_vehicle == car:
				jacked += 1
				p.exit_vehicle()
		car.set_physics_process(true)
	check(n > 0 and jacked == n, "traffic cars carjacked %d / %d" % [jacked, n])
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
