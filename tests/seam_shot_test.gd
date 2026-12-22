extends SceneTree
## Looks across the St. Cloud / Rockville seam, from the road and from above; lists big meshes near x = -100.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var w: Node3D = load("res://scripts/world/world_builder.gd").new()
	root.add_child(w)
	load("res://scripts/gfx/static_merge.gd").set("enabled", false)
	w.build(false)
	for n in w.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		if b.position.x < -85.0 and b.end.x > -125.0 and b.size.y > 2.0 and maxf(b.size.x, b.size.z) > 15.0:
			print("BIG ", b.position.snappedf(0.1), " size ", b.size.snappedf(0.1), " ", mi.get_parent().name, "/", mi.name)
	var cam := Camera3D.new()
	cam.fov = 70
	cam.far = 600.0
	w.add_child(cam)
	cam.make_current()
	for shot in [["road", Vector3(-70, 3.0, 0), Vector3(-130, 2.0, 0)], ["high", Vector3(-55, 45, 45), Vector3(-115, 0, -5)]]:
		cam.position = shot[1]
		cam.look_at(shot[2])
		for f in 15:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
	quit()
