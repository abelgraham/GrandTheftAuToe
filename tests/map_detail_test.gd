extends SceneTree
## Headless: builds the world and checks the MapDetail props and road clearance.
## With an OUTDIR arg (virtual monitor) also renders the Emporium front and the z=24 lane.
func _initialize() -> void:
	_run.call_deferred()

func _count_bodies(n: Node) -> int:
	var c := 1 if n is CollisionObject3D else 0
	for ch in n.get_children():
		c += _count_bodies(ch)
	return c

func _run() -> void:
	StaticMerge.enabled = false   # this test inspects individual props
	var w := WorldBuilder.new()
	root.add_child(w)
	w.build(false)
	var md := w.get_node_or_null("MapDetail")
	var ok := md != null and _count_bodies(md) == 0 and md.get_child_count() > 10
	if md != null:
		ok = _clearance(md) and _roads_open(w) and ok
	print("map_detail_test: ", "OK" if ok else "FAILED")
	var args := OS.get_cmdline_user_args()
	if args.size() == 0:
		quit(0 if ok else 1)
		return
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.65, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 60
	root.add_child(cam)
	var views := {
		"emporium_front": [Vector3(-13, 3.5, 2.0), Vector3(-13, 0.5, 13)],
		"service_lane": [Vector3(-56, 5, 30), Vector3(-36, 0, 24)],
		"hut_lot": [Vector3(-10, 4, -8), Vector3(-10, 0.5, -20)],
	}
	for k in views:
		cam.position = views[k][0]
		cam.look_at(views[k][1])
		for i in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	quit(0 if ok else 1)

## Include visible props without physics bodies. Inspect complete world-space bounds
## rather than testing pivots, which can leave half a bench in a traffic lane.
func _clearance(detail: Node) -> bool:
	var zones: Array[Rect2] = []
	var half := WorldBuilder.ROAD_W * 0.5 + 0.5
	for x in WorldBuilder.X_LINES:
		zones.append(Rect2(x - half, -90, half * 2.0, 155))
	for z in WorldBuilder.Z_LINES:
		zones.append(Rect2(-90, z - half, 180, half * 2.0))
	zones.append(Rect2(-55.5, 21.95, 34.5, 4.1))
	zones.append(Rect2(-18.7, 7.3, 10.4, 5.4))
	zones.append(Rect2(-14.2, -20.7, 7.9, 5.4))
	for shop in GameConfig.BUILDINGS.values():
		var door: Vector3 = shop["door"]
		zones.append(Rect2(door.x - 1.6, door.z - 2.0, 3.2, 4.0))
	var ok := true
	var count := 0
	for mesh: MeshInstance3D in detail.find_children("*", "MeshInstance3D", true, false):
		var aabb: AABB = mesh.global_transform * mesh.get_aabb()
		if aabb.end.y < 0.2:  # painted ground
			continue
		count += 1
		var box := Rect2(aabb.position.x, aabb.position.z, aabb.size.x, aabb.size.z)
		for zone in zones:
			if box.intersects(zone):
				print("FAIL  prop ", mesh.get_path(), " at ", box, " blocks ", zone)
				ok = false
	print("Checked ", count, " raised meshes against ", zones.size(), " lanes, bays and doors")
	return ok and count > 0

func _roads_open(world: Node) -> bool:
	# The intentional end-of-road barriers are beyond the through-lanes.
	var lanes: Array[Rect2] = []
	for x in WorldBuilder.X_LINES:
		lanes.append(Rect2(x - 5, -85, 10, 150))
	for z in WorldBuilder.Z_LINES:
		lanes.append(Rect2(-85, z - 5, 170, 10))
	var bounds: Array[AABB] = []
	for node: CollisionShape3D in world.find_children("*", "CollisionShape3D", true, false):
		if node.get_parent() is StaticBody3D and node.shape is BoxShape3D:
			bounds.append(node.global_transform * AABB(-node.shape.size / 2, node.shape.size))
	for pile in get_nodes_in_group("plow_berms"):
		if pile is VisualInstance3D:
			bounds.append(pile.global_transform * pile.get_aabb())
		else:
			for part: VisualInstance3D in pile.find_children("*", "VisualInstance3D", true, false):
				bounds.append(part.global_transform * part.get_aabb())
	var ok := true
	for b in bounds:
		if b.end.y <= 0.2 or b.position.y >= 3.0:
			continue
		for lane in lanes:
			if lane.intersects(Rect2(b.position.x, b.position.z, b.size.x, b.size.z)):
				print("FAIL  road obstruction ", b)
				ok = false
	print("Scanned ", bounds.size(), " world bounds against ", lanes.size(), " roads")
	return ok
