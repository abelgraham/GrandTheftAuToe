extends SceneTree
## Aerial and ground shots of the compressed town (virtual monitor): ~/.local/bin/gta-virtual-test -s tests/town_overview_test.gd -- OUT
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.8).timeout
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.far = 900.0
	var shots := {
		"aerial": [Vector3(80, 330, 40), Vector3(80, 0, -10)],
		"veterans_west": [Vector3(80, 4, 8), Vector3(150, 2, 0)],
		"veterans_mid": [Vector3(137, 3.5, 7), Vector3(180, 2, -6)],
		"benton": [Vector3(186, 9, 40), Vector3(186, 2, -30)],
		"north_bridge": [Vector3(100, 4, -54), Vector3(160, 2, -60)],
	}
	for k in shots:
		cam.global_position = shots[k][0]
		cam.look_at(shots[k][1], Vector3.UP if k != "aerial" else Vector3(0, 0, -1))
		await create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		if out != "":
			DirAccess.make_dir_recursive_absolute(out)
			root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	quit()
