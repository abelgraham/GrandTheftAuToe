extends SceneTree
## Carjacking an occupied car, stealing an abandoned police cruiser, and pedestrians reacting to
## a drawn gun. Real input (E, hold right mouse).
##   ~/.local/bin/gta-virtual-test -s tests/carjack_test.gd -- OUT_DIR   (OUT_DIR optional)
var fails := 0
var out := ""
var g: Node
var WT: Node
var SM: Node


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	if out.is_empty():
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _tap(action: String, secs := 0.15) -> void:
	Input.action_press(action)
	await create_timer(secs).timeout
	Input.action_release(action)
	await create_timer(0.1).timeout


func _until(cond: Callable, timeout: float) -> void:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1


func _persons(seat: Node) -> int:
	var n := 0
	for c in seat.get_children():
		if c.has_meta("parts"):
			n += 1
	return n


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	WT = root.get_node("Wanted")
	SM = root.get_node("SaveManager")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	root.get_node("Missions").abort()
	var p: Node = g.player
	# ---- carjack
	var car = null
	for n in get_nodes_in_group("vehicles"):
		if n.traffic and n.occupant != null:
			car = n
			break
	check(car != null and _persons(car.driver_seat) == 1, "ambient cars have a visible seated driver")
	var spot := Vector3(-26, 0.05, -2.5)
	car.global_position = spot
	car.rotation.y = -PI / 2.0
	car.set_physics_process(false)
	car.speed = 12.0
	p.teleport_to(car.to_global(Vector3(-1.9, 0.1, 0.2)))
	p.model.rotation.y = -PI / 2.0
	g.cam_rig.yaw = -PI / 2.0
	await create_timer(0.8).timeout
	check(p.prompt.contains("moving too fast"), "a speeding car cannot be jacked: '%s'" % p.prompt)
	await _tap("interact")
	check(p.in_vehicle == null and car.occupant != null, "pressing E on a speeding car does nothing")
	car.speed = 0.0
	await create_timer(0.5).timeout
	check(p.prompt.contains("Carjack"), "prompt '%s'" % p.prompt)
	await _shot("1_carjack_prompt")
	await _tap("interact")
	await create_timer(0.9).timeout
	check(p.in_vehicle == car, "Aaron is now driving the car")
	check(car.occupant == null and not car.traffic and car.jacked, "driver removed, car no longer ambient traffic")
	check(_persons(car.driver_seat) == 1, "exactly one person in the driver seat (no duplicate occupants)")
	var victim = null
	for n in get_nodes_in_group("pedestrians"):
		if n.carjack_victim:
			victim = n
	check(victim != null and victim.state == "flee", "the driver is on the pavement and fleeing")
	check(victim != null and victim.global_position.distance_to(spot) < 6.0, "dropped beside the car, not inside it")
	await _until(func(): return WT.heat >= 1, 10.0)
	check(WT.heat >= 1, "witnessed carjacking raises heat (%d)" % WT.heat)
	car.set_physics_process(true)
	var d0: Vector3 = car.global_position
	Input.action_press("move_forward")
	await _until(func(): return car.global_position.distance_to(d0) > 2.0, 8.0)
	Input.action_release("move_forward")
	check(car.global_position.distance_to(d0) > 2.0, "the stolen car drives")
	await _shot("2_carjacked")
	car.speed = 0.0
	await _tap("interact")
	await create_timer(0.3).timeout
	check(p.in_vehicle == null and _persons(car.driver_seat) == 0, "Aaron can get out; seat is empty")
	WT.reset()
	# ---- police car
	var pc = load("res://scripts/actors/police_car.gd").new()
	pc.position = Vector3(-30, 0.05, 2.5)
	pc.rotation.y = -PI / 2.0
	g.actors.add_child(pc)
	await create_timer(0.3).timeout
	check(not pc.enterable, "a cruiser with officers inside cannot be entered")
	pc.dismount()
	pc.speed = 0.0
	p.teleport_to(pc.to_global(Vector3(-1.9, 0.1, 0.2)))
	p.model.rotation.y = -PI / 2.0
	g.cam_rig.yaw = -PI / 2.0
	await create_timer(0.8).timeout
	check(p.prompt.contains("Steal"), "abandoned cruiser can be stolen: '%s'" % p.prompt)
	await _tap("interact")
	await create_timer(0.4).timeout
	check(p.in_vehicle == pc, "Aaron is driving the cruiser")
	check(not pc.is_in_group("police_units") and not pc.is_in_group("police_cars"), "it is no longer dispatched as a police unit")
	check(pc.model.get_node_or_null("LightRed") != null and pc.body_color.v < 0.2, "it keeps its police livery and light bar")
	await _until(func(): return WT.heat >= 1, 6.0)
	check(WT.heat >= 1, "stealing a police car raises heat at once (%d)" % WT.heat)
	await _shot("3_police_car")
	Input.action_press("move_forward")
	await create_timer(1.2).timeout
	Input.action_release("move_forward")
	check(pc.speed > 1.0, "the stolen cruiser drives")
	await create_timer(5.0).timeout
	check(is_instance_valid(pc) and not pc.leaving, "the car is not despawned by the police stand-down logic")
	pc.speed = 0.0
	await _tap("interact")
	WT.reset()
	# ---- armed pedestrians
	var ped = null
	for n in get_nodes_in_group("pedestrians"):
		if not n.carjack_victim:
			ped = n
			break
	SM.arsenal.clear()
	p.grant_weapon("mitten_popper", 10)
	p.equip("mitten_popper")
	ped.set_physics_process(true)
	p.teleport_to(Vector3(-20, 0.1, -9))
	ped.global_position = Vector3(-20, 0.0, -14)
	ped.state = "idle"
	ped.patrol = PackedVector3Array()
	await create_timer(0.4).timeout
	p.model.rotation.y = 0.0
	g.cam_rig.yaw = 0.0
	Input.action_press("aim")
	await _until(func(): return ped.state == "flee", 6.0)
	check(ped.state == "flee", "a pedestrian with a gun in their face runs away")
	await _shot("4_ped_flees")
	Input.action_release("aim")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
