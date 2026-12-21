extends SceneTree
## Supercar handling numbers: acceleration, top speed, braking, understeer, throttle step-out,
## handbrake slide, recovery, curb bump (no tipping), steering lock vs speed, lamps. Headless.
##   godot --headless --path . -s tests/supercar_drive_test.gd
var fails := 0


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _car(style: String) -> Vehicle:
	var v := Vehicle.new()
	v.style = style
	v.position = Vector3(0, 0.05, 0)
	root.add_child(v)
	v.set_driver(v, true)
	return v


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var floor_ := StaticBody3D.new()
	floor_.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4000, 1, 4000)
	cs.shape = bs
	cs.position = Vector3(0, -0.5, 0)
	floor_.add_child(cs)
	root.add_child(floor_)
	await _ticks(3)
	for style in ["gt", "muscle"]:
		var v := _car(style)
		await _ticks(5)
		var top: float = v.params["max_speed"]
		Input.action_press("move_forward")
		var t := 0.0
		var t100 := -1.0
		var t_ticks := 0
		while t_ticks < 60 * 30:
			await physics_frame
			t_ticks += 1
			t = t_ticks / 60.0
			if t100 < 0.0 and v.speed >= 27.8:
				t100 = t
		print("  %s: 0-100 km/h %.2fs, speed after 30 s %.1f m/s (top %.0f)" % [style, t100, v.speed, top])
		check(t100 > 2.5 and t100 < 8.0, "%s 0-100 km/h is believable (%.2f s)" % [style, t100])
		check(v.speed > top * 0.95 and v.speed <= top + 0.01, "%s reaches its top speed %.1f of %.0f" % [style, v.speed, top])
		check(v.rotation.x == 0.0 and v.rotation.z == 0.0, "%s stays upright flat out" % style)
		# lift: rpm and gear stuff must not break; braking
		Input.action_release("move_forward")
		Input.action_press("move_back")
		var d0 := v.global_position
		var bt := 0
		while v.speed > 0.5 and bt < 600:
			await physics_frame
			bt += 1
		Input.action_release("move_back")
		var dist := v.global_position.distance_to(d0)
		print("  %s: braking from top: %.0f m in %.1f s" % [style, dist, bt / 60.0])
		check(dist < 120.0 and bt / 60.0 < 3.5, "%s brakes hard from top speed (%.0f m)" % [style, dist])
		# steering lock shrinks with speed: yaw rate at 15 m/s vs 50 m/s with full lock
		var yr := {}
		for sp in [15.0, 40.0]:
			v.speed = sp
			v._lat = 0.0
			Input.action_press("move_forward")
			Input.action_press("move_right")
			await _ticks(40)
			var y0 := v.rotation.y
			await _ticks(10)
			yr[sp] = absf(wrapf(v.rotation.y - y0, -PI, PI)) * 6.0
			Input.action_release("move_right")
			Input.action_release("move_forward")
			await _ticks(60)
			v.rotation.y = 0.0
		print("  %s: yaw rate full lock %.2f rad/s @15 m/s, %.2f @40 m/s" % [style, yr[15.0], yr[40.0]])
		check(yr[40.0] < yr[15.0], "%s steering lock reduces with speed" % style)
		# understeer: lateral acceleration saturates (yaw*speed stays under front grip)
		check(yr[40.0] * 40.0 < float(v.params["grip"]) * 9.81 * 2.0, "%s cornering limited by grip (a_lat %.1f m/s2)" % [style, yr[40.0] * 40.0])
		# throttle step-out: lateral slip with throttle vs lift
		v.speed = 28.0
		v._lat = 0.0
		Input.action_press("move_forward")
		Input.action_press("move_right")
		await _ticks(90)
		var slip_power: float = absf(v._lat)
		Input.action_release("move_forward")
		await _ticks(45)
		var slip_lift: float = absf(v._lat)
		print("  %s: slip with throttle in a corner %.2f m/s, after lift %.2f m/s" % [style, slip_power, slip_lift])
		Input.action_release("move_right")
		await _ticks(90)
		check(slip_power > 0.4, "%s tail steps out under throttle in a corner (lat %.2f)" % [style, slip_power])
		check(absf(v._lat) < 0.3, "%s recovers when the steering is released (lat %.2f)" % [style, absf(v._lat)])
		# handbrake slide
		v.rotation.y = 0.0
		v.speed = 25.0
		v._lat = 0.0
		Input.action_press("move_right")
		Input.action_press("jump")
		await _ticks(30)
		var slide: float = absf(v._lat)
		var heading_vs_vel: float = rad_to_deg(atan2(absf(v._lat), absf(v.speed)))
		Input.action_release("jump")
		Input.action_release("move_right")
		print("  %s: handbrake slide lat %.1f m/s, slip angle %.0f deg" % [style, slide, heading_vs_vel])
		check(slide > 2.0, "%s handbrake slides (lat %.1f)" % [style, slide])
		await _ticks(120)
		check(absf(v._lat) < 0.5, "%s regains grip after the slide" % style)
		# curb: 0.14 m step across the road. Body must not tip; the visual model absorbs the jump.
		v.speed = 0.0
		v._lat = 0.0
		v.global_position = Vector3(40, 0.05, 0)
		v.rotation = Vector3.ZERO
		var curb := StaticBody3D.new()
		curb.collision_layer = 1
		var ccs := CollisionShape3D.new()
		var cb := BoxShape3D.new()
		cb.size = Vector3(60, 0.14, 1.0)
		ccs.shape = cb
		curb.position = Vector3(40, 0.07, -8)
		curb.add_child(ccs)
		root.add_child(curb)
		await _ticks(5)
		v.speed = 12.0
		Input.action_press("move_forward")
		var maxtilt := 0.0
		var maxdy := 0.0
		for i in 120:
			await physics_frame
			maxtilt = maxf(maxtilt, maxf(absf(v.rotation.x), absf(v.rotation.z)))
		Input.action_release("move_forward")
		check(maxtilt < 0.001, "%s body never tips over a curb (tilt %.4f)" % [style, maxtilt])
		check(absf(v.model.rotation.x) < 0.2 and absf(v.model.rotation.z) < 0.2, "%s visual lean stays small" % style)
		# lamps
		check(v._lamps.has("HeadLamp") and v._lamps.has("TailLamp"), "%s lamps found" % style)
		var head: StandardMaterial3D = v._lamps["HeadLamp"][0]
		var tail: StandardMaterial3D = v._lamps["TailLamp"][0]
		v.driver = v
		v.speed = 10.0
		v.throttle = -1.0
		v._update_lamps()
		check(head.emission_energy_multiplier >= 3.0 and tail.emission_energy_multiplier >= 3.0, "%s headlights on while driven, brake lights while braking" % style)
		v.throttle = 0.5
		v._update_lamps()
		check(tail.emission_energy_multiplier < 3.0, "%s brake lights off when not braking" % style)
		v.queue_free()
		curb.queue_free()
		await _ticks(3)
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
