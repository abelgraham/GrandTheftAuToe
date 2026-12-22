extends SceneTree
## Ground-level views across the St. Cloud / Rockville seam in the real game.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var scene: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 15:
		await process_frame
	scene.get("hud").visible = false
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 400.0
	scene.add_child(cam)
	cam.make_current()
	for shot in [["east_of", Vector3(-60, 6, -30), Vector3(-130, 2, -30)], ["south", Vector3(-70, 6, 30), Vector3(-140, 2, 30)],
			["west_of", Vector3(-150, 6, 0), Vector3(-80, 2, 0)]]:
		cam.global_position = shot[1]
		cam.look_at(shot[2])
		for i in 8:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
	quit()
