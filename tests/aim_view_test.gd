extends SceneTree
## Aim view screenshot: hold right mouse with a gun and check the reticle is not on Aaron's head.
##   ~/.local/bin/gta-virtual-test -s tests/aim_view_test.gd -- OUT_DIR
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	root.get_node("Missions").abort()
	var p: Node = g.player
	root.get_node("SaveManager").arsenal.clear()
	p.grant_weapon("mitten_popper", 10)
	p.equip("mitten_popper")
	p.teleport_to(Vector3(20, 0.1, 0))
	g.cam_rig.yaw = 1.0
	Input.action_press("aim")
	var t := 0.0
	while g.cam_rig._aim_k < 0.98 and t < 20.0:
		await create_timer(0.1).timeout
		t += 0.1
	await create_timer(0.8).timeout
	var cam: Camera3D = g.cam_rig.cam
	var sp := cam.unproject_position(p.global_position + Vector3(0, 1.6, 0))
	var c := root.get_visible_rect().size * 0.5
	print("head screen pos %s, centre %s, distance %.0f px" % [sp, c, sp.distance_to(c)])
	var ok := sp.distance_to(c) > 60.0
	print(("PASS  " if ok else "FAIL  ") + "reticle is clear of Aaron's head")
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "/aim_view.png")
	Input.action_release("aim")
	print("RESULT: %d failure(s)" % (0 if ok else 1))
	quit(0 if ok else 1)
