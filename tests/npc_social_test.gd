extends SceneTree
## NPC interaction: talk with replies (scripted keys), shoving (scripted walking), idle habits, chats, reactions.
## Headless: godot --headless --path . -s tests/npc_social_test.gd
## Screenshots: ~/.local/bin/gta-virtual-test -s tests/npc_social_test.gd -- OUTDIR

var fails := 0
var g: Node
var outdir := ""
var S: GDScript   # loaded at run time: a static reference would compile before the autoloads exist


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _ped(pos: Vector3, mood: String, state := "idle") -> Node3D:
	var p: Node3D = load("res://scripts/actors/ped_npc.gd").new()
	p.role = "ped"
	p.npc_id = "t%d" % randi()
	p.look_seed = 4
	for i in 200:   # a name that hashes to the wanted temper
		p.display_name = "Pat %d" % i
		if S.temper(p) == mood:
			break
	p.position = pos
	g.actors.add_child(p)
	p.state = state
	return p


func _put_player(at: Vector3, look_at: Vector3) -> void:
	g.player.global_position = at
	g.player.velocity = Vector3.ZERO
	g.player.reset_physics_interpolation()
	var d := look_at - at
	g.player.cam_rig.yaw = atan2(-d.x, -d.z)
	g.player.model.rotation.y = g.player.cam_rig.yaw


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(2)


func _key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _shot(name: String, at: Vector3, focus: Vector3) -> void:
	if outdir == "":
		return
	var cam := Camera3D.new()
	g.add_child(cam)
	cam.fov = 45.0
	cam.global_position = at
	cam.look_at(focus)
	cam.make_current()
	for i in 6:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(outdir.path_join(name + ".png"))
	cam.queue_free()
	await process_frame


