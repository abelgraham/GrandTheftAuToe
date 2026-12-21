extends SceneTree
## In-game shots: walk Aaron across the snow, check footprints exist, save screenshots.
## gta-virtual-test -s tests/street_shots_test.gd -- OUTDIR


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var scene: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 40:
		await process_frame
	var player: Node3D = get_first_node_in_group("player")
	var start := player.global_position
	print("trace spawn ", start.snappedf(0.01), " floor=", player.is_on_floor())
	for leg in [["move_forward", 100], ["move_left", 110], ["move_back", 90]]:
		Input.action_press(leg[0])
		for i in int(leg[1]):
			await physics_frame
			if i % 20 == 0:
				print("trace ", leg[0], " ", i, " ", player.global_position.snappedf(0.01), " floor=", player.is_on_floor(), " in_car=", player.in_vehicle != null)
		Input.action_release(leg[0])
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out + "/walked.png")
	var field := scene.find_child("FootprintField", true, false) as MultiMeshInstance3D
	print("walked ", snappedf(start.distance_to(player.global_position), 0.1), " m, footprints ",
		field.multimesh.visible_instance_count if field else 0)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	cam.global_position = player.global_position + Vector3(2.2, 2.6, 3.2)
	cam.look_at(player.global_position + Vector3(0, 0.3, 0))
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(out + "/prints.png")
	quit()
