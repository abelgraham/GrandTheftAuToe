extends SceneTree
## The dashboard from the back seat: the radio must read 101.7.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var w := Node3D.new()
	root.add_child(w)
	current_scene = w
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.57, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.87, 0.9)
	env.environment.ambient_light_energy = 0.8
	w.add_child(env)
	var cam := Camera3D.new()
	cam.fov = 55
	cam.near = 0.05
	w.add_child(cam)
	for style in ["sedan", "muscle"]:
		var car: Node3D = load("res://scripts/gfx/vehicle_builder.gd").build(style, Color(0.2, 0.35, 0.6))
		w.add_child(car)
		var lab: Node3D = car.find_child("RadioLabel", true, false)
		cam.global_position = lab.global_position + Vector3(0.05, 0.2, 0.75)
		cam.look_at(lab.global_position)
		for i in 15:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, style])
		car.queue_free()
		await process_frame
	quit()