func _run() -> void:
	S = load("res://scripts/actors/ped_social.gd")
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		outdir = args[0]
		DirAccess.make_dir_recursive_absolute(outdir)
	GameConfig.start_mode = "new"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	root.get_node("Missions").abort()
	g.get_node("AmbientCrowd").enabled = false
	for p in get_nodes_in_group("ambient_peds"):
		p.queue_free()
	await _frames(5)
	var base := Vector3(-30, 0.1, -6.5)   # St. Cloud sidewalk

	if outdir != "":
		await _gallery(base)
		quit(0)
		return

	# --- talk, scripted E and number keys
	var a := _ped(base, "friendly")
	_put_player(base + Vector3(1.3, 0, 0), base)
	await _frames(30)
	await _tap("interact")
	check(a.has_node("TalkBox"), "E opens a conversation (prompt: %s)" % g.player.prompt)
	var box: Node = a.get_node_or_null("TalkBox")
	if box != null:
		check(box.menu.visible and box.menu._buttons.size() == 3, "three replies offered")
		await _shot("talk", base + Vector3(2.6, 1.9, 2.4), base + Vector3(0.5, 1.2, 0))
		var before: String = box.text
		await _key(KEY_1)
		check(box.answered and box.text != before, "key 1 gets an answer: %s" % box.text)
		await _frames(260)
		check(not a.has_node("TalkBox"), "conversation closes by itself")
	await _tap("interact")
	check(a.has_node("TalkBox"), "can talk again")
	_put_player(base + Vector3(9, 0, 0), base)
	await _frames(10)
	check(not a.has_node("TalkBox"), "walking away ends it")
	a.queue_free()

	# --- rude to a grumpy one: second time they shove back
	var gr := _ped(base, "grumpy")
	_put_player(base + Vector3(1.3, 0, 0), base)
	await _frames(20)
	S.reply(gr, 1)
	var x0: float = g.player.global_position.x
	S.reply(gr, 1)
	await _frames(20)
	check(g.player.global_position.x > x0 + 0.2, "grumpy shoves back after repeated rudeness (%s, %.2f -> %.2f)" % [S.temper(gr), x0, g.player.global_position.x])
	gr.queue_free()

	# --- shove by walking into them
	var s := _ped(base, "friendly")
	_put_player(base + Vector3(1.6, 0, 0), base)
	await _frames(30)
	var s0 := s.global_position
	Input.action_press("move_forward")
	await _frames(50)
	Input.action_release("move_forward")
	await _frames(5)
	check(s.has_meta("shoves"), "walking into a ped registers a shove")
	check(s0.distance_to(s.global_position) > 0.15, "the ped gives way (%.2f m)" % s0.distance_to(s.global_position))
	s.queue_free()

	# --- idle habits
	var h := _ped(base, "friendly")
	_put_player(base + Vector3(12, 0, 0), base)
	await _frames(10)
	for act in ["look", "watch", "phone", "smoke", "wave"]:
		S.start(h, act, 1.0, base + Vector3(3, 0, 1))
		await _frames(20)
		check(h.act == act, "habit %s runs" % act)
		await _shot("act_" + act, base + Vector3(1.4, 1.7, -2.8), base + Vector3(0, 1.0, 0))
		await _frames(60)
		check(h.act == "" and not h.model.has_node("Cig") or act == "smoke" and h.act == "", "habit %s ends cleanly" % act)
	h.queue_free()

	# --- bench
	var bench: Vector3 = S.BENCHES[0][0]
	var sitter := _ped(bench + Vector3(1.0, 0.1, -2.2), "friendly", "walk")
	await _frames(5)
	check(S.sit_on_bench(sitter, 8.0), "finds a bench")
	for i in 400:
		await physics_frame
		if sitter.act == "sit":
			break
	await _frames(30)
	check(sitter.act == "sit" and sitter.global_position.distance_to(bench) < 0.4, "sits on it (%s)" % sitter.act)
	await _shot("bench", bench + Vector3(2.2, 1.7, -2.6), bench + Vector3(0, 0.8, 0))
	S.stop(sitter)
	check(not sitter._cs.disabled and sitter.global_position.distance_to(bench) > 0.4, "stands up with collision back")
	sitter.queue_free()

	# --- two chat
	var c1 := _ped(base, "friendly", "walk")
	var c2 := _ped(base + Vector3(4, 0, 0), "grumpy", "walk")
	await _frames(5)
	S.pair(c1, c2, 8.0)
	await _frames(180)
	var gap := c1.global_position.distance_to(c2.global_position)
	check(c1.act == "chat" and c2.act == "chat" and gap < 1.7, "pair walks up and chats (gap %.2f)" % gap)
	check(c1.has_node("Bark") or c2.has_node("Bark"), "they say things")
	await _shot("pair", base + Vector3(2, 1.8, -3.6), base + Vector3(2, 1.0, 0))
	c1.scare(c1.global_position + Vector3(1, 0, 1), 1.0)
	await _frames(3)
	check(c1.act == "" and c2.act == "" and not c2.has_meta("partner"), "a scare breaks the chat up cleanly")
	c1.queue_free()
	c2.queue_free()

	# --- reactions by temper and severity
	check(S.reaction("friendly", 1, 5) == "gawk" and S.reaction("jumpy", 2, 5) == "flee" \
		and S.reaction("grumpy", 2, 5) == "yell" and S.reaction("friendly", 3, 4) == "cower", "reaction table")
	var f := _ped(base, "friendly", "walk")
	var j := _ped(base + Vector3(0, 0, -1.5), "jumpy", "walk")
	var m := _ped(base + Vector3(-2, 0, 0), "grumpy", "walk")
	_put_player(base + Vector3(15, 0, 0), base)
	await _frames(5)
	S.event(self, base + Vector3(4, 0, 0), 2)
	await _frames(10)
	check(f.act == "back" and j.state == "flee" and m.act == "gawk", "crash: %s / %s / %s" % [f.act, j.state, m.act])
	await _frames(30)
	await _shot("react_crash", base + Vector3(3, 2.2, -4.5), base + Vector3(-1, 1.0, 0))
	m.set_meta("react_at", 0)
	f.set_meta("react_at", 0)
	S.event(self, f.global_position + Vector3(3, 0, 0), 3)
	await _frames(20)
	check(f.act == "cower", "gunfire: friendly cowers (%s)" % f.act)
	await _shot("react_gun", f.global_position + Vector3(2.2, 1.6, -2.4), f.global_position + Vector3(0, 0.8, 0))
	await _frames(720)
	check(f.act == "" and f.state in ["walk", "idle"] and j.state in ["walk", "idle"] and m.act == "", "everybody recovers (%s/%s %s/%s %s/%s)" % [f.act, f.state, j.act, j.state, m.act, m.state])

	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


## Screenshot mode: poses only (software rendering is too slow to replay the whole test).
func _gallery(base: Vector3) -> void:
	_put_player(base + Vector3(1.3, 0, 0), base)
	var a := _ped(base, "friendly")
	await _frames(12)
	S.chat(a)
	await _frames(20)
	await _shot("talk", base + Vector3(2.8, 2.0, 2.8), base + Vector3(0.5, 1.1, 0))
	a.queue_free()
	_put_player(base + Vector3(20, 0, 0), base)
	var row: Array = []
	var acts := ["wave", "phone", "watch", "smoke", "cower"]
	for i in acts.size():
		var p := _ped(base + Vector3(-3.0 + i * 1.5, 0, 0), "friendly")
		p.model.rotation.y = 0.0
		row.append(p)
	await _frames(6)
	for i in acts.size():
		S.start(row[i], acts[i], 30.0)
		row[i].set_meta("react_at", 1 << 60)
	await _frames(30)
	await _shot("acts", base + Vector3(0, 2.0, -6.0), base + Vector3(0, 0.9, 0))
	for p in row:
		p.queue_free()
	var bench: Vector3 = S.BENCHES[0][0]
	var sitter := _ped(bench + Vector3(0.0, 0.1, -1.2), "friendly", "walk")
	await _frames(4)
	S.sit_on_bench(sitter, 8.0)
	for i in 90:
		await physics_frame
		if sitter.act == "sit":
			break
	await _frames(20)
	await _shot("bench", bench + Vector3(2.2, 1.7, -2.6), bench + Vector3(0, 0.8, 0))
