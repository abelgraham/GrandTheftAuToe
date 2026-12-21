extends SceneTree
## Close-ups of heads: hats and hair across the cast and a spread of pedestrians.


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
	env.environment.ambient_light_color = Color(0.82, 0.84, 0.88)
	env.environment.ambient_light_energy = 0.65
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 160, 0)
	w.add_child(sun)
	var cast: Array = [CharacterBuilder.build_aaron()]
	for role in ["johnny", "digger", "cheeto", "bartender", "police"]:
		cast.append(CharacterBuilder.build_person(Color(0.2, 0.3, 0.5), Color(0.12, 0.13, 0.18), Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 2868, role))
	for i in 18:
		var hat := Color(0, 0, 0, 0) if i % 2 == 0 else Color.from_hsv(i * 0.13, 0.6, 0.45)
		cast.append(CharacterBuilder.build_person(Color.from_hsv(i * 0.21, 0.4, 0.5), Color(0.14, 0.18, 0.28), hat, Color(0.9, 0.72, 0.6), 100 + i * 37, "ped"))
	for i in cast.size():
		w.add_child(cast[i])
		cast[i].position = Vector3((i % 8) * 0.62, -(i / 8) * 0.0, (i / 8) * 40.0)
		cast[i].rotation.y = 0.55
	var cam := Camera3D.new()
	cam.fov = 30
	w.add_child(cam)
	for row in 3:
		cam.position = Vector3(2.17, 1.85, row * 40.0 - 8.6)
		cam.look_at(Vector3(2.17, 1.58, row * 40.0))
		for f in 30:
			await process_frame
		root.get_texture().get_image().save_png("%s/row%d.png" % [out, row])
	quit()
