extends SceneTree
## St. Cloud props/buildings screenshots.  ~/.local/bin/gta-virtual-test -s tests/models_props_shot_test.gd -- OUT_DIR
func _initialize() -> void:
	_run.call_deferred()

func _count(n: Node) -> int:
	var c := 1 if n is MeshInstance3D or n is MultiMeshInstance3D else 0
	for ch in n.get_children():
		c += _count(ch)
	return c

func _shot(cam: Camera3D, out: String, name: String, pos: Vector3, look: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	print("shot %s: draw calls %d" % [name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(out)
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.8).timeout
	root.get_node("Missions").abort()
	print("MESHNODES ", _count(g))
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.fov = 65
	await _shot(cam, out, "b_pawn", Vector3(-24, 2.0, 1.5), Vector3(-30, 3.5, 8))
	await _shot(cam, out, "b_emporium", Vector3(-8, 2.0, 6), Vector3(-13, 3.5, 17))
	await _shot(cam, out, "b_radio", Vector3(-24, 2.0, -1), Vector3(-30, 4, -9))
	await _shot(cam, out, "b_hotel", Vector3(40, 3.0, 22), Vector3(45, 5, 27))
	await _shot(cam, out, "b_roof", Vector3(-24, 14, 2), Vector3(-30, 9, -10))
	await _shot(cam, out, "p_lamp_tree", Vector3(-4, 2.5, -2), Vector3(-8, 3.0, -6))
	await _shot(cam, out, "p_tree", Vector3(-44, 2.5, -44), Vector3(-52, 3, -52))
	await _shot(cam, out, "p_bench_lamp", Vector3(-5.5, 1.8, 10.5), Vector3(-8.5, 0.8, 15.8))
	await _shot(cam, out, "p_dumpster", Vector3(-45.0, 2.2, 8.0), Vector3(-50.0, 1.0, 12.0))
	await _shot(cam, out, "p_bus", Vector3(165, 2.5, -2), Vector3(159, 1.5, 4))
	quit()
