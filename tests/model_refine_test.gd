extends SceneTree
## Model refinement checks + lineup screenshots.
##   headless (structure only):  godot --headless -s tests/model_refine_test.gd
##   screenshots: ~/.local/bin/gta-virtual-test -s tests/model_refine_test.gd -- OUTDIR

var fails := 0
var scene: Node3D
var cam: Camera3D


func _check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: ", msg)


func _count(n: Node, a: Array) -> void:
	a[1] += 1
	if n is MeshInstance3D:
		a[0] += 1
	for ch in n.get_children():
		_count(ch, a)


func _initialize() -> void:
	_run.call_deferred()


const HID := Color(0, 0, 0, 0)
const POLICE := [Color(0.1, 0.14, 0.3), Color(0.07, 0.09, 0.2), Color(0.05, 0.07, 0.15)]


func _johnny() -> Node3D:
	return CharacterBuilder.build_person(Color(0.2, 0.3, 0.5), Color(0.1, 0.1, 0.12), Color(0.15, 0.25, 0.6))


func _ambient(i: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + i
	return CharacterBuilder.build_person(Color.from_hsv(rng.randf(), rng.randf_range(0.3, 0.7), rng.randf_range(0.4, 0.8)),
		Color.from_hsv(rng.randf(), 0.3, rng.randf_range(0.2, 0.4)), HID if rng.randf() < 0.5 else Color.from_hsv(rng.randf(), 0.6, 0.5), Color(0.9, 0.72, 0.6), 900 + i)


func _structure() -> void:
	var need := ["torso", "head", "armL", "armR", "elbowL", "elbowR", "legL", "legR", "kneeL", "kneeR"]
	var models: Array = [CharacterBuilder.build_aaron(), _johnny()]
	for r in ["ped", "police", "clerk", "cook", "bartender", "patron", "cheeto", "johnny"]:
		for i in 4:
			models.append(CharacterBuilder.build_person(Color.from_hsv(i / 4.0, 0.6, 0.7), Color(0.2, 0.2, 0.3), Color(0.3, 0.2, 0.15) if i % 2 == 0 else HID, Color(0.9, 0.72, 0.6), i * 7 + 1, r))
	for i in 40:
		models.append(_ambient(i))
	for m in models:
		var p: Dictionary = m.get_meta("parts")
		for k in need:
			_check(p.has(k), "missing part " + k)
		CharacterBuilder.animate(m, 2.0, 0.5)
		CharacterBuilder.animate(m, 5.0, 0.7, true)
		CharacterBuilder.apply_weight(m, 1.0)
		var t: Vector3 = (p["torso"] as Node3D).scale
		_check(t.x > 1.3, "weight widens torso")
		CharacterBuilder.apply_weight(m, 0.0)
		_check(is_equal_approx((p["torso"] as Node3D).scale.x, 1.0), "weight resets")
		CharacterBuilder.seat_pose(m)
		m.free()
	# role guessing and looks
	_check(Appearance.guess_role(Color(0.1, 0.14, 0.3), Color(0.07, 0.09, 0.2), Color(0.05, 0.07, 0.15)) == "police", "guess police")
	var ch := CharacterBuilder.build_person(Color.RED, Color.BLUE, HID, Color(0.9, 0.72, 0.6), 3, "cheeto")
	_check(ch.get_meta("look")["role"] == "cheeto", "cheeto role")
	_check(ch.scale.x > 1.1, "cheeto is big")
	ch.free()
	var a := [0, 0]
	var counts := {}
	for k in ["aaron", "ped", "police", "clerk", "johnny", "cheeto", "bartender", "patron"]:
		var m: Node3D
		match k:
			"aaron": m = CharacterBuilder.build_aaron()
			"johnny": m = _johnny()
			"police": m = CharacterBuilder.build_person(POLICE[0], POLICE[1], POLICE[2])
			"clerk": m = CharacterBuilder.build_person(Color(0.7, 0.25, 0.15), Color(0.2, 0.22, 0.3), Color(0.15, 0.4, 0.2))
			"ped": m = CharacterBuilder.build_person(Color.RED, Color.BLUE)
			_: m = CharacterBuilder.build_person(Color.RED, Color.BLUE, HID, Color(0.9, 0.72, 0.6), 5, k)
		a = [0, 0]
		_count(m, a)
		counts[k] = "%d/%d" % [a[0], a[1]]
		m.free()
	var tot := 0
	var worst := 0
	for i in 40:
		a = [0, 0]
		var sample := _ambient(i)
		_count(sample, a)
		sample.free()
		tot += a[0]
		worst = maxi(worst, a[0])
	print("meshes/nodes: ", counts, " ambient avg meshes=", tot / 40.0, " worst=", worst)
	_check(worst <= 70, "ambient mesh budget")
	# hair/hat variety
	var hs := {}
	var hats := {}
	var outs := {}
	for i in 80:
		var sample := CharacterBuilder.build_person(Color.RED, Color.BLUE, HID, Color(0.9, 0.72, 0.6), i)
		var look: Dictionary = sample.get_meta("look")
		sample.free()
		hs[look["hair"]] = true
		hats[look.get("hat_style", "")] = true
		outs[look["outfit"]] = true
	_check(hs.size() >= 6, "hair variety")
	_check(outs.size() >= 6, "outfit variety")


func _shot(name: String, list: Array, back := false, cam_pos := Vector3.ZERO, look := Vector3.ZERO, fov := 35.0, gap := 0.9) -> void:
	for c in scene.get_children():
		if c is Node3D and c.has_meta("parts"):
			scene.remove_child(c)
			if not list.has(c):
				c.queue_free()
	var x := -gap * (list.size() - 1) * 0.5
	for m in list:
		m.position = Vector3(x, 0, 0)
		m.rotation.y = 0.0 if back else PI
		scene.add_child(m)
		x += gap
	cam.fov = fov
	if cam_pos == Vector3.ZERO:
		var half := gap * list.size() * 0.5 + 0.3
		cam_pos = Vector3(0, 1.15, maxf(half / tan(deg_to_rad(fov * 0.5)) / 1.78, 4.8))
		look = Vector3(0, 1.0, 0)
	cam.position = cam_pos
	cam.look_at(look)
	if _out != "":
		for i in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [_out, name])
		print("saved ", name)


