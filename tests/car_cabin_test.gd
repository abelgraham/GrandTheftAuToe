extends SceneTree
# Live test. Run with a temporary XDG_DATA_HOME and real-time audio.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GameConfig.radio_force = 1
	var g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await physics_frame
	var car = g.mission_car
	var ok: bool = g.radio == null
	g.player.teleport_to(car.global_position + Vector3(0, 0, 3))
	g.dog.place_near(g.player.global_position)
	await physics_frame
	g.player.enter_vehicle(car)
	await process_frame
	var deadline := Time.get_ticks_msec() + 25000
	var peak := -200.0
	var tops := [-10.0, -10.0]
	var occupants := [g.player.model, g.dog.model]
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var bus := AudioServer.get_bus_index("Radio")
		peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(bus, 0))
		for i in 2:
			for mesh in occupants[i].find_children("*", "MeshInstance3D", true, false):
				var bounds: AABB = (car.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
				tops[i] = maxf(tops[i], bounds.end.y)
		if peak > -55 and g.radio.frames_pushed > 132300:
			break
	print("Cabin tops ", tops, " radio peak ", peak, " frames ", g.radio.frames_pushed)
	ok = ok and peak > -55 and g.radio.frames_pushed > 132300
	for top in tops:
		ok = ok and top > 1 and top < 1.43
	g.player.exit_vehicle()
	await process_frame
	await process_frame
	ok = ok and g.radio == null and AudioServer.get_bus_index("Radio") == -1
	g.player.enter_vehicle(car)
	ok = ok and g.radio.enabled
	g.player.teleport_to(car.global_position + Vector3(0, 0, 3))
	await process_frame
	ok = ok and g.radio == null
	print("Cabin test ", ok)
	quit(0 if ok else 1)
