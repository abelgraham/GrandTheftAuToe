extends SceneTree
## Looks at Stoney's doorway and one house doorway, outside and in.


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
	var bar: Node3D = scene.get("world").get_extra("stoneys")
	var cam := Camera3D.new()
	cam.fov = 60
	scene.add_child(cam)
	cam.make_current()
	scene.get("hud").visible = false
	var d: float = bar.size.y * 0.5
	for shot in [["front", Vector3(1.6, 2.0, d + 5.0)], ["inside", Vector3(-1.0, 2.2, d - 5.0)]]:
		cam.global_position = bar.to_global(shot[1])
		cam.look_at(bar.to_global(Vector3(0, 1.3, d)))
		for i in 12:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
	quit()
