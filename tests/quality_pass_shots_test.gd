extends SceneTree
## Quick visuals for the vehicle/weapon quality pass (virtual monitor):
##   ~/.local/bin/gta-virtual-test -s tests/quality_pass_shots_test.gd -- OUT_DIR
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.78, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = BoxMesh.new()
	ground.scale = Vector3(40, 0.1, 40)
	ground.position.y = -0.05
	root.add_child(ground)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var colors := {"sedan": Color(0.55, 0.12, 0.12), "buick": Color(0.2, 0.35, 0.55), "cutlass": Color(0.8, 0.45, 0.1), "wagon": Color(0.25, 0.4, 0.3), "pickup": Color(0.5, 0.5, 0.55), "plow": Color(0.9, 0.6, 0.1)}
	var views := [["3q", Vector3(4.2, 2.0, -5.0)], ["rear", Vector3(-3.0, 2.0, 6.5)], ["side", Vector3(8.0, 1.3, 0.0)]]
	for style in colors:
		var car: Node3D = VehicleBuilder.build(style, colors[style], false)
		root.add_child(car)
		for v in views:
			cam.global_position = v[1]
			cam.look_at(Vector3(0, 0.8, 0), Vector3.UP)
			await create_timer(0.15).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/car_%s_%s.png" % [out, style, v[0]])
		car.queue_free()
	var cop: Node3D = VehicleBuilder.build("sedan", Color(0.08, 0.08, 0.1), true)
	root.add_child(cop)
	cam.global_position = Vector3(4.2, 2.0, -5.0)
	cam.look_at(Vector3(0, 0.8, 0), Vector3.UP)
	await create_timer(0.15).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/car_cruiser_3q.png" % out)
	cop.queue_free()
	# wheel close-up
	var c2: Node3D = VehicleBuilder.build("buick", colors["buick"], false)
	root.add_child(c2)
	cam.global_position = Vector3(3.0, 0.7, -1.2)
	cam.look_at(Vector3(0.9, 0.4, -1.4), Vector3.UP)
	await create_timer(0.15).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/wheel_close.png" % out)
	c2.queue_free()
	var x := -0.6
	var ids: Array = ["mitten_popper", "walleye_scattergun", "hotdish_hose"]
	for id in ids:
		var w: Node3D = WeaponBuilder.build(id)
		w.position = Vector3(x, 1.0, 0)
		w.rotation.y = -0.7
		root.add_child(w)
		x += 0.9
	cam.global_position = Vector3(1.0, 1.35, 1.9)
	cam.look_at(Vector3(0.3, 1.0, 0), Vector3.UP)
	await create_timer(0.15).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/weapons.png" % out)
	quit()
