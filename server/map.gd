extends SceneTree
# Export static collision footprints for the headless simulation.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world = load("res://scripts/world/world_builder.gd").new()
	root.add_child(world)
	world.build()
	var boxes := []
	for node in world.find_children("*", "CollisionShape3D", true, false):
		if node.disabled or not node.get_parent() is StaticBody3D:
			continue
		var box: AABB = node.global_transform * node.shape.get_debug_mesh().get_aabb()
		if box.end.y < 0.55 or box.position.y > 1.8:
			continue
		boxes.append([box.position.x, box.position.z, box.end.x, box.end.z])
	var file := FileAccess.open("res://server/map.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(boxes, "", false, false))
	file.close()
	print("Exported ", boxes.size(), " collision footprints")
	quit()
