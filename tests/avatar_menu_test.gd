extends SceneTree
## Avatar customisation checks. Headless: structure only. With a display and an OUTDIR argument it also
## renders the avatar panel and four looks side by side:
##   ~/.local/bin/gta-virtual-test -s tests/avatar_menu_test.gd -- OUTDIR

var fails := 0
var _last_menu_look := {}


func _check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _aabb(n: Node, base := Transform3D.IDENTITY) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array = [[n, base]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is Node3D:
			xf = xf * (node as Node3D).transform if node != n else xf
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var b: AABB = xf * (node as MeshInstance3D).mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
		for c in node.get_children():
			stack.append([c, xf])
	return box


func _structure() -> void:
	# validation
	var d := AvatarLook.DEFAULT
	_check(AvatarLook.clean(d) == d, "default is valid")
	_check(AvatarLook.clean({}).is_empty(), "empty dict means no look")
	_check(AvatarLook.clean({"skin": 1}).size() == 9, "partial look is filled from defaults")
	_check(AvatarLook.clean("x").is_empty(), "string rejected")
	_check(AvatarLook.clean({"skin": 99}).is_empty(), "range rejected")
	_check(AvatarLook.clean({"skin": -1}).is_empty(), "negative rejected")
	_check(AvatarLook.clean({"skin": "2"}).is_empty(), "string value rejected")
	_check(AvatarLook.clean({"skin": 2.5}).is_empty(), "fraction rejected")
	_check(AvatarLook.clean({"skin": 2.0})["skin"] == 2, "json float whole number accepted")
	_check(not AvatarLook.clean({"skin": 2, "evil": 1}).has("evil"), "unknown key dropped")
	_check(AvatarLook.key({}) == "", "empty key")
	_check(AvatarLook.key(d) == AvatarLook.key(d.duplicate()), "key stable")
	# palette stays in step with the server
	var server := FileAccess.get_file_as_string("res://server/serve.py")
	for k in AvatarLook.FIELDS:
		_check(server.contains('"%s": %d' % [k, AvatarLook.FIELDS[k]]), "server palette matches for " + k)
	# every option of every field builds a valid rig inside sane extents
	var need := ["torso", "head", "armL", "armR", "elbowL", "elbowR", "legL", "legR", "kneeL", "kneeR"]
	var built := 0
	for field in AvatarLook.FIELDS:
		for i in int(AvatarLook.FIELDS[field]):
			var look := AvatarLook.DEFAULT.duplicate()
			look[field] = i
			var m := AvatarLook.build(look)
			built += 1
			var parts: Dictionary = m.get_meta("parts")
			for p in need:
				_check(parts.has(p), "%s=%d missing part %s" % [field, i, p])
			CharacterBuilder.animate(m, 3.0, 0.4)
			CharacterBuilder.seat_pose(m)
			var box := _aabb(m)
			_check(box.size.y > 1.4 and box.size.y < 2.5, "%s=%d height %.2f" % [field, i, box.size.y])
			_check(box.size.x < 1.2 and box.size.z < 1.2, "%s=%d width %.2f x %.2f" % [field, i, box.size.x, box.size.z])
			_check(m.get_meta("base_scale") is Vector3, "base_scale meta")
			m.free()
	print("built ", built, " option variants")
	var a := AvatarLook.build(d)
	var b := AvatarLook.build(d)
	_check(a.get_meta("avatar_key") == b.get_meta("avatar_key"), "deterministic key")
	_check(_aabb(a).size.is_equal_approx(_aabb(b).size), "deterministic geometry")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 20:
		var r := AvatarLook.random(rng)
		_check(AvatarLook.clean(r) == r, "random look valid")
	a.free()
	b.free()


func _roam_checks() -> void:
	var roam = load("res://scripts/online/roam.gd").new()
	roam.world_enabled = false
	roam.radio_enabled = false
	roam.clock_override = 10.0
	root.add_child(roam)
	roam.setup(1)
	var cars := [{"id": 1, "x": 0, "y": 0.07, "z": 0, "yaw": 0, "speed": 0, "driver": 2}]
	var look_a := {"build": 2, "skin": 4, "hair": 5, "hairc": 3, "beard": 2, "hat": 3, "glasses": 3, "shirt": 9, "pants": 5}
	var snap := {"players": [
		{"id": 1, "name": "Me", "guest": true, "x": 3, "y": 0.07, "z": 3, "yaw": 0, "speed": 0, "car": 0},
		{"id": 2, "name": "Other", "guest": true, "x": 0, "y": 0.07, "z": 0, "yaw": 0, "speed": 0, "car": 1, "look": look_a},
		{"id": 3, "name": "NoLook", "guest": false, "x": 5, "y": 0.07, "z": 0, "yaw": 0, "speed": 0, "car": 0},
		{"id": 4, "name": "Bad", "guest": true, "x": 6, "y": 0.07, "z": 0, "yaw": 0, "speed": 0, "car": 0, "look": {"skin": "x", "hat": 99}}],
		"cars": cars}
	roam.apply_snapshot(snap)
	roam.update_frame(0.05)
	var seated: Node3D = roam._find_seated_model(2)
	_check(seated != null and seated.get_meta("avatar_key", "") == AvatarLook.key(look_a), "remote look applied while seated")
	var base: Vector3 = seated.get_meta("base_scale")
	_check(seated.scale.is_equal_approx(base * roam.SEAT_SCALE), "seated scale = SEAT_SCALE * base build scale")
	_check(roam.avatars[3].get_node("Model").get_meta("avatar_key", "") == "", "no look: default model kept")
	_check(roam.avatars[4].get_node("Model").get_meta("avatar_key", "") == "", "invalid look ignored")
	_check(roam.avatars[1].get_node("Model").get_meta("avatar_key", "") == "", "own default model (Aaron) without a look")
	# change look while seated: swapped in place, no stray second model
	var look_b := look_a.duplicate()
	look_b["hat"] = 1
	snap["players"][1]["look"] = look_b
	roam.apply_snapshot(snap)
	roam.update_frame(0.05)
	seated = roam._find_seated_model(2)
	_check(seated.get_meta("avatar_key", "") == AvatarLook.key(look_b), "seated look swapped")
	var seat: Node3D = roam.cars[1].get_node("DriverSeat")
	_check(seat.get_child_count() == 1, "one model in the seat")
	# leaving the car restores the full build scale
	snap["players"][1]["car"] = 0
	snap["cars"][0]["driver"] = 0
	roam.apply_snapshot(snap)
	roam.update_frame(0.05)
	var walking: Node3D = roam.avatars[2].get_node_or_null("Model")
	_check(walking != null and walking.scale.is_equal_approx(walking.get_meta("base_scale")), "unseated build scale restored")
	# own look: shown at once and sticky against server echoes
	roam.set_own_look(look_a)
	var mine: Node3D = roam.avatars[1].get_node("Model")
	_check(mine.get_meta("avatar_key", "") == AvatarLook.key(look_a), "own look shown")
	snap["players"][0]["look"] = AvatarLook.DEFAULT
	roam.apply_snapshot(snap)
	_check(roam.avatars[1].get_node("Model").get_meta("avatar_key", "") == AvatarLook.key(look_a), "own look not overwritten by stale echo")
	var before: Node = roam.avatars[2].get_node("Model")
	roam.apply_snapshot(snap)
	_check(roam.avatars[2].get_node("Model") == before, "unchanged look does not rebuild")
	roam.queue_free()


func _run() -> void:
	_structure()
	_roam_checks()
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		print("avatar_menu_test: ", "OK" if fails == 0 else "FAILED")
		quit(1 if fails > 0 else 0)
		return
	await _shots(args[0])
	print("avatar_menu_test: ", "OK" if fails == 0 else "FAILED")
	quit(1 if fails > 0 else 0)


func _frames(n := 4) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func _save(out: String, name: String) -> void:
	await _frames()
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("saved ", name, " ", img.get_size())


func _shots(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	# 1) the panel itself, default and a loud look
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#10283c")
	holder.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var menu = load("res://scripts/online/avatar_menu.gd").new()
	menu.spin_enabled = false
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.saved.connect(func(l: Dictionary) -> void: _last_menu_look = l)
	menu.open({})
	menu.set_turn(PI + 0.5)
	await _save(out, "panel_default")
	var loud := {"build": 2, "skin": 4, "hair": 7, "hairc": 5, "beard": 2, "hat": 3, "glasses": 3, "shirt": 11, "pants": 7}
	menu.open(loud)
	menu.set_turn(PI - 0.5)
	await _save(out, "panel_loud")
	# interaction: press Save and check the result
	menu._step("hat", 1)
	menu._step("skin", -1)
	menu._save()
	_check(_last_menu_look.get("hat") == 4 and _last_menu_look.get("skin") == 3, "save emits edited look")
	_check(not menu.visible, "menu closes on save")
	menu.open(loud)
	menu._cancel()
	_check(not menu.visible, "menu closes on cancel")
	holder.queue_free()
	await _frames(2)
	# 2) four looks side by side, one per build tier plus a hatted one, plus a seated copy
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#16334d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.68, 0.75)
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 160, 0)
	scene.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35
	scene.add_child(cam)
	var looks := [
		{"build": 0, "skin": 0, "hair": 1, "hairc": 4, "beard": 0, "hat": 0, "glasses": 1, "shirt": 0, "pants": 1},
		{"build": 1, "skin": 2, "hair": 0, "hairc": 1, "beard": 1, "hat": 1, "glasses": 0, "shirt": 3, "pants": 2},
		{"build": 2, "skin": 4, "hair": 5, "hairc": 0, "beard": 2, "hat": 0, "glasses": 3, "shirt": 7, "pants": 4},
		{"build": 1, "skin": 5, "hair": 7, "hairc": 6, "beard": 3, "hat": 4, "glasses": 2, "shirt": 9, "pants": 6},
	]
	var x := -1.35
	for look in looks:
		var m := AvatarLook.build(look)
		m.position = Vector3(x, 0, 0)
		m.rotation.y = PI
		scene.add_child(m)
		x += 0.9
	var seated := AvatarLook.build(looks[2])
	CharacterBuilder.seat_pose(seated)
	seated.scale = Vector3.ONE * 0.76 * (seated.get_meta("base_scale") as Vector3)
	seated.position = Vector3(2.25, 0.0, 0)
	seated.rotation.y = PI
	scene.add_child(seated)
	cam.position = Vector3(0.45, 1.15, 6.2)
	cam.look_at(Vector3(0.45, 0.95, 0))
	await _save(out, "four_looks_front")
	for c in scene.get_children():
		if c is Node3D and c.has_meta("parts"):
			c.rotation.y = PI + 1.0
	await _save(out, "four_looks_side")
