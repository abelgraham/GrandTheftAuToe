extends SceneTree
## Close-up: Johnny in his chair, and Aaron seated at the desk.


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
	env.environment.background_color = Color(0.45, 0.52, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.82, 0.86)
	env.environment.ambient_light_energy = 0.6
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	w.add_child(sun)
	w.add_child(CharacterBuilder.build_wheelchair())
	var j := CharacterBuilder.build_person(Color(0.2, 0.3, 0.5), Color(0.1, 0.1, 0.12), Color(0.15, 0.25, 0.6))
	CharacterBuilder.sit_in_wheelchair(j)
	w.add_child(j)
	var d := CharacterBuilder.build_person(Color(0.72, 0.1, 0.1), Color(0.13, 0.18, 0.32), Color(0, 0, 0, 0), Color(0.93, 0.74, 0.64), 2868, "digger")
	d.position = Vector3(1.6, 0, 0)
	w.add_child(d)
	var cam := Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	for shot in [["side", Vector3(2.6, 1.0, -0.2)], ["front", Vector3(0.9, 1.25, -2.5)]]:
		cam.position = shot[1]
		cam.look_at(Vector3(0, 0.65, -0.05))
		for f in 40:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
	cam.position = Vector3(0.8, 1.35, -3.4)
	cam.look_at(Vector3(0.8, 0.95, 0))
	for f in 40:
		await process_frame
	root.get_texture().get_image().save_png("%s/pair.png" % out)
	quit()
