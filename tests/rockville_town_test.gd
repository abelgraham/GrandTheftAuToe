extends SceneTree
## Headless: builds the world and checks Rockville's town centre: exactly one Stoney's (in Rockville, door facing
## Cross Street), the Co-op key, no collider on Cross/Main Street (9 m half width incl. sidewalks), the vacant
## Sauk Rapids storefront, and mesh/collider budgets. With an OUTDIR arg (virtual monitor) also takes screenshots.

var fails := 0

func ok(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  ") + m)
	if not c:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _rect(cs: CollisionShape3D) -> Rect2:
	var sh := cs.shape as BoxShape3D
	var t := cs.global_transform
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			var p := t * (Vector3(sx, 0, sz) * sh.size)
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	return Rect2(lo, hi - lo)

func _count(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for ch in n.get_children():
		c += _count(ch, cls)
	return c

func _run() -> void:
	var w := WorldBuilder.new()
	root.add_child(w)
	w.build(false)
	# exactly one Stoney's, in Rockville
	var stoneys: Array = w.find_children("Building_stoneys", "", true, false)
	ok(stoneys.size() == 1, "exactly one Building_stoneys node (%d)" % stoneys.size())
	var b := w.get_extra("stoneys") as WalkInBuilding
	ok(b != null and b == stoneys[0], "wb extra 'stoneys' is that node")
	if b:
		ok(b.global_position.distance_to(TownLayout.STONEYS_BUILDING) < 0.01, "Stoney's stands at STONEYS_BUILDING")
		ok(b.out.is_equal_approx(Vector3(-1, 0, 0)), "door faces west onto Cross Street")
		ok(b.global_position.x < TownLayout.ROCKVILLE_CROSS_X + 40.0 and b.global_position.x > TownLayout.ROCKVILLE_CROSS_X, "east of Cross Street")
		var d: Vector3 = b.local_to_world(b.anchors["door"])
		print("stoney's door anchor: ", d)
	var no_old := true
	for n in w.find_children("*Stoney*", "", true, false):
		no_old = no_old and n.global_position.x < 0.0
	ok(no_old, "no Stoney's node left in Sauk Rapids")
	var old_bldg := w.get_node_or_null("VacantStorefront")
	ok(old_bldg != null and absf(old_bldg.global_position.z - TownLayout.FORMER_STONEYS_LOT.z) < 0.01, "vacant storefront fills the former Stoney's lot")
	# Co-op
	var coop := w.get_extra("rockville_coop") as WalkInBuilding
	ok(coop != null and coop.global_position.distance_to(TownLayout.ROCKVILLE_COOP) < 0.01, "Co-op walk-in building at ROCKVILLE_COOP")
	if coop:
		ok(coop.anchors.has("counter") and coop.anchors.has("clerk"), "Co-op publishes counter and clerk anchors")
		print("coop door anchor: ", coop.local_to_world(coop.anchors["door"]))
	# nothing solid in the roadway
	var cross := Rect2(TownLayout.ROCKVILLE_CROSS_X - 9.0, -50.0, 18.0, 108.0)
	var main := Rect2(-520.0, TownLayout.ROCKVILLE_Z - 9.0, 200.0, 18.0)
	var area := Rect2(-560.0, -98.0, 240.0, 196.0)
	var n := 0
	var bad := 0
	for cs: CollisionShape3D in w.find_children("*", "CollisionShape3D", true, false):
		if not cs.shape is BoxShape3D:
			continue
		var r := _rect(cs)
		if not area.encloses(r) or r.size.x > 120.0 or r.size.y > 120.0:
			continue
		if r.size.x < 0.5 and r.size.y < 0.5:
			continue   # sidewalk lamp/sign posts belong to the road builders
		var pn := String(cs.get_parent().name)
		n += 1
		if r.grow(-0.05).intersects(cross) or r.grow(-0.05).intersects(main):
			print("FAIL  collider in road: ", cs.get_parent().get_path(), " ", r)
			bad += 1
	ok(bad == 0 and n > 80, "no collider in Cross/Main Street (%d checked, %d bad)" % [n, bad])
	var mm := _count(w, "MultiMeshInstance3D")
	var mi := _count(w, "MeshInstance3D")
	print("MultiMeshInstance3D: ", mm, "  MeshInstance3D: ", mi, "  colliders: ", _count(w, "CollisionShape3D"), "  nodes: ", _count(w, "Node"))
	var rock := 0
	for m in w.get_children():
		if m.has_meta("rockville"):
			rock += 1
	print("Rockville batches: ", rock)
	ok(rock > 0 and rock < 80, "Rockville batched into <80 multimeshes (%d)" % rock)
	print("rockville_town_test: ", "OK" if fails == 0 else "FAILED")
	var args := OS.get_cmdline_user_args()
	if args.size() == 0:
		quit(1 if fails else 0)
		return
	await _shots(w, args[0])
	quit(1 if fails else 0)

func _shots(w: Node, out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	cam.fov = 70
	cam.far = 500
	root.add_child(cam)
	var views := {
		"centre": [Vector3(-400, 14, 4), Vector3(-450, 2, 30)],
		"centre_south": [Vector3(-440, 9, 70), Vector3(-440, 2, 24)],
		"stoneys_from_cross": [Vector3(-445, 3.5, 6), Vector3(-415, 2.2, 6)],
		"stoneys_aerial": [Vector3(-436, 14, -14), Vector3(-416, 1, 6)],
		"main_west": [Vector3(-452, 5, 26), Vector3(-505, 6, 20)],
		"main_south_side": [Vector3(-500, 8, 14), Vector3(-475, 3, 40)],
		"square": [Vector3(-438, 8, 33), Vector3(-418, 2, 46)],
		"homes_east": [Vector3(-410, 6, 20), Vector3(-350, 3, 8)],
		"farms": [Vector3(-522, 7, 24), Vector3(-546, 4, 10)],
		"cross_homes": [Vector3(-440, 6, 40), Vector3(-440, 3, -30)],
		"water_tower": [Vector3(-452, 5, 0), Vector3(-470, 18, -34)],
		"sauk_vacant": [Vector3(176, 5, -34), Vector3(198, 3, -34)],
	}
	for k in views:
		cam.position = views[k][0]
		cam.look_at(views[k][1])
		for i in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
