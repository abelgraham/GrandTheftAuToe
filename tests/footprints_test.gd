extends SceneTree
## Walking outdoors must stamp footprints.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await physics_frame
	var p: Node3D = get_first_node_in_group("player")
	Input.action_press("move_forward")
	for i in 240:
		await physics_frame
	Input.action_release("move_forward")
	var node: Node = p.model.get_node_or_null("Footprints")
	var field := scene.find_child("FootprintField", true, false) as MultiMeshInstance3D
	var count := field.multimesh.visible_instance_count if field else 0
	print("player at ", p.global_position.snappedf(0.1), " model meta skinned=", p.model.get_meta("skinned", false), " node=", node != null, " prints=", count)
	if field:
		print("first print ", field.multimesh.get_instance_transform(0).origin.snappedf(0.001))
	print("RESULT: %d failure(s)" % (0 if count >= 8 else 1))
	quit(0 if count >= 8 else 1)
