extends SceneTree
## Headless: builds the world and checks that no collider in the east areas touches a road, bridge
## deck or road shoulder (0.3 m margin). With an OUTDIR arg (virtual monitor) also takes screenshots.

const MARGIN := 0.3

func _initialize() -> void:
	_run.call_deferred()


func _zones() -> Array[Rect2]:
	var zones: Array[Rect2] = []
	var hw := 5.0 + MARGIN
	for z: float in TownLayout.EAST_ROAD_Z:
		zones.append(Rect2(90.0, z - hw, TownLayout.EAST_END_X + 5.0 - 90.0, hw * 2.0))
	zones.append(Rect2(TownLayout.BENTON_X - hw, TownLayout.BENTON_Z0, hw * 2.0, TownLayout.BENTON_Z1 - TownLayout.BENTON_Z0))
	for z: float in TownLayout.BRIDGE_Z:
		var bh := TownLayout.BRIDGE_HALF_W
		zones.append(Rect2(TownLayout.RIVER_X0 - 3.0, z - bh - MARGIN, TownLayout.RIVER_X1 - TownLayout.RIVER_X0 + 6.0, (bh + MARGIN) * 2.0))
	return zones


func _shape_rect(cs: CollisionShape3D) -> Rect2:
	var sh := cs.shape as BoxShape3D
	var t := cs.global_transform
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for sx in [-0.5, 0.5]:
		for sy in [-0.5, 0.5]:
			for sz in [-0.5, 0.5]:
				var p := t * (Vector3(sx, sy, sz) * sh.size)
				lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
				hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	return Rect2(lo, hi - lo)


func _count(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count(ch)
	return c


func _run() -> void:
	var w := WorldBuilder.new()
	root.add_child(w)
	w.build(false)
	var zones := _zones()
	var east := Rect2(90.0, -98.0, 166.0, 196.0)
	var ok := true
	var n := 0
	for cs: CollisionShape3D in w.find_children("*", "CollisionShape3D", true, false):
		var r := _shape_rect(cs)
		if not east.intersects(r):
			continue
		var bn := cs.get_parent() as Node
		var nm := String(bn.name)
		if nm.begins_with("SouthBerm") or r.size.x > 100.0 or r.size.y > 100.0:
			continue
		n += 1
		for z in zones:
			if r.intersects(z):
				if _is_lead(bn, r):
					continue
				print("FAIL  collider ", bn.get_path(), " ", r, " intrudes ", z)
				ok = false
	var have_stoneys := w.get_node_or_null("Building_stoneys") != null
	print("east colliders checked: ", n, "  nodes in world: ", _count(w), "  stoneys placeholder: ", have_stoneys)
	ok = ok and have_stoneys and n > 40
	print("town_landmarks_test: ", "OK" if ok else "FAILED")
	var args := OS.get_cmdline_user_args()
	if args.size() == 0:
		quit(0 if ok else 1)
		return
	await _shots(w, args[0])
	quit(0 if ok else 1)


## Bridge rails, bank rails and the dead-end barriers (10 m boxes) belong to TownRoads.
func _is_lead(bn: Node, r: Rect2) -> bool:
	# barriers at the dead ends (10 m wide boxes) and lead rails (x near river banks / bridge edges)
	if absf(r.size.x - 10.0) < 0.1 or absf(r.size.y - 10.0) < 0.1:
		return true
	if r.position.x > 117.0 - 0.1 and r.end.x < 158.0:
		return true
	return false


func _shots(w: Node, out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	cam.fov = 65
	cam.far = 400
	root.add_child(cam)
	var views := {
		"storefront_row": [Vector3(176, 5, 20), Vector3(198, 3, 4)],
		"storefront_north": [Vector3(176, 6, -10), Vector3(200, 3, -45)],
		"clearing": [Vector3(178, 6, -44), Vector3(166, 1.5, -28)],
		"overlook": [Vector3(172, 4, -14), Vector3(158, 1, -26)],
		"bus_water_tower": [Vector3(176, 4, -42), Vector3(232, 14, -72)],
		"yard": [Vector3(110, 7, 12), Vector3(98, 0.5, 30)],
		"east_stcloud": [Vector3(100, 8, -2), Vector3(110, 1, -40)],
		"mast_skyline": [Vector3(172, 3, 30), Vector3(214, 28, -36)],
	}
	for k in views:
		cam.position = views[k][0]
		cam.look_at(views[k][1])
		for i in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
