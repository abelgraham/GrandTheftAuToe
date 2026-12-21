extends SceneTree
## New game: shots of the start (Aaron's home) and the street outside.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var scene: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png(out + "/home.png")
	var player: Node3D = get_first_node_in_group("player")
	player.global_position = Vector3(-30, 0.1, -6.5)
	var rig: Node = player.get("cam_rig")
	if rig:
		rig.set("yaw", PI * 0.5)
	for i in 25:
		await process_frame
	root.get_texture().get_image().save_png(out + "/street.png")
	quit()
