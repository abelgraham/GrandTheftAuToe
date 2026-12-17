extends SceneTree
## Oz distractions with the real F key: the Past Due lookout still works, and Oz can draw ONE
## on-foot officer away locally, who then resumes the chase. Distracted officers arrest nobody.
##   ~/.local/bin/gta-virtual-test -s tests/oz_distract_test.gd -- OUT_DIR   (OUT_DIR optional)
var fails := 0
var out := ""
var W: Node
var M: Node
var g: Node
var busted := 0
const HERE := Vector3(20, 0.1, 0)


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	if out.is_empty():
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _tap(action: String) -> void:
	Input.action_press(action)
	await create_timer(0.2).timeout
	Input.action_release(action)
	await create_timer(0.1).timeout


func _until(cond: Callable, timeout: float) -> float:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return t


func _officer(pos: Vector3) -> Node:
	g.spawn_officer(pos)
	var os := get_nodes_in_group("officers")
	var o: Node = os[os.size() - 1]
	o.global_position = pos
	o.reset_physics_interpolation()
	await physics_frame
	await physics_frame
	return o


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	W = root.get_node("Wanted")
	M = root.get_node("Missions")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	M.abort()
	W.busted.connect(func() -> void: busted += 1)
	await _lookout()
	await _officers()
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


func _lookout() -> void:
	print("--- A: Past Due lookout distraction still works")
	W.reset()
	g.lookout.reset_state()
	g.player.teleport_to(GameConfig.loc("lookout") + Vector3(6, 0.1, 0))
	g.dog.place_near(g.player.global_position)
	await create_timer(0.5).timeout
	check(not g.lookout.is_distracted(), "lookout starts attentive")
	await _tap("oz_distract")
	check(g.dog.mode == g.dog.Mode.TASK and g.dog._task_target == g.lookout, "F sends Oz after the lookout (no police around)")
	var t: float = await _until(func(): return g.lookout.is_distracted(), 14.0)
	check(g.lookout.is_distracted(), "lookout is distracted by Oz (%.1fs)" % t)
	check(g.dog._task_lure == GameConfig.loc("lure"), "Oz leads him to the original lure spot")
	await _shot("1_lookout")
	g.lookout.reset_state()
	g.dog.mode = g.dog.Mode.FOLLOW
	g.dog._task_target = null


func _officers() -> void:
	print("--- B: Oz draws one officer away")
	W.reset()
	W.enabled = false   # hold heat and pursuit by hand; no arrests or extra units
	g.lookout.global_position = Vector3(-40, 0, -40)   # keep the lookout out of range of F
	g.player.teleport_to(HERE)
	g.dog.place_near(HERE)
	await create_timer(0.4).timeout
	W._set_heat(1)
	var near: Node = await _officer(Vector3(20, 0.1, -10))
	var far: Node = await _officer(Vector3(46, 0.1, -8))
	W.report_sighting(HERE)
	var pre_near := _flat(near.global_position, HERE)
	var pre_far := _flat(far.global_position, HERE)
	await create_timer(0.5).timeout
	check(near.state == "chase" and far.state == "chase", "both officers are chasing Aaron")
	await _tap("oz_distract")
	check(g.dog.mode == g.dog.Mode.TASK and g.dog._task_target == near, "F sends Oz at the nearest officer")
	var t: float = await _until(func(): return near.is_distracted(), 12.0)
	check(near.is_distracted(), "officer is distracted by Oz's bark (%.1fs)" % t)
	check(g.dog._task_lure.distance_to(near.global_position) > 3.0 and _flat(g.dog._task_lure, HERE) > _flat(near.global_position, HERE) - 1.0, "the lure is away from Aaron")
	var d0 := _flat(near.global_position, HERE)
	var far_d0 := _flat(far.global_position, HERE)
	var to: Vector3 = near.global_position - HERE
	g.cam_rig.yaw = atan2(-to.x, -to.z)   # look at the distracted officer and Oz
	await create_timer(1.6).timeout
	await _shot("2_distracted")
	g.cam_rig.yaw = 0.0
	await create_timer(1.0).timeout
	var d1 := _flat(near.global_position, HERE)
	check(near.state == "distracted" and d1 > d0 - 0.5, "distracted officer does not close in on Aaron (%.1f -> %.1f m)" % [d0, d1])
	check(_flat(near.global_position, g.dog._task_lure) < _flat(near.global_position, HERE), "he is following the lure, not Aaron")
	check(far.state == "chase" and _flat(far.global_position, HERE) < far_d0 - 3.0, "the other officer is unaffected and keeps coming (%.1f -> %.1f m)" % [far_d0, _flat(far.global_position, HERE)])
	check(W.heat == 1 and W.state == W.State.PURSUIT, "heat and pursuit are unchanged")
	# a second F during the cooldown cannot lock the same officer
	await _tap("oz_distract")
	# the distraction ends on its own and the chase resumes
	await _until(func(): return near.state == "chase", GameConfig.OFFICER_DISTRACT_TIME + 6.0)
	check(near.state == "chase", "distraction ends and the officer resumes pursuit")
	check(near._distract_cd > 0.0 and not near.can_be_distracted(), "cooldown stops him being distracted again straight away")
	var back0 := _flat(near.global_position, HERE)
	await create_timer(2.0).timeout
	check(_flat(near.global_position, HERE) < back0 - 1.5, "he heads back at Aaron (%.1f -> %.1f m)" % [back0, _flat(near.global_position, HERE)])
	await _until(func(): return g.dog.mode == g.dog.Mode.FOLLOW, 8.0)
	check(g.dog.mode == g.dog.Mode.FOLLOW, "Oz returns to following Aaron")
	await _tap("oz_distract")
	check(g.dog._task_target != near, "pressing F again does not re-target the cooling-down officer")
	g.dog.mode = g.dog.Mode.FOLLOW
	g.dog._task_target = null
	# distracted officers arrest nobody
	print("--- C: a distracted officer makes no arrest")
	W.reset()
	for u in get_nodes_in_group("police_units"):
		u.free()
	W.enabled = true
	W._set_heat(1)
	W.report_sighting(HERE)
	var adj: Node = await _officer(HERE + Vector3(0, 0, -1.0))
	adj.distract(null, HERE + Vector3(0, 0, -1.0), 30.0)   # busy and standing right next to Aaron
	check(adj.is_distracted(), "officer next to Aaron is distracted")
	adj.set_physics_process(false)
	busted = 0
	await create_timer(GameConfig.ARREST_TIME_FOOT + 1.5).timeout
	check(busted == 0 and W.arrest_progress == 0.0, "no arrest while he is distracted (progress %.2f)" % W.arrest_progress)
	adj.state = "chase"   # control: the same officer, no longer distracted, does arrest
	await _until(func(): return busted > 0, 4.0)
	check(busted >= 1, "control: the same officer arrests once he is back on duty")
