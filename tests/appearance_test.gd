extends SceneTree
## Visual/appearance check. Needs a display for the PNGs:
##   ~/.local/bin/gta-virtual-test -s tests/appearance_test.gd -- OUTDIR
## Without an OUTDIR argument it only runs the structural checks (works headless).

var fails := 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: ", msg)


func _count(n: Node) -> int:
	var c := 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		c += _count(ch)
	return c


func _initialize() -> void:
	_run.call_deferred()


func _structure() -> void:
	var need := ["torso", "head", "armL", "armR", "elbowL", "elbowR", "legL", "legR", "kneeL", "kneeR"]
	var models := [CharacterBuilder.build_aaron(), CharacterBuilder.build_person(Color.RED, Color.BLUE),
		CharacterBuilder.build_person(Color(0.1, 0.14, 0.3), Color(0.07, 0.09, 0.2), Color(0.05, 0.07, 0.15)),
		CharacterBuilder.build_person(Color(0.7, 0.25, 0.15), Color(0.2, 0.22, 0.3), Color(0.15, 0.4, 0.2))]
	for i in 12:
		models.append(CharacterBuilder.build_person(Color.from_hsv(i / 12.0, 0.6, 0.7), Color(0.2, 0.2, 0.3), Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), i))
	for m in models:
		var p: Dictionary = m.get_meta("parts")
		for k in need:
			_check(p.has(k), "missing part " + k)
		CharacterBuilder.animate(m, 2.0, 0.5)
		CharacterBuilder.apply_weight(m, 1.0)
		CharacterBuilder.seat_pose(m)
	# determinism
	var a := CharacterBuilder.build_person(Color.RED, Color.BLUE, Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 7)
	var b := CharacterBuilder.build_person(Color.RED, Color.BLUE, Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 7)
	_check(a.get_meta("look") == b.get_meta("look"), "same seed gives same look")
	_check(_count(a) == _count(b), "same mesh count")
	var styles := {}
	for i in 40:
		styles[CharacterBuilder.build_person(Color.RED, Color.BLUE, Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), i).get_meta("look")["hair"]] = true
	_check(styles.size() >= 7, "hair variety")
	# new roles: Stoney's staff and the owner
	for r in ["bartender", "patron", "cheeto"]:
		var rm := CharacterBuilder.build_person(Color.RED, Color.BLUE, Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 11, r)
		_check(rm.get_meta("look")["role"] == r, "role " + r)
		_check(rm.get_meta("parts").has("torso"), "rig " + r)
	var chee := CharacterBuilder.build_person(Color.RED, Color.BLUE, Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 1, "cheeto")
	_check(chee.get_meta("look")["outfit"] == "cheeto" and chee.get_meta("look")["facial"] == "goatee", "cheeto look is fixed")
	# Johnny's reference look is fixed regardless of colour arguments
	var jn := CharacterBuilder.build_person(Color.GREEN, Color.GREEN, Color(0, 0, 0, 0), Color.WHITE, 3, "johnny")
	var jl: Dictionary = jn.get_meta("look")
	_check(jl["outfit"] == "vneck" and jl["hat_style"] == "jcap" and jl["facial"] == "trim", "johnny reference look")
	_check((jl["iris"] as Color).b > 0.8, "johnny blue eyes")
	# Aaron is clean-shaven: no beard contour mesh on his head
	var beard_mesh = CharacterBuilder.Contours.shape("beard")
	for c in (models[0].get_meta("parts")["head"] as Node3D).get_children():
		_check(not (c is MeshInstance3D and c.mesh == beard_mesh), "aaron has no beard")
	# weight gag survives every outfit and hat
	for i in 60:
		var wm := CharacterBuilder.build_person(Color.from_hsv(i / 60.0, 0.5, 0.7), Color(0.2, 0.2, 0.3), Color.from_hsv(i / 17.0, 0.5, 0.5) if i % 2 == 0 else Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), i)
		CharacterBuilder.apply_weight(wm, 1.0)
		_check(is_equal_approx((wm.get_meta("parts")["torso"] as Node3D).scale.x, 1.0 + GameConfig.WEIGHT_WIDTH), "weight width")
		_check(is_equal_approx((wm.get_meta("parts")["head"] as Node3D).scale.y, wm.get_meta("head_scale")), "head keeps size")
	# AvatarLook still builds
	var av := AvatarLook.build({})
	_check(av.get_meta("parts").has("head"), "avatar builds")
	print("mesh counts: aaron=%d ped=%d police=%d clerk=%d" % [_count(models[0]), _count(models[1]), _count(models[2]), _count(models[3])])


