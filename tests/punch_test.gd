extends SceneTree
## Aaron's punch goes the way he faces: the fist visibly extends forward and the hit cone is in
## front. Eight facings, a target ahead plus decoys behind and beside. Also checks the old
## backwards pose (the bug) would have been caught.
##   ~/.local/bin/gta-virtual-test -s tests/punch_test.gd -- OUT_DIR     (OUT_DIR optional)
var fails := 0
var out := ""
var g: Node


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


## Fist position relative to the shoulder, projected on the facing direction (+ = in front).
func _reach(p: Node, fwd: Vector3) -> float:
	var parts: Dictionary = p.model.get_meta("parts")
	var shoulder: Vector3 = (parts["armR"] as Node3D).global_position
	var fist: Vector3 = (parts["elbowR"] as Node3D).to_global(Vector3(0, -0.34, 0))
	var d := fist - shoulder
	d.y = 0.0
	return d.dot(fwd)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	var MS := root.get_node("Missions")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	MS.abort()
	var p: Node = g.player
	var here := Vector3(0, 0.1, 0)
	p.teleport_to(here)
	await create_timer(0.6).timeout
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	for i in 8:
		var yaw := i * PI / 4.0
		p.model.rotation.y = yaw
		var fwd: Vector3 = p.facing_forward()
		check(fwd.is_equal_approx(Vector3(-sin(yaw), 0, -cos(yaw))), "%s: facing vector matches the model yaw" % names[i])
		var peds := {}
		for spec in [["ahead", fwd], ["behind", -fwd], ["left", fwd.rotated(Vector3.UP, PI / 2.0)], ["right", fwd.rotated(Vector3.UP, -PI / 2.0)]]:
			var ped = g._make_ped("t_%s_%d" % [spec[0], i], spec[0], "ped", here + (spec[1] as Vector3) * 1.2, Color.RED)
			ped.set_physics_process(false)
			peds[spec[0]] = ped
		await create_timer(0.1).timeout
		var hp0: float = peds["ahead"].hp
		var n: int = p.attack()
		check(n == 1 and peds["ahead"].hp < hp0, "%s: punch hits the target in front (hits=%d)" % [names[i], n])
		for k in ["behind", "left", "right"]:
			check(peds[k].hp == hp0, "%s: nothing hit %s" % [names[i], k])
		# sample the pose mid-swing, on the real physics path
		var best := -9.0
		for f in 20:
			await physics_frame
			if p._punch_t > 0.0:
				best = maxf(best, _reach(p, fwd))
		check(best > 0.45, "%s: fist extends forward of the shoulder (%.2f m)" % [names[i], best])
		for ped in peds.values():
			ped.queue_free()
		p._attack_cd = 0.0
		await create_timer(0.3).timeout
	# clean side views mid-swing: no decoys, camera beside Aaron, fist should point where his face does
	for ped in g.get_tree().get_nodes_in_group("pedestrians"):
		if str(ped.npc_id).begins_with("t_"):
			ped.queue_free()
	p.teleport_to(here)
	for i in [0, 2, 5]:
		p.model.rotation.y = i * PI / 4.0
		g.cam_rig.yaw = i * PI / 4.0 + PI / 2.0
		await create_timer(1.2).timeout
		for f in 4:
			p._punch_t = 0.125
			await physics_frame
		p._punch_t = 0.125
		await physics_frame
		p.set_physics_process(false)   # hold the pose: slow software rendering would run several ticks per frame
		await _shot("side_punch_%s" % names[i])
		p.set_physics_process(true)
	# control: the old pose (negative shoulder angle) puts the fist BEHIND him
	p.model.rotation.y = 0.0
	var parts: Dictionary = p.model.get_meta("parts")
	(parts["armR"] as Node3D).rotation.x = -1.5
	(parts["elbowR"] as Node3D).rotation.x = 0.0
	check(_reach(p, p.facing_forward()) < -0.4, "control: the old -1.5 pose lands behind (%.2f m), so this test would catch the bug" % _reach(p, p.facing_forward()))
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
