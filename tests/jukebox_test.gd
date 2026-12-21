extends SceneTree
## The jukebox exists in Stoney's, plays on demand and stops.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await physics_frame
	var box: Node = scene.find_child("Jukebox", true, false)
	var ok := box != null
	if ok:
		box.toggle()
		await physics_frame
		var player: Node3D = get_first_node_in_group("player")
		ok = box._player.stream != null and box._player.stream.get_length() > 100.0
		print("stream seconds ", box._player.stream.get_length() if box._player.stream else 0.0)
		box.toggle()
		ok = ok and not box.playing()
	print("RESULT: %d failure(s)" % (0 if ok else 1))
	quit(0 if ok else 1)
