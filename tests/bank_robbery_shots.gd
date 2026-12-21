extends SceneTree
## Screenshot set for the credit union heist (lobby, robbery in progress, vault, getaway).
##   ~/.local/bin/gta-virtual-test -s tests/bank_robbery_shots.gd -- OUT_DIR
var g
var p
var b
var bj


func _initialize() -> void:
	_run.call_deferred()


func _shot(out: String, name: String) -> void:
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _at(local: Vector3, yaw := 0.0) -> void:
	p.teleport_to(b.local_to_world(local + Vector3(0, 0.1, 0)))
	g.cam_rig.yaw = yaw
	p.model.rotation.y = yaw


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.8).timeout
	root.get_node("Missions").abort()
	p = g.player
	bj = g.bank_job
	b = bj.bank
	p.grant_weapon("mitten_popper", 40)
	p.equip("mitten_popper")
	if OS.get_cmdline_user_args().size() > 1:   # only the getaway frame
		await _getaway(out)
		quit()
		return
	# exterior from the street
	p.teleport_to(b.local_to_world(Vector3(3, 0.1, 17.0)))
	g.cam_rig.yaw = 0.0
	p.model.rotation.y = 0.0
	await _shot(out, "a_exterior")
	# robbery in progress: tellers covered, drawers open, customers down, guard drawn
	_at(Vector3(0, 0, 6.0))
	await create_timer(0.5).timeout
	bj._announce_it.trigger()
	for t in bj._tellers:
		t["alarm_t"] = 999.0
		t["threat"] = 5.0
		t["state"] = "comply"
		t["up_t"] = 0.0
		bj._pose(t["n"], "hands_up")
	bj._guard["react_t"] = 999.0
	await create_timer(2.5).timeout
	_at(Vector3(-2.5, 0, 2.6))
	var t1: Node3D = bj._tellers[1]["n"]
	var d: Vector3 = t1.global_position - p.global_position
	g.cam_rig.yaw = atan2(-d.x, -d.z)
	p.model.rotation.y = g.cam_rig.yaw
	Input.action_press("aim")
	await create_timer(0.6).timeout
	await _shot(out, "b_robbery")
	Input.action_release("aim")
	# the alarm going, guard covered, seen from the doorway
	bj._guard["state"] = "surrender"
	bj._pose(bj._guard["n"], "hands_up")
	bj._loud_alarm("shots")
	_at(Vector3(2.0, 0, 7.5), PI)
	await create_timer(0.7).timeout
	await _shot(out, "c_alarm_guard")
	# vault
	bj._manager["state"] = "work"
	bj._open_vault()
	await create_timer(1.8).timeout
	_at(Vector3(5.7, 0, -3.8))
	g.cam_rig.yaw = 0.0
	p.model.rotation.y = 0.0
	await _shot(out, "d_vault")
	await _getaway(out)
	quit()


func _getaway(out: String) -> void:
	# out the front with the alarm and the police
	_at(Vector3(6, 0, 16.0), 0.0)
	bj.loud = true
	bj._alarm(true)
	root.get_node("Wanted").commit_crime("robbery", b.global_position, true, "the silent alarm")
	await create_timer(7.0).timeout
	g.cam_rig.yaw = 0.0
	await _shot(out, "e_getaway")
