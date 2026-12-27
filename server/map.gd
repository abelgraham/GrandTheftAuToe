extends SceneTree
# Export static collision footprints for the headless simulation.
# Optional: pass `-- /abs/out.json` to write elsewhere (used by server/test_collision.py).
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var builder = load("res://scripts/world/world_builder.gd")
	builder.story_interiors = true   # online is walk-in too: welcome.interiors tells the client to build the same walls
	var world = builder.new()
	root.add_child(world)
	world.build()
	var boxes := []
	for node in world.find_children("*", "CollisionShape3D", true, false):
		if node.disabled or not node.get_parent() is StaticBody3D or not node.get_parent().collision_layer & 1:   # walker-only sign posts stay client-side
			continue
		var box: AABB = node.global_transform * node.shape.get_debug_mesh().get_aabb()
		if box.end.y < 0.55 or box.position.y > 1.8:
			continue
		boxes.append([box.position.x, box.position.z, box.end.x, box.end.z])
	var user_args := OS.get_cmdline_user_args()
	var out: String = user_args[0] if user_args.size() > 0 else "res://server/map.json"
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string(JSON.stringify(boxes, "", false, false))
	file.close()
	print("Exported ", boxes.size(), " collision footprints")
	quit()