func _run() -> void:
	_structure()
	var out := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if out == "":
		print("appearance_test: ", "OK" if fails == 0 else "FAILED")
		quit(1 if fails > 0 else 0)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.6, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.65, 0.7)
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, -20, 0)
	scene.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35
	scene.add_child(cam)
	var shots := {}
	var aaron := CharacterBuilder.build_aaron()
	shots["aaron"] = [aaron]
	var heavy := CharacterBuilder.build_aaron()
	CharacterBuilder.apply_weight(heavy, 1.0)
	var seated := CharacterBuilder.build_aaron()
	CharacterBuilder.seat_pose(seated)
	seated.scale = Vector3.ONE * 0.76
	shots["aaron_heavy_seated"] = [heavy, seated]
	var peds: Array = []
	for i in 6:
		peds.append(CharacterBuilder.build_person(Color.from_hsv(i * 0.16, 0.55, 0.7), Color(0.15 + i * 0.03, 0.17, 0.25), Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 100 + i))
	shots["peds_a"] = peds
	var peds2: Array = []
	for i in 6:
		peds2.append(CharacterBuilder.build_person(Color.from_hsv(i * 0.13 + 0.05, 0.5, 0.75), Color(0.2, 0.2, 0.25), Color(0.3, 0.2, 0.15) if i % 2 == 0 else Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 200 + i))
	shots["peds_b"] = peds2
	shots["clerk_police"] = [
		CharacterBuilder.build_person(Color(0.7, 0.25, 0.15), Color(0.2, 0.22, 0.3), Color(0.15, 0.4, 0.2)),
		CharacterBuilder.build_person(Color(0.95, 0.95, 0.9), Color(0.2, 0.2, 0.3), Color(0.9, 0.2, 0.2)),
		CharacterBuilder.build_person(Color(0.1, 0.14, 0.3), Color(0.07, 0.09, 0.2), Color(0.05, 0.07, 0.15)),
		CharacterBuilder.build_person(Color(0.1, 0.14, 0.3), Color(0.07, 0.09, 0.2), Color(0.05, 0.07, 0.15), Color(0.9, 0.72, 0.6), 5),
	]
	var jm := CharacterBuilder.build_person(Color(0.2, 0.3, 0.5), Color(0.1, 0.1, 0.12), Color(0.15, 0.25, 0.6))
	var chair := CharacterBuilder.build_wheelchair()
	jm.position = Vector3(0, -0.4, 0.02)
	CharacterBuilder.seat_pose(jm)
	var jroot := Node3D.new()
	jroot.add_child(chair)
	jroot.add_child(jm)
	jroot.set_meta("parts", {})
	shots["johnny"] = [jroot]
	for name in shots:
		if name != "johnny" and args.size() > 1:
			continue
		var list: Array = shots[name]
		for c in scene.get_children():
			if c is Node3D and c.has_meta("parts"):
				scene.remove_child(c)
		var x := -0.9 * (list.size() - 1) * 0.5
		for m in list:
			m.position = Vector3(x, 0, 0)
			m.rotation.y = PI
			scene.add_child(m)
			x += 0.9
		var half := 0.45 * list.size() + 0.4
		cam.position = Vector3(0, 1.15, 0)
		cam.position.z = -(maxf(half / tan(deg_to_rad(cam.fov * 0.5)) / 1.78, 3.0)) * -1.0
		cam.position.z = maxf(half / 0.32 / 1.78, 3.2)
		cam.look_at(Vector3(0, 1.0, 0))
		for i in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
		print("saved ", name)
		if name == "johnny":
			cam.fov = 14
			cam.position = Vector3(0, 1.3, 6.0)
			cam.look_at(Vector3(0, 1.1, 0))
			for i in 3:
				await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/johnny_close.png" % out)
			cam.fov = 35
		if name == "aaron" or name == "clerk_police":
			cam.fov = 14
			cam.position = Vector3(0, 1.55, 6.0)
			cam.look_at(Vector3(0, 1.35, 0))
			for i in 3:
				await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_head.png" % [out, name])
			if name == "aaron":
				cam.position = Vector3(3.0, 1.55, 5.2)
				cam.look_at(Vector3(0, 1.35, 0))
				for i in 3:
					await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/aaron_head_34.png" % out)
			cam.fov = 35
	print("appearance_test: ", "OK" if fails == 0 else "FAILED")
	quit(1 if fails > 0 else 0)
