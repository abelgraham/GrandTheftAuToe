extends SceneTree
## Screenshot lineup of the dressed bodies: gta-virtual-test -s tests/ubc_shots_test.gd -- OUTDIR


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
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.55
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 160, 0)
	w.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35
	w.add_child(cam)
	var models: Array[Node3D] = [CharacterBuilder.build_aaron()]
	for i in 4:
		models.append(CharacterBuilder.build_person(Color.from_hsv(i * 0.23, 0.5, 0.45), Color(0.14, 0.18, 0.28), Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 11 + i * 7, "ped"))
	for i in models.size():
		w.add_child(models[i])
		models[i].position.x = (i - 2) * 0.9
	for shot in [["lineup", Vector3(0, 1.2, -6.4), Vector3(0, 0.95, 0)], ["aaron", Vector3(-2.7, 1.35, -2.6), Vector3(-1.8, 1.05, 0)],
			["face", Vector3(-2.1, 1.72, -1.0), Vector3(-1.8, 1.65, 0)]]:
		cam.position = shot[1]
		cam.look_at(shot[2])
		for f in 12:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
	var p: Dictionary = models[0].get_meta("parts")
	(p["armR"] as Node3D).rotation.x = 1.3
	(p["armL"] as Node3D).rotation.x = -0.5
	(p["legR"] as Node3D).rotation.x = 0.6
	(p["kneeR"] as Node3D).rotation.x = -0.7
	(p["legL"] as Node3D).rotation.x = -0.45
	cam.position = Vector3(-4.6, 1.3, -1.2)
	cam.look_at(Vector3(-1.8, 0.95, 0))
	for f in 12:
		await process_frame
	root.get_texture().get_image().save_png(out + "/pose.png")
	quit()
