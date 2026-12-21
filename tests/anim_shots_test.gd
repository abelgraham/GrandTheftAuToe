extends SceneTree
## Animation clips on the dressed bodies: gta-virtual-test -s tests/ubc_shots_test.gd -- OUTDIR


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
	var clips := ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Punch_Cross", "Idle_Talking_Loop", "Sitting_Idle_Loop", "Pistol_Aim_Neutral"]
	for i in clips.size():
		var m: Node3D = CharacterBuilder.build_aaron() if i == 0 else CharacterBuilder.build_person(Color.from_hsv(i * 0.13, 0.5, 0.45), Color(0.14, 0.18, 0.28), Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 30 + i, "ped")
		w.add_child(m)
		m.position.x = (i - 3.5) * 1.05
		m.rotation.y = 0.9
		var d: Node = m.get_node("SkeletonDriver")
		d.set_process(false)
		d.clip = clips[i]
		d._t = 0.35
		d._fade = 1.0
		for bi in d._names.size():
			d.skeleton.set_bone_pose_rotation(bi, d._sample(clips[i], 0.35, bi))
		d.skeleton.set_bone_pose_position(d._pelvis, d._hips(clips[i], 0.35))
	cam.position = Vector3(0, 1.25, -9.5)
	cam.look_at(Vector3(0, 0.95, 0))
	for f in 15:
		await process_frame
	root.get_texture().get_image().save_png(out + "/clips.png")
	quit()
