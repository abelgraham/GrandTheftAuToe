extends SceneTree
## Nothing tall may stand in Highway 23 between St. Cloud and Rockville.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var w: Node3D = load("res://scripts/world/world_builder.gd").new()
	root.add_child(w)
	w.build(false)
	var bad := 0
	for n in w.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var arrays_bad := false
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p := mi.global_transform * v
				if p.y > 9.0 and p.x < -100.0 and p.x > -320.0 and absf(p.z) < 6.0 and mi.get_aabb().size.y > 9.0:
					arrays_bad = true
					break
		if arrays_bad:
			bad += 1
			print("IN THE ROAD: ", mi.get_path())
	print("RESULT: %d failure(s)" % bad)
	quit(bad)
