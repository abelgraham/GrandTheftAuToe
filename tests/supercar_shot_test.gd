extends SceneTree
## Close-up screenshots of the supercars from six angles.
##   ~/.local/bin/gta-virtual-test -s tests/supercar_shot_test.gd -- OUT_DIR
func _initialize() -> void:
	_run.call_deferred()


func _shot(out: String, name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.5, 0.58)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.72, 0.78)
	e.ambient_light_energy = 0.7
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.25, 0.25, 0.27)
	floor_.material_override = fm
	root.add_child(floor_)
	var cam := Camera3D.new()
	cam.fov = 32
	root.add_child(cam)
	cam.make_current()
	var dusk := OS.get_cmdline_user_args().has("dusk")
	if dusk:
		e.background_color = Color(0.12, 0.1, 0.2)
		e.ambient_light_energy = 0.25
		sun.light_energy = 0.15
	var angles := {"front34": Vector3(-4.5, 1.4, -5), "rear34": Vector3(4.5, 1.5, 5.2), "side": Vector3(8, 0.9, 0), "front": Vector3(0, 0.9, -8), "rear": Vector3(0, 1.2, 8), "top": Vector3(0.5, 8, 3)}
	for style in ["gt", "muscle"]:
		var car: Node3D = VehicleBuilder.build(style, SupercarKit.paint_for(style, 0))
		root.add_child(car)
		print(style, " meshes ", car.find_children("*", "MeshInstance3D", true, false).size())
		if dusk:
			for n in car.find_children("HeadLamp", "MeshInstance3D", true, false):
				(n.material_override as StandardMaterial3D).emission_energy_multiplier = 4.0
			for n in car.find_children("TailLamp", "MeshInstance3D", true, false):
				(n.material_override as StandardMaterial3D).emission_energy_multiplier = 1.5
		for a in angles:
			cam.position = angles[a]
			cam.look_at(Vector3(0, 0.6, 0))
			await _shot(out, "%s_%s%s" % [style, a, "_dusk" if dusk else ""])
		car.queue_free()
	quit()
