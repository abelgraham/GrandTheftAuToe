extends SceneTree
## ~/.local/bin/gta-virtual-test -s tests/ped_rig_shots_test.gd -- OUTDIR
## Aaron close-up front/3-4, lineup of 8 peds, walking, aiming with the cork pistol.

var cam: Camera3D
var out := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String, pos: Vector3, target: Vector3, fov: float) -> void:
	cam.fov = fov
	cam.global_position = pos
	cam.look_at(target)
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _tick(models: Array, t0: float, seconds: float, speed: float) -> void:
	var t := t0
	while t < t0 + seconds:
		await process_frame
		t += 1.0 / 60.0
		for m in models:
			CharacterBuilder.animate(m, speed, t)


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0] if a.size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.55, .62, .7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.6, .62, .68)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	root.add_child(sun)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var aaron := CharacterBuilder.build_aaron()
	root.add_child(aaron)
	print("aaron skinned: ", aaron.has_meta("skinned"), " tris ", aaron.get_meta("tris", 0))
	await create_timer(0.3).timeout
	await _shot("aaron_front", Vector3(0, 1.45, -2.6), Vector3(0, 1.3, 0), 30)
	await _shot("aaron_34", Vector3(1.9, 1.5, -2.2), Vector3(0, 1.3, 0), 30)
	await _shot("aaron_face", Vector3(0.3, 1.7, -1.0), Vector3(0, 1.68, 0), 22)
	await _shot("aaron_full", Vector3(2.0, 1.1, -4.5), Vector3(0, 0.9, 0), 32)
	# lineup of 8
	aaron.position = Vector3(-100, 0, 0)
	var line: Array = []
	for i in 8:
		var p := CharacterBuilder.build_person(Color.from_hsv(i * .13, .6, .6), Color(.2, .25, .4), Color(0, 0, 0, 0) if i % 2 else Color(.3, .2, .2), Appearance.DEFAULT_SKIN, 200 + i * 13, "ped")
		p.position = Vector3((i - 3.5) * 0.9, 0, 0)
		root.add_child(p)
		line.append(p)
	await create_timer(0.2).timeout
	await _shot("lineup", Vector3(0, 1.3, -7.5), Vector3(0, 0.95, 0), 40)
	for p in line:
		p.queue_free()
	# walking
	aaron.position = Vector3.ZERO
	await _tick([aaron], 0.0, 1.3, 2.5)
	await _shot("walk", Vector3(2.4, 1.1, -3.2), Vector3(0, 0.9, 0), 32)
	await _tick([aaron], 1.3, 0.35, 6.0)
	await _shot("run", Vector3(2.4, 1.1, -3.2), Vector3(0, 0.9, 0), 32)
	# aiming with the cork pistol
	await _tick([aaron], 2.0, 0.6, 0.0)
	var held := WeaponBuilder.build("mitten_popper")
	held.position = Vector3(0, -0.3, -0.02)
	held.rotation.x = -1.55
	var parts: Dictionary = aaron.get_meta("parts")
	(parts["elbowR"] as Node3D).add_child(held)
	(parts["armR"] as Node3D).rotation.x = 1.5
	(parts["armR"] as Node3D).rotation.z = 0.0
	(parts["elbowR"] as Node3D).rotation.x = 0.05
	(parts["armL"] as Node3D).rotation.x = 1.35
	(parts["armL"] as Node3D).rotation.z = 0.28
	(parts["elbowL"] as Node3D).rotation.x = 0.5
	await process_frame
	await _shot("aim_34", Vector3(2.6, 1.5, -2.4), Vector3(0, 1.3, -0.3), 30)
	await _shot("aim_side", Vector3(3.2, 1.35, 0.0), Vector3(0, 1.3, -0.3), 30)
	held.queue_free()
	# seated
	CharacterBuilder.seat_pose(aaron)
	aaron.position.y = 0.45
	await process_frame
	await _shot("seated", Vector3(2.6, 1.2, -2.4), Vector3(0, 0.9, 0), 30)
	quit()
