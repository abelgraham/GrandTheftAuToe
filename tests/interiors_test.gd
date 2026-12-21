extends SceneTree
## Story interiors: every building has a doorway a player-sized body can walk through from the street,
## rooms and inhabitants are built near the player and freed far away, the same on return, within caps.
## Screenshots:  gta-virtual-test -s tests/interiors_test.gd -- OUTDIR

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL  ", what)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Push a player-sized capsule from `a` to `b` with move_and_slide; returns where it ended.
func _walk(body: CharacterBody3D, a: Vector3, b: Vector3) -> Vector3:
	body.global_position = a
	await physics_frame
	for i in 240:
		var to := b - body.global_position
		to.y = 0.0
		if to.length() < 0.25:
			break
		body.velocity = to.normalized() * 4.0 + Vector3(0, -2.0, 0)
		body.move_and_slide()
		await physics_frame
	return body.global_position


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	WorldBuilder.story_bank = true
	WorldBuilder.story_interiors = true
	var game: Node3D = load("res://scripts/game.gd").new()
	root.add_child(game)
	await _frames(20)
	var it = game.world.interiors
	var player = game.player
	player.input_enabled = false
	root.get_node("Wanted").set("enabled", false)

	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	body.add_child(cs)
	game.add_child(body)

	if args.size() > 0:   # screenshot run: the software renderer is too slow to repeat the headless checks
		await _shots(game, it, args[0])
		quit(0)
		return

	var types := {}
	var walked := 0
	for s in it.sites:
		types[s["type"]] = int(types.get(s["type"], 0)) + 1
		var label := "%s '%s' at %s" % [s["type"], s["name"], s["pos"]]
		var start: Vector3 = it.door_point(s, 2.0)
		var goal: Vector3 = it.door_point(s, -1.8)
		var end: Vector3 = await _walk(body, start, goal)
		var ok: bool = it.inside(s, end) and Vector2(end.x - goal.x, end.z - goal.z).length() < 0.6
		_check(ok, "blocked doorway: " + label + " stopped at " + str(end))
		walked += 1 if ok else 0
	print("sites: ", it.sites.size(), "  doorway walkable: ", walked, "  types: ", types)
	body.queue_free()

	# lazy build / free, determinism, caps
	var max_npcs := 0
	var max_live := 0
	var inhabited := 0
	for s in it.sites:
		player.teleport_to(it.door_point(s, -1.2))
		for i in 6:
			it.update(player)
		await _frames(2)
		_check(s["node"] != null, "room not built at " + str(s["pos"]))
		var n: int = (s["npcs"] as Array).size()
		inhabited += 1 if n >= 1 else 0
		_check(n >= 1 and n <= 4, "inhabitants %d at %s %s" % [n, s["type"], s["pos"]])
		max_npcs = maxi(max_npcs, it.npc_count())
		max_live = maxi(max_live, it.live_sites().size())
	print("inhabited: ", inhabited, "/", it.sites.size(), "  max live npcs ", max_npcs, "  max live rooms ", max_live)
	_check(max_npcs <= it.MAX_NPCS, "npc cap")
	_check(max_live <= it.MAX_LIVE, "room cap")

	var a: Dictionary = it.sites[0]
	player.teleport_to(Vector3(0, 0, 0) if it.distance_to_site(a, Vector3.ZERO) > 40.0 else Vector3(-300, 0, 0))
	it.update(player)
	await _frames(3)
	_check(a["node"] == null, "room freed when far")
	_check((a["hide"] as Array).all(func(n: Node3D) -> bool: return n.visible), "facade restored")
	for s in it.sites:
		_check(s["node"] == null or it.distance_to_site(s, player.global_position) <= it.FREE_DIST, "far room left alive")
	var looks := []
	for round in 2:
		player.teleport_to(Vector3(-300, 0, 0))
		await _frames(10)
		player.teleport_to(it.door_point(a, -1.2))
		await _frames(30)
		var sig := ""
		for n in a["npcs"]:
			sig += "%s/%s/%d " % [n.display_name, n.pose, n.look_seed]
		var f := (a["node"] as Node).find_child("Furniture", true, false) as MeshInstance3D
		looks.append([sig, f.mesh.get_aabb()])
	# the head count depends on the shared cap, so compare who is there as far as both visits go
	var n0 := mini(str(looks[0][0]).length(), str(looks[1][0]).length())
	_check(str(looks[0][0]).left(n0) == str(looks[1][0]).left(n0) and looks[0][1] == looks[1][1], "same room on return")

	# walking in armed: hands up once, no police until aimed at
	var folk: Array = a["npcs"]
	_check(not folk.is_empty() and (folk[0] as Node).has_node("Bark"), "greeting line")
	player.grant_weapon("pistol", 20) if player.has_method("grant_weapon") else null
	if player.owns("pistol"):
		player.weapon_id = "pistol"
		await _frames(20)
		_check(folk.all(func(n) -> bool: return n.cowering), "hands up at gun")

	print("interiors_test: ", "OK" if fails == 0 else "FAILED (%d)" % fails)
	quit(0 if fails == 0 else 1)


func _shots(game: Node3D, it, out: String) -> void:
	var player = game.player
	player.weapon_id = "fists"
	DirAccess.make_dir_recursive_absolute(out)
	var cam := Camera3D.new()
	cam.fov = 80.0
	cam.near = 0.1
	game.add_child(cam)
	var done := {}
	for s in it.sites:
		var t: String = s["type"]
		var wanted := OS.get_cmdline_user_args().slice(1)
		if wanted.is_empty():
			wanted = PackedStringArray(["house", "diner", "shop", "church", "garage", "apartment"])
		if done.has(t) or not t in wanted:
			continue
		done[t] = true
		var xf: Transform3D = s["xf"]
		var hd: float = float(s["depth"]) * 0.5
		# from the street
		player.teleport_to(it.door_point(s, 3.0))
		await _frames(30)
		cam.global_position = xf * Vector3(2.5, 2.2, hd + 7.0)
		cam.look_at(xf * Vector3(0, 1.6, hd))
		cam.current = true
		await _frames(6)
		root.get_texture().get_image().save_png(out + "/" + t + "_street.png")
		# from just inside the door
		player.teleport_to(it.door_point(s, -0.8))
		await _frames(30)
		cam.global_position = xf * Vector3(float(s["door_off"]) + 0.3, 2.4, hd - 0.5)
		cam.look_at(xf * Vector3(0, 0.9, hd - 6.0))
		cam.current = true
		await _frames(6)
		root.get_texture().get_image().save_png(out + "/" + t + "_inside.png")
		# the real game camera
		cam.current = false
		game.cam_rig.cam.current = true
		game.cam_rig.yaw = atan2(float(s["out"].x), float(s["out"].z))
		await _frames(60)
		root.get_texture().get_image().save_png(out + "/" + t + "_gamecam.png")
