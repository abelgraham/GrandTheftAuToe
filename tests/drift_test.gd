extends SceneTree
## Headless drift check on an open floor: handbrake flick starts a drift, throttle holds it, release recovers,
## speed survives, never spins past ~60 degrees.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200, 1, 1200)
	cs.shape = box
	cs.position.y = -0.5
	floor_body.add_child(cs)
	world.add_child(floor_body)
	for style in ["sedan", "muscle", "gt"]:
		var car: Node = load("res://scripts/actors/vehicle.gd").new()
		car.set("style", style)
		world.add_child(car)
		car.set_physics_process(false)
		car.global_position = Vector3(0, 0.05, 0)
		car.speed = 22.0
		var flick := false
		var worst := 0.0
		var held := 0.0
		for i in 240:
			car.throttle = 1.0 if i < 180 else 0.0
			car.handbrake = i < 25
			car.steer = 1.0 if i < 40 else (0.35 if i < 180 else 0.0)
			car._integrate_slip(1.0 / 60.0)
			await physics_frame
			flick = flick or car.drifting
			if car.drifting and i < 180:
				held += 1.0 / 60.0
			worst = maxf(worst, rad_to_deg(atan2(absf(car._lat), absf(car.speed) + 0.01)))
		print("     %s: held %.1f s, max angle %.0f deg, end speed %.1f m/s" % [style, held, worst, car.speed])
		check(flick, style + " handbrake flick starts a drift")
		check(held > 1.0, style + " drift can be held on the throttle")
		check(worst < 62.0, style + " never spins out")
		check(not car.drifting and car.speed > 6.0, style + " recovers and keeps speed")
		car.queue_free()
		await process_frame
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