var _out := ""


func _run() -> void:
	_structure()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if _out == "":
		print("model_refine_test: ", "OK" if fails == 0 else "FAILED")
		quit(1 if fails > 0 else 0)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(1280, 720)
	scene = Node3D.new()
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
	cam = Camera3D.new()
	scene.add_child(cam)
	var close_pos := func(h: float, d := 6.0) -> Array: return [Vector3(0, h + 0.15, d), Vector3(0, h, 0)]
	# Aaron
	var heavy := CharacterBuilder.build_aaron()
	CharacterBuilder.apply_weight(heavy, 1.0)
	var mid := CharacterBuilder.build_aaron()
	CharacterBuilder.apply_weight(mid, 0.5)
	await _shot("aaron_front_w0_05_1", [CharacterBuilder.build_aaron(), mid, heavy])
	var h2 := CharacterBuilder.build_aaron()
	CharacterBuilder.apply_weight(h2, 1.0)
	await _shot("aaron_back_w0_1", [CharacterBuilder.build_aaron(), h2], true)
	var cp: Array = close_pos.call(1.55)
	await _shot("aaron_head", [CharacterBuilder.build_aaron()], false, cp[0], cp[1], 14.0)
	cp = close_pos.call(1.1, 3.4)
	await _shot("aaron_closeup", [CharacterBuilder.build_aaron()], false, cp[0], cp[1], 30.0)
	var walk := CharacterBuilder.build_aaron()
	CharacterBuilder.animate(walk, 3.0, 0.0)
	for i in 8:
		CharacterBuilder.animate(walk, 3.0, 0.1 * (i + 1))
	await _shot("aaron_walk", [walk], false, Vector3(3.5, 1.2, 3.5), Vector3(0, 0.9, 0), 35.0)
	# Johnny
	var jm := _johnny()
	var chair := CharacterBuilder.build_wheelchair()
	jm.position = Vector3(0, -0.4, 0.02)
	CharacterBuilder.seat_pose(jm)
	var jr := Node3D.new()
	jr.add_child(chair)
	jr.add_child(jm)
	jr.set_meta("parts", {})
	await _shot("johnny", [jr])
	cp = close_pos.call(1.15)
	await _shot("johnny_close", [jr], false, cp[0], cp[1], 14.0)
	await _shot("johnny_profile", [jr], false, Vector3(2.35, 1.34, 1.0), Vector3(0, 1.24, 0), 22.0)
	var oz := CharacterBuilder.build_oz()
	await _shot("oz_front", [oz], false, Vector3(0, .61, 2.7), Vector3(0, .42, 0), 24.0)
	await _shot("oz_side", [oz], false, Vector3(2.4, .85, 1.8), Vector3(0, .42, 0), 24.0)
	var hero := CharacterBuilder.build_aaron()
	await _shot("aaron_profile", [hero], false, Vector3(2.5, 1.7, 1.0), Vector3(0, 1.58, 0), 23.0)
	await _shot("aaron_detail", [hero], false, Vector3(.65, 1.75, 2.6), Vector3(0, 1.55, 0), 24.0)
	# roles
	var P := func(r: String, s: int, shirt := Color(0.5, 0.3, 0.2), hat := HID) -> Node3D:
		return CharacterBuilder.build_person(shirt, Color(0.18, 0.18, 0.24), hat, Color(0.9, 0.72, 0.6), s, r)
	await _shot("cheeto_bartender_patrons", [P.call("cheeto", 1), P.call("bartender", 2), P.call("bartender", 3), P.call("patron", 4), P.call("patron", 5), P.call("patron", 6)])
	var bars: Array = []
	var pats: Array = []
	for i in 6:
		bars.append(P.call("bartender", 10 + i))
		pats.append(P.call("patron", 20 + i, Color.from_hsv(i * 0.17, 0.5, 0.6), Color.from_hsv(i * 0.31, 0.6, 0.5) if i % 2 == 0 else HID))
	await _shot("bartenders", bars)
	await _shot("patrons", pats)
	await _shot("patrons_back", pats, true)
	cp = close_pos.call(1.5)
	await _shot("cheeto_head", [P.call("cheeto", 1)], false, cp[0], cp[1], 14.0)
	await _shot("cheeto_back", [P.call("cheeto", 1), P.call("bartender", 2), P.call("patron", 4)], true)
	await _shot("bartender_head", [P.call("bartender", 2)], false, cp[0], cp[1], 14.0)
	await _shot("cops", [CharacterBuilder.build_person(POLICE[0], POLICE[1], POLICE[2]), P.call("police", 5, POLICE[0], POLICE[2]), P.call("police", 8, POLICE[0], POLICE[2]), CharacterBuilder.build_person(Color(0.7, 0.25, 0.15), Color(0.2, 0.22, 0.3), Color(0.15, 0.4, 0.2)), P.call("cook", 3, Color(0.95, 0.95, 0.9), Color(0.9, 0.2, 0.2))])
	cp = close_pos.call(1.5)
	await _shot("cop_head", [CharacterBuilder.build_person(POLICE[0], POLICE[1], POLICE[2])], false, cp[0], cp[1], 14.0)
	for k in 2:
		var lst: Array = []
		for i in 6:
			lst.append(_ambient(k * 6 + i))
		await _shot("ambient_%d" % k, lst)
		var lst2: Array = []
		for i in 6:
			lst2.append(_ambient(k * 6 + i))
		await _shot("ambient_%d_back" % k, lst2, true)
	for k in 3:
		cp = close_pos.call(1.45, 5.0)
		await _shot("amb_heads_%d" % k, [_ambient(20 + k * 3), _ambient(21 + k * 3), _ambient(22 + k * 3)], false, cp[0], cp[1], 20.0, 0.6)
	# in-world: ~7m away, wide FOV, 3/4 from above
	var crowd: Array = [CharacterBuilder.build_aaron(), _ambient(1), P.call("cheeto", 1), CharacterBuilder.build_person(POLICE[0], POLICE[1], POLICE[2]), _ambient(2)]
	await _shot("world_distance", crowd, false, Vector3(0, 3.2, 7.5), Vector3(0, 1.0, 0), 62.0, 1.6)
	print("model_refine_test: ", "OK" if fails == 0 else "FAILED")
	quit(1 if fails > 0 else 0)
