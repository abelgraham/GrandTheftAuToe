extends SceneTree
## Screenshot of Stoney's jukebox from the middle of the bar.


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
	var box: Node3D = scene.find_child("Jukebox", true, false)
	var cam := Camera3D.new()
	cam.fov = 60
	scene.add_child(cam)
	cam.global_position = box.to_global(Vector3(0.9, 1.6, 3.0))
	cam.look_at(box.to_global(Vector3(0, 1.0, 0)))
	cam.make_current()
	scene.get("hud").visible = false
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png(out + "/jukebox.png")
	# Johnny's house: walk the player to the door so the room and Digger are built, then look inside
	var rooms: Node = scene.find_child("*Interiors*", true, false)
	for n in scene.find_children("*", "Node", true, false):
		if n is Interiors:
			rooms = n
	for site: Dictionary in rooms.sites:
		if str(site["name"]) != "JOHNNY'S":
			continue
		var player: Node3D = get_first_node_in_group("player")
		player.call("teleport_to", rooms.door_point(site, 1.0))
		for i in 25:
			await process_frame
		var npc: Node3D = site["npcs"][0]
		var toward: Vector3 = rooms.door_point(site, -1.2) - npc.global_position
		toward.y = 0.0
		cam.global_position = npc.global_position + toward.normalized() * 2.6 + Vector3(0, 1.6, 0)
		cam.look_at(npc.global_position + Vector3(0, 0.9, 0))
		print("JOHNNY'S occupants ", (site["npcs"] as Array).size(), " ", npc.get("display_name"))
		for i in 8:
			await process_frame
		root.get_texture().get_image().save_png(out + "/digger.png")
	quit()
