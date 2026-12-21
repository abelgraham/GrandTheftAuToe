extends SceneTree
## Nothing ends below the floor or through a wall: car exits beside walls and rails, camera height, boots on floors.
##   godot --headless --fixed-fps 60 --path . -s tests/feel_clip_test.gd -- [OUTDIR for screenshots]

var fails := 0
var g
var p
var out := ""


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _shot(name: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var w := StaticBody3D.new()
	w.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	w.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	w.add_child(mi)
	g.add_child(w)
	w.global_position = at
	return w


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else ""
	GameConfig.start_mode = "new"
	GameConfig.radio_force = 0
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	await create_timer(0.6).timeout
	p = g.player
	var rig = p.cam_rig
	var car = g.mission_car

	# --- exit beside a thin wall on the driver's side: never through it, never below ground
	car.global_position = Vector3(0, 0.05, 20)
	car.rotation = Vector3.ZERO
	car.speed = 0.0
	car.reset_physics_interpolation()
	var wall := _wall(Vector3(-1.4, 2.0, 20), Vector3(0.25, 4.0, 14))
	p.teleport_to(Vector3(2.0, 0.1, 20))
	await _frames(20)
	p.enter_vehicle(car)
	await _frames(20)
	check(p.exit_vehicle(), "got out beside a wall")
	await _frames(40)
	check(p.global_position.x > -1.4, "exit is on the car's side of the wall (x=%.2f)" % p.global_position.x)
	check(p.global_position.y > -0.05, "exit ends on the ground (y=%.2f)" % p.global_position.y)

	# --- boxed in on both sides and both ends: climbs out, still never under the floor
	var w2 := _wall(Vector3(1.4, 2.0, 20), Vector3(0.25, 4.0, 14))
	var w3 := _wall(Vector3(0, 2.0, 22.8), Vector3(3.0, 4.0, 0.25))
	var w4 := _wall(Vector3(0, 2.0, 17.2), Vector3(3.0, 4.0, 0.25))
	p.enter_vehicle(car)
	await _frames(10)
	p.exit_vehicle()
	await _frames(90)
	check(p.global_position.y > -0.05, "boxed-in exit stays above ground (y=%.2f)" % p.global_position.y)
	check(absf(p.global_position.x) < 1.4 and absf(p.global_position.z - 20.0) < 2.8, "boxed-in exit stays inside the box")
	for w in [wall, w2, w3, w4]:
		w.queue_free()
	await _frames(3)

	# --- camera: steep pitch both ways stays above the floor; a wall behind shortens the boom
	p.teleport_to(Vector3(0, 0.1, 30))
	car.global_position = Vector3(20, 0.05, 20)
	for pitch in [0.5, -1.1, 0.0]:
		rig.pitch = pitch
		rig.yaw = 0.0
		await create_timer(0.4).timeout
		check(rig.cam.global_position.y >= 0.34, "camera above the floor at pitch %.1f (y=%.2f)" % [pitch, rig.cam.global_position.y])
	var back := _wall(Vector3(0, 2.0, 31.2), Vector3(8, 4.0, 0.25))
	rig.pitch = -0.2
	await create_timer(0.4).timeout
	check(rig.cam.global_position.z < 31.0, "camera stays in front of a wall behind Aaron (z=%.2f)" % rig.cam.global_position.z)
	await _shot("cam_wall_behind")
	back.queue_free()

	# --- boots on the drawn floor
	p.teleport_to(Vector3(30, 0.05, -30))
	await create_timer(0.4).timeout
	check(absf(p.model.position.y + p.global_position.y - 0.11) < 0.03, "boots on the block snow (%.2f)" % p.model.position.y)
	rig.pitch = -0.25
	await create_timer(0.3).timeout
	await _shot("boots_on_snow")

	var rooms: Node = g.world.find_children("*", "Node3D", true, false).filter(func(n) -> bool: return n.has_method("door_point")).front()
	check(rooms != null, "found the walk-in interiors")
	if rooms != null:
		var s: Dictionary = rooms.sites[0]
		var spot: Vector3 = rooms.door_point(s, -2.0)
		p.teleport_to(Vector3(spot.x, 0.05, spot.z))
		var o: Vector3 = (s["xf"] as Transform3D).basis.z
		rig.yaw = atan2(o.x, o.z)
		rig.pitch = -0.1
		await create_timer(1.0).timeout
		check(absf(p.model.position.y + p.global_position.y - 0.13) < 0.03, "boots on the room floor (%.2f at y=%.2f)" % [p.model.position.y, p.global_position.y])
		var cy: float = rig.cam.global_position.y
		check(cy > 0.3 and cy < float(s["ceil"]), "indoor camera between floor and ceiling (%.2f of %.2f)" % [cy, s["ceil"]])
		check(p.feel.surface == "wood" and p.feel.indoors, "indoor footstep surface")
		await _shot("indoor")

	# --- soft crash smoke
	p.teleport_to(Vector3(0, 0.1, 30))
	car.global_position = Vector3(0, 0.05, 24)
	rig.yaw = 0.0
	rig.pitch = -0.2
	await _frames(10)
	for i in 4:
		load("res://scripts/gfx/crash_fx.gd").apply_hit(car, Vector3(0, 0.6, -2.2), 22.0)
	await create_timer(1.8).timeout
	await _shot("crash_smoke")

	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
