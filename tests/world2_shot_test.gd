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
	await _shot(cam, out, "downtown", Vector3(-6, 2.2, 20), Vector3(-30, 3, 8))
	await _shot(cam, out, "downtown2", Vector3(2, 3.0, -20), Vector3(-25, 3, -2))
	await _shot(cam, out, "residential", Vector3(-64, 2.2, -30), Vector3(-60, 3, -60))
	await _shot(cam, out, "road_down", Vector3(2, 6, 40), Vector3(0, 0, 5))
	await _shot(cam, out, "rockville", Vector3(150, 2.5, 0), Vector3(180, 3, 2))
	quit()
