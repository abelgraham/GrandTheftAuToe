extends SceneTree
## Screenshots of promoted scenery vehicles:  gta-virtual-test -s tests/all_cars_shot_test.gd -- OUT_DIR [kind]
var out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	await create_timer(0.8).timeout
	root.get_node("Missions").abort()
	root.get_node("Wanted").enabled = false
	var p: Node = g.player
	var done := {}
	for s in g.get_node("SceneryCars").slots.duplicate():
		var vis: Node3D = s["visual"]
		var kind: String = vis.get_meta("car_kind")
		if done.has(kind) or (OS.get_cmdline_user_args().size() > 1 and kind != OS.get_cmdline_user_args()[1]):
			continue
		done[kind] = true
		p.teleport_to(vis.to_global(Vector3(-2.4, 0.1, 1.0)))
		g.cam_rig.yaw = vis.global_rotation.y - 1.1
		await create_timer(1.5).timeout
		await _shot(kind + "_1_approach")
		var car: Vehicle = s["car"]
		p.teleport_to(car.to_global(Vector3(-2.0, 0.1, 0.4)))
		p.enter_vehicle(car)
		g.cam_rig.yaw = car.rotation.y - 0.9
		await create_timer(1.5).timeout
		await _shot(kind + "_2_driving")
		p.exit_vehicle()
	quit()


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
