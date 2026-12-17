extends SceneTree
## Drives straight at steady speed and measures how the car moves relative to the chase camera
## on every rendered frame. Smooth motion = tiny, same-sign frame-to-frame changes.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s tests/jitter_test.gd
var fails := 0
var _last_proc: Node


class LastProcess:
	extends Node
	signal tick
	func _process(_d: float) -> void:
		tick.emit()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	root.get_node("Missions").abort()
	_last_proc = LastProcess.new()
	_last_proc.process_priority = 10000
	root.add_child(_last_proc)
	var car: Vehicle = g.mission_car
	g.player.teleport_to(car.global_position + Vector3(0, 0, 3))
	await physics_frame
	g.player.enter_vehicle(car)
	await create_timer(0.3).timeout
	# a long straight street: face along the road and run
	var start := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(85, 0.1, 0))  # long clear avenue, heading -X
	Input.action_press("move_forward")
	for fps in [30, 60, 144, 240]:
		Engine.max_fps = fps
		car.global_transform = start
		car.speed = 0.0
		car.velocity = Vector3.ZERO
		await create_timer(0.5).timeout
		var t0 := Time.get_ticks_msec()
		while car.speed < car.params["max_speed"] * 0.5 and Time.get_ticks_msec() - t0 < 12000:
			await process_frame
		var prev := INF
		var back := 0
		var n := 0
		var worst := 0.0
		var worst_back := 0.0
		var sum_abs := 0.0
		var cam: Camera3D = g.cam_rig.cam
		var end := Time.get_ticks_msec() + 1200
		var vmin := 99.0
		var fwd_ref := -car.global_transform.basis.z
		var s0 := car.speed
		while Time.get_ticks_msec() < end:
			await _last_proc.tick  # a node that processes after the camera rig, so both are current
			vmin = minf(vmin, car.speed)
			var d: float = (car.get_global_transform_interpolated().origin - cam.global_position).dot(-car.global_transform.basis.z)
			if prev != INF:
				var dd := d - prev
				if dd < -0.002:
					back += 1
					worst_back = maxf(worst_back, -dd)
				worst = maxf(worst, absf(dd))
				sum_abs += absf(dd)
				n += 1
			prev = d
		print("fps=%d min_speed=%.1f frames=%d backward_frames=%d (%.0f%%) worst_back=%.3fm worst_step=%.3fm mean_step=%.4fm" % [fps, vmin, n, back, 100.0 * back / maxf(n, 1), worst_back, worst, sum_abs / maxf(n, 1)])
		# a visible backward jump is > 1 cm of car-vs-camera travel in one frame
		if worst_back > 0.01:
			fails += 1
	Input.action_release("move_forward")
	print("RESULT: %d failing rate(s)" % fails)
	quit(1 if fails > 0 else 0)
