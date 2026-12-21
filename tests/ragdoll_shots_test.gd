extends SceneTree
## ~/.local/bin/gta-virtual-test -s tests/ragdoll_shots_test.gd -- OUTDIR   (frames of a 9 m/s hit: mid-fall and at rest)
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var r3 := Node3D.new()
	root.add_child(r3)
	current_scene = r3
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.55, .62, .7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.6, .62, .68)
	r3.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	r3.add_child(sun)
	var fb := StaticBody3D.new()
	fb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	cs.shape = box
	cs.position.y = -0.5
	fb.add_child(cs)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fm.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.35, .38, .35)
	fm.material_override = mat
	fb.add_child(fm)
	r3.add_child(fb)
	var cam := Camera3D.new()
	r3.add_child(cam)
	cam.current = true
	cam.fov = 40
	var ped = load("res://scripts/actors/ped_npc.gd").new()
	ped.role = "ped"
	ped.npc_id = "shot"
	ped.look_seed = 5
	r3.add_child(ped)
	ped.global_position = Vector3.ZERO
	for i in 20:
		await physics_frame
	ped.set_meta("hit_vel", Vector3(0, 0, -9))
	ped.take_hit(54.0, "vehicle", Vector3(0, 0, -1))
	var times := [0.1, 0.3, 0.6, 1.0, 2.0, 3.5, 5.6, 5.95]
	var k := 0
	var frames := 0
	while k < times.size():
		await physics_frame
		frames += 1
		var t: float = frames / 60.0
		var tp: Vector3 = ped._rag.torso_position() if ped._rag else ped.global_position
		cam.global_position = Vector3(5.0, 2.0, tp.z + 1.5)
		cam.look_at(Vector3(tp.x, 0.5, tp.z))
		if t >= times[k]:
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/frame_%d_%s.png" % [out, k, ped.state])
			print("t=%.2f state=%s" % [t, ped.state])
			k += 1
	quit()
