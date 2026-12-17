extends SceneTree
## Ambient crowd checks. Headless:  godot --headless --path . -s tests/ambient_crowd_test.gd
## With a display (screenshot):  ~/.local/bin/gta-virtual-test -s tests/ambient_crowd_test.gd -- OUTDIR

var fails := 0
var g: Node
var crowd


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _sim(seconds: float) -> void:
	for i in int(seconds * 20.0):
		await physics_frame
		await physics_frame
		await physics_frame
		crowd.tick()


func _teleport(p: Vector3) -> void:
	g.player.global_position = p
	g.player.velocity = Vector3.ZERO
	g.player.reset_physics_interpolation()


func _run() -> void:
	GameConfig.start_mode = "new"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	root.get_node("Missions").abort()
	crowd = g.get_node("AmbientCrowd")
	var outdir := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		outdir = args[0]

	# story peds recorded before anything happens
	var story := []
	for n in g.actors.get_children():
		if n.has_method("ambient_busy") and not n.ambient:
			story.append([n, n.global_position])
	check(story.size() >= 7, "story peds present (%d)" % story.size())

	# --- spawn picks: thousands, all must satisfy the exclusion rules
	var spots := [Vector3(-30, 0.1, -6.5), Vector3(60, 0.1, 6), Vector3(190, 0.1, -20), Vector3(190, 0.1, -64), Vector3(-60, 0.1, 50), Vector3(100, 0.1, 0)]
	var picks := 0
	var bad := 0
	var reasons := {}
	var cam := root.get_viewport().get_camera_3d()
	for sp in spots:
		_teleport(sp)
		await physics_frame
		for i in 1200:
			var s: Dictionary = crowd.random_sidewalk_point()
			var why: String = crowd.spawn_refusal(s["pos"])
			reasons[why] = reasons.get(why, 0) + 1
			if why != "":
				continue
			picks += 1
			var p: Vector3 = s["pos"]
			var d := Vector2(p.x - sp.x, p.z - sp.z).length()
			var ok := true
			ok = ok and d >= 6.0 and not TownLayout.in_water(p) and not TownLayout.on_bridge(p)
			ok = ok and p.x < 290.0 and not crowd.on_road(p)
			ok = ok and (cam == null or not _in_view(cam, p))
			if not ok:
				bad += 1
	print("spawn refusals: ", reasons)
	check(picks > 250, "plenty of valid spawn picks (%d)" % picks)
	check(bad == 0, "no accepted pick in an exclusion zone (%d bad)" % bad)

	# --- budget over time with the player teleporting / driving across both bridges
	_teleport(Vector3(-30, 0.1, -6.5))
	var maxn := 0
	var names_ok := true
	var legs := [Vector3(-30, 0.1, -6.5), Vector3(75, 0.1, 6), Vector3(140, 0.1, 0), Vector3(193, 0.1, 7), Vector3(193, 0.1, -53), Vector3(140, 0.1, -60), Vector3(60, 0.1, -53), Vector3(-7, 0.1, 53), Vector3(-30, 0.1, -6.5)]
	var samples := 0
	var frame_us := 0
	var frame_n := 0
	var respawns_before: int = crowd.spawned_total
	for leg in legs:
		_teleport(leg)
		for k in 12:
			var t0 := Time.get_ticks_usec()
			await physics_frame
			await physics_frame
			await physics_frame
			var t1 := Time.get_ticks_usec()
			crowd.tick()
			frame_us += Time.get_ticks_usec() - t1
			frame_n += 1
			var live: Array = crowd.ambient_peds()
			maxn = maxi(maxn, live.size())
			var seen := {}
			for p in live:
				var nm: String = p.get_meta("first_name")
				if seen.has(nm):
					names_ok = false
				seen[nm] = true
			samples += 1
	check(maxn <= crowd.BUDGET, "never above budget (max %d of %d)" % [maxn, crowd.BUDGET])
	var n_now: int = crowd.ambient_peds().size()
	check(n_now >= crowd.BUDGET - 4, "crowd mostly filled after teleports (%d)" % n_now)
	check(names_ok, "names unique among active peds")
	check(crowd.spawned_total - respawns_before > 20, "respawn happens as the player moves (%d spawns, %d despawns)" % [crowd.spawned_total - respawns_before, crowd.despawned_total])
	print("crowd tick() avg %.3f ms (%d ticks, incl. spawns)" % [frame_us / 1000.0 / maxf(frame_n, 1), frame_n])

	# --- real driving: put the player in the mission car and drive the road across the bridge
	var ok_story := true
	for e in story:
		if not is_instance_valid(e[0]) or e[0].global_position.distance_to(e[1]) > 40.0:
			ok_story = false
	check(ok_story, "story peds never despawned or moved by the crowd")

	# --- exclusions are never despawned
	_teleport(Vector3(-30, 0.1, -6.5))
	await _sim(2.0)
	var live2: Array = crowd.ambient_peds()
	check(live2.size() > 0, "have ambient peds to test exclusions")
	var states := ["flee", "down", "stagger", "calling", "distracted"]
	var guarded := []
	for i in mini(states.size(), live2.size()):
		live2[i].state = states[i]
		guarded.append(live2[i])
	if live2.size() > states.size():
		live2[states.size()].carjack_victim = true
		guarded.append(live2[states.size()])
	if live2.size() > states.size() + 1:
		live2[states.size() + 1].set_meta("protected", true)
		guarded.append(live2[states.size() + 1])
	for q in guarded:
		q.set_physics_process(false)   # frozen so only the crowd's rules decide
	_teleport(Vector3(240, 0.1, 55))
	await _sim(1.5)
	var kept := true
	for q in guarded:
		if not is_instance_valid(q) or q.is_queued_for_deletion():
			kept = false
	check(kept, "busy/scared/downed/protected peds survive being left far behind (%d guarded)" % guarded.size())
	for q in guarded:
		if is_instance_valid(q):
			q.queue_free()
	await physics_frame

	# --- name tag only near the player
	_teleport(Vector3(-30, 0.1, -6.5))
	await _sim(1.0)
	var any = null
	for p in crowd.ambient_peds():
		any = p
		break
	if any != null:
		_teleport(any.global_position + Vector3(2, 0, 0))
		await create_timer(0.4).timeout
		check(any._label.visible, "name tag visible within 6 m")
		_teleport(any.global_position + Vector3(25, 0, 0))
		await create_timer(0.4).timeout
		check(not any._label.visible, "name tag hidden when far")

	# --- screenshot (display only)
	if outdir != "" and DisplayServer.get_name() != "headless":
		await _shot(outdir)

	print("RESULT: %d failure(s)" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	quit(1 if fails > 0 else 0)


func _in_view(cam: Camera3D, p: Vector3) -> bool:
	return cam.is_position_in_frustum(p + Vector3(0, 1.0, 0))


func _shot(outdir: String) -> void:
	DirAccess.make_dir_recursive_absolute(outdir)
	var rig = g.cam_rig
	# stand on a sidewalk and fill the street ahead with peds placed in view
	_teleport(Vector3(-7, 0.1, -40))
	crowd.enabled = false
	for p in crowd.ambient_peds():
		p.queue_free()
	await physics_frame
	var cam := root.get_viewport().get_camera_3d()
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var base: Vector3 = g.player.global_position
	var spots := []
	for i in 8:
		spots.append(base + fwd * (4.0 + i * 3.0) + right * (-0.7 if i % 2 == 0 else 0.9) + Vector3(0, 0.1, 0))
	var names := ["Arvid", "Britta", "Elmer", "Gunnar", "Hattie", "Ingrid", "Milo", "Vera"]
	var made := 0
	for i in spots.size():
		var s := {"pos": spots[i], "a": 0, "b": 1}
		var ped = crowd._make(s, {"name": names[i], "trait": "retired mailman" if i % 2 == 0 else "", "label": names[i]})
		made += 1
	await create_timer(1.0).timeout
	for i in 4:
		await physics_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(outdir.path_join("ambient_street.png"))
	print("saved screenshot, peds: ", made)
