extends SceneTree
## Renders PedMesh lineups. Run: ~/.local/bin/gta-virtual-test -s tests/ped_mesh_shots_test.gd -- OUTDIR
const TRAITS := [{"build": "average"}, {"build": "thin"}, {"build": "heavy", "shoulder": 0.8}, {"build": "athletic", "female": true}]
var cam: Camera3D
var peds: Array = []

func _initialize() -> void:
	_run.call_deferred()

func _checker() -> ImageTexture:
	var img := Image.create(PedAtlas.SIZE, PedAtlas.SIZE, false, Image.FORMAT_RGB8)
	for y in PedAtlas.SIZE:
		for x in PedAtlas.SIZE:
			var c := Color(0.85, 0.85, 0.85) if ((x / 16 + y / 16) % 2 == 0) else Color(0.35, 0.4, 0.55)
			img.set_pixel(x, y, c)
	# tint panels so they are recognizable
	var tints := {PedAtlas.HEAD: Color(1.0, 0.8, 0.7), PedAtlas.TORSO: Color(0.8, 1.0, 0.8), PedAtlas.ARM: Color(0.8, 0.9, 1.0), PedAtlas.LEG: Color(1.0, 0.9, 0.6), PedAtlas.HAND: Color(1.0, 0.7, 0.7), PedAtlas.SHOE: Color(0.7, 0.7, 0.7), PedAtlas.NECK: Color(1, 0.9, 0.8), PedAtlas.HEAD_TOP: Color(1, 0.7, 0.9)}
	for pn in tints:
		for y in range(pn.position.y, pn.end.y):
			for x in range(pn.position.x, pn.end.x):
				img.set_pixel(x, y, img.get_pixel(x, y) * tints[pn])
	# mark the face panel centre
	return ImageTexture.create_from_image(img)

func _spawn() -> void:
	for p in peds:
		(p["skeleton"] as Node).queue_free()
	peds.clear()
	var tex := _checker()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.vertex_color_use_as_albedo = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for i in TRAITS.size():
		var r := PedMesh.build(TRAITS[i])
		(r["instance"] as MeshInstance3D).material_override = mat
		var sk: Skeleton3D = r["skeleton"]
		sk.position = Vector3((i - 1.5) * 1.1, 0, 0)
		root.add_child(sk)
		peds.append(r)

func _shot(out: String, name: String, ang: float, dist := 6.5, fov := 24.0, tgt := Vector3(0, 0.9, 0), zoom_x := 0.0) -> void:
	cam.fov = fov
	var a := deg_to_rad(ang)
	cam.global_position = tgt + Vector3(sin(a), 0.0, -cos(a)) * dist
	cam.look_at(tgt, Vector3.UP)
	await create_timer(0.1).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])

func _walk_pose(sk: Skeleton3D, ph: float) -> void:
	sk.reset_bone_poses()
	var s := sin(ph)
	var set := func(n: String, e: Vector3): sk.set_bone_pose_rotation(sk.find_bone(n), Quaternion.from_euler(e))
	set.call("UpperLeg_R", Vector3(-0.6 * s, 0, 0))
	set.call("UpperLeg_L", Vector3(0.6 * s, 0, 0))
	set.call("LowerLeg_R", Vector3(maxf(0.0, 0.9 * s) , 0, 0))
	set.call("LowerLeg_L", Vector3(maxf(0.0, -0.9 * s), 0, 0))
	set.call("UpperArm_R", Vector3(0.5 * s, 0, 0))
	set.call("UpperArm_L", Vector3(-0.5 * s, 0, 0))
	set.call("LowerArm_R", Vector3(-0.5 - 0.3 * s, 0, 0))
	set.call("LowerArm_L", Vector3(-0.5 + 0.3 * s, 0, 0))
	set.call("Spine", Vector3(0, 0.1 * s, 0))

func _raise_pose(sk: Skeleton3D) -> void:
	sk.reset_bone_poses()
	var set := func(n: String, e: Vector3): sk.set_bone_pose_rotation(sk.find_bone(n), Quaternion.from_euler(e))
	set.call("UpperArm_R", Vector3(0, 0, deg_to_rad(-130)))
	set.call("LowerArm_R", Vector3(0, 0, deg_to_rad(-20)))
	set.call("UpperArm_L", Vector3(deg_to_rad(-100), 0, 0))
	set.call("LowerArm_L", Vector3(deg_to_rad(-90), 0, 0))
	set.call("Spine", Vector3(deg_to_rad(15), 0, 0))
	set.call("Head", Vector3(0, deg_to_rad(25), 0))
	set.call("UpperLeg_R", Vector3(deg_to_rad(-70), 0, 0))
	set.call("LowerLeg_R", Vector3(deg_to_rad(90), 0, 0))

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/ped_mesh"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.7)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = BoxMesh.new()
	ground.scale = Vector3(30, 0.1, 30)
	ground.position.y = -0.05
	root.add_child(ground)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	_spawn()
	print("tris ", peds[0]["tris"])
	await _shot(out, "front", 0)
	await _shot(out, "side", 90)
	await _shot(out, "back", 180)
	await _shot(out, "three_quarter", 35)
	# close-ups of one ped
	for i in peds.size():
		(peds[i]["skeleton"] as Node3D).visible = (i == 0)
	await _shot(out, "closeup_head_front", 20, 1.4, 24.0, Vector3(-1.65, 1.62, 0))
	await _shot(out, "closeup_head_side", 90, 1.4, 24.0, Vector3(-1.65, 1.62, 0))
	await _shot(out, "closeup_upper", 30, 2.2, 24.0, Vector3(-0.55 * 0.0 - 1.65, 1.2, 0))
	await _shot(out, "closeup_legs", 30, 2.4, 24.0, Vector3(-1.65, 0.45, 0))
	for i in peds.size():
		(peds[i]["skeleton"] as Node3D).visible = true
	for i in peds.size():
		_walk_pose(peds[i]["skeleton"], 0.9 + i * 0.7)
	await _shot(out, "walk_side", 90)
	await _shot(out, "walk_3q", 40)
	for i in peds.size():
		_raise_pose(peds[i]["skeleton"])
	await _shot(out, "raise_front", 0)
	await _shot(out, "raise_3q", 40)
	print("done ", out)
	quit()
