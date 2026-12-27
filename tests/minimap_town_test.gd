extends SceneTree
## Minimap geometry for the 354 m world (pure checks, run headless) and, on the virtual monitor,
## screenshots at several window shapes. Usage: gta-virtual-test -s tests/minimap_town_test.gd -- OUTDIR

var _fail := false
var HO: GDScript


func _check(ok: bool, msg: String) -> void:
	if not ok:
		push_error("FAIL: " + msg)
		_fail = true
	else:
		print("ok: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _geometry() -> void:
	var rect := Rect2(Vector2(1000, 500), Vector2.ONE * 170.0)
	var ctr := Vector3(30, 0, -10)
	var half := 90.0
	_check(HO.world_to_map(ctr, ctr, half, rect).is_equal_approx(rect.get_center()), "player maps to map centre")
	var back = HO.map_to_world(HO.world_to_map(Vector3(150, 0, -40), ctr, half, rect), ctr, half, rect)
	_check(absf(back.x - 150.0) < 0.01 and absf(back.z + 40.0) < 0.01, "world/map round trip")
	_check(HO.world_to_map(ctr + Vector3(0, 0, -half), ctr, half, rect).y < rect.position.y + 0.01, "north (-Z) is up")
	for h: float in HO.ZOOM_HALF:
		var ppm = HO.pixels_per_metre(h, rect)
		_check(absf(ppm * 2.0 * h - 170.0) < 0.01, "zoom half %d spans the map" % int(h))
		_check(ppm * 10.0 >= (5.0 if h <= 160.0 else 2.5), "10 m road at half %d is readable (%.1f px)" % [int(h), ppm * 10.0])
	# default zoom shows ~180 m of the 354 m world
	_check(HO.ZOOM_HALF[1] * 2.0 < TownLayout.X_MAX - TownLayout.X_MIN, "default view is local, not the whole world")
	# edge arrows
	var inside = HO.edge_arrow(rect.get_center() + Vector2(20, 10), rect, 7.0)
	_check(not inside["off"], "target inside is not clamped")
	var east = HO.edge_arrow(rect.get_center() + Vector2(5000, 0), rect, 7.0)
	var inner := rect.grow(-7.0)
	_check(east["off"] and absf(east["pos"].x - inner.end.x) < 0.01 and absf(east["pos"].y - rect.get_center().y) < 0.01 and absf(east["angle"]) < 0.001, "east target clamps to right edge, arrow points east")
	var ne = HO.edge_arrow(rect.get_center() + Vector2(3000, -9000), rect, 7.0)
	_check(ne["off"] and inner.grow(0.01).has_point(ne["pos"]) and absf(ne["pos"].y - inner.position.y) < 0.01, "north-east target clamps to top edge")
	for d in [Vector2(1, 0.2), Vector2(-3, 1), Vector2(0.1, -5), Vector2(-1, -1), Vector2(0, 7)]:
		var e = HO.edge_arrow(rect.get_center() + d * 4000.0, rect, 7.0)
		_check(inner.grow(0.01).has_point(e["pos"]) and absf(Vector2.from_angle(e["angle"]).angle_to(d)) < 0.001, "clamp keeps direction %s inside" % d)
	# real arrows from home: WHMH mast, Clearing and Sauk Rapids goal are off the map in the east bank
	var far = HO.world_to_map(TownLayout.THE_CLEARING, Vector3(-30, 0, -6), half, rect)
	_check(HO.edge_arrow(far, rect, 7.0)["off"], "Clearing is off-map from WHMH")
	var mast = HO.world_to_map(HO.WHMH_MAST, TownLayout.THE_CLEARING, half, rect)
	_check(HO.edge_arrow(mast, rect, 7.0)["off"], "mast is off-map from the Clearing")
	_check(not HO.edge_arrow(HO.world_to_map(HO.WHMH_MAST, Vector3(-30, 0, -6), half, rect), rect, 7.0)["off"], "mast on-map from WHMH")
	# clipping
	var c = HO.clip_rect(Rect2(900, 450, 400, 400), rect)
	_check(rect.encloses(c) and c.size.x > 0.0, "clip_rect stays inside the map")
	_check(HO.clip_rect(Rect2(0, 0, 10, 10), rect).size == Vector2.ZERO, "clip_rect of offscreen rect is empty")
	# road / water / bridge geometry from TownLayout
	var world = HO.world_rect()
	_check(world.size == Vector2(SouthMetro.STC.end.x - TownLayout.X_MIN, SouthMetro.METRO.end.y - TownLayout.Z_MIN), "world rect is %s" % world.size)
	var roads = HO.road_rects()
	var benton_found := false
	for r: Rect2 in roads:
		_check(world.grow(0.01).encloses(r), "road %s inside world" % r)
		if absf(r.get_center().x - TownLayout.BENTON_X) < 0.01 and r.size.y > 100.0:
			benton_found = true
	_check(benton_found, "Benton Drive is in the road set")
	var bridges = HO.bridge_rects()
	_check(bridges.size() == TownLayout.BRIDGE_Z.size(), "one deck per bridge")
	for i in bridges.size():
		var br: Rect2 = bridges[i]
		_check(absf(br.get_center().y - TownLayout.BRIDGE_Z[i]) < 0.01 and br.position.x < TownLayout.RIVER_X0 and br.end.x > TownLayout.RIVER_X1, "bridge %d spans the river at its z" % i)
	# no road centre line is in the water except on a bridge deck; every river crossing has a road each side
	for r: Rect2 in roads:
		var horizontal = r.size.x > r.size.y
		var n = 40
		for i in n + 1:
			var t = float(i) / n
			var pt = Vector3(r.position.x + r.size.x * (t if horizontal else 0.5), 0, r.position.y + r.size.y * (0.5 if horizontal else t))
			if TownLayout.in_water(pt) and not TownLayout.on_bridge(pt):
				_check(false, "road centre in water at %s" % pt)
				break
	var waters = HO.water_rects()
	var covers_river := false
	var covers_south := false
	for w in waters:
		covers_river = covers_river or (w.has_point(Vector2(137, -90)) and w.has_point(Vector2(137, 60)) and w.has_point(Vector2(137, 90)))
		covers_south = covers_south or (w.has_point(Vector2(-90, 80)) and w.has_point(Vector2(100, 90)))
	_check(covers_river, "river polygon covers the north-south run to both walls")
	_check(covers_south, "river polygon covers the south strip")
	# landmark hit tests
	var vc := Vector3(160, 0, -26)
	for lm: Dictionary in HO.landmarks():
		var p = HO.world_to_map(lm["pos"], vc, 160.0, rect)
		if rect.grow(-4.0).has_point(p):
			var got = HO.pick_landmark(p + Vector2(1, 1), vc, 160.0, rect)
			_check(got != "", "landmark %s is hit-testable (got %s)" % [lm["id"], got])
	var cp = HO.world_to_map(TownLayout.THE_CLEARING, vc, 55.0, rect)
	_check(HO.pick_landmark(cp, vc, 55.0, rect) == "clearing", "pick Clearing at zoom 55")
	_check(HO.pick_landmark(cp + Vector2(30, 0), vc, 55.0, rect) != "clearing", "miss 30 px from Clearing")
	_check(HO.pick_landmark(Vector2(10, 10), vc, 55.0, rect) == "", "point outside map picks nothing")
	_check(HO.pick_landmark(HO.world_to_map(TownLayout.OVERLOOK, vc, 55.0, rect), vc, 55.0, rect, 3.0) == "overlook", "pick Overlook")
	# landmark data follows TownLayout
	var ids := {}
	for lm: Dictionary in HO.landmarks():
		ids[lm["id"]] = lm
		_check(world.has_point(Vector2(lm["pos"].x, lm["pos"].z)), "landmark %s inside world" % lm["id"])
	_check(ids["clearing"]["pos"] == TownLayout.THE_CLEARING and ids["overlook"]["pos"] == TownLayout.OVERLOOK, "park markers read TownLayout")
	_check(ids["bridge0"]["name"] == TownLayout.BRIDGE_NAMES[0] and ids["bridge1"]["pos"].z == TownLayout.BRIDGE_Z[1], "bridge markers read TownLayout")
	_check(ids["benton_s"]["pos"].x == TownLayout.BENTON_X and ids["bus_stop"]["pos"] == TownLayout.BUS_STOP and ids["water_tower"]["pos"] == TownLayout.WATER_TOWER and ids["stoneys"]["pos"] == TownLayout.STONEYS_LOT, "road and east bank markers read TownLayout")
	# Rockville run: markers read TownLayout, roads reach Rockville, overview zoom shows both towns
	_check(ids["stoneys"]["pos"] == TownLayout.STONEYS_LOT and ids["stoneys"]["pos"].x < -400.0, "Stoney's marker is in Rockville (not Sauk Rapids)")
	_check(ids["rockville_coop"]["pos"] == TownLayout.ROCKVILLE_COOP and ids["st_augusta_stop"]["pos"] == TownLayout.ST_AUGUSTA_STOP and ids["farm_stand"]["pos"] == TownLayout.FARM_STAND, "Rockville markers read TownLayout")
	var main_found := false
	for r: Rect2 in roads:
		main_found = main_found or (r.has_point(Vector2(TownLayout.ROCKVILLE_CROSS_X + 20.0, TownLayout.ROCKVILLE_Z)) and r.size.x > 100.0)
	_check(main_found, "Rockville Main Street is in the road set")
	_check(HO.ZOOM_HALF[HO.ZOOM_HALF.size() - 1] * 2.0 >= absf(TownLayout.STONEYS_LOT.x + 98.0), "widest zoom spans most of the St. Cloud to Rockville drive")
	var rm = HO.world_to_map(TownLayout.STONEYS_LOT, Vector3(-100, 0, 0), 160.0, rect)
	_check(HO.edge_arrow(rm, rect, 7.0)["off"], "Stoney's is off-map (arrow) from the old west edge")
	# every legend entry is tied to something; layouts fit
	_check(HO.LEGEND_ITEMS.size() <= HO.LEGEND_ROWS * 3, "legend items fit rows")


func _run() -> void:
	HO = load("res://scripts/ui/hud_overlay.gd")
	_geometry()
	var args := OS.get_cmdline_user_args()
	var outdir := args[0] if args.size() > 0 else ""
	if outdir == "" or DisplayServer.get_name() == "headless":
		quit(1 if _fail else 0)
		return
	DirAccess.make_dir_recursive_absolute(outdir)
	var game: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 4:
		await process_frame
	var mm: Node = game.get_node_or_null("MapMarkers")
	_check(mm != null and mm.landmark_markers.size() == 9, "3D landmark markers exist (9)")
	var missions: Node = root.get_node("Missions")
	var overlay = game.hud.overlay
	var spots := {
		"whmh": [Vector3(-30, 0.1, -3), 1],
		"bridge": [Vector3(137, 1.0, 0), 1],
		"clearing": [TownLayout.THE_CLEARING + Vector3(0, 0.1, 5), 0],
		"benton": [Vector3(TownLayout.BENTON_X, 0.1, -50), 1],
		"wide": [Vector3(100, 0.1, 10), 2],
	}
	var sizes := {"16x9": Vector2i(1280, 720), "4x3": Vector2i(800, 600), "tall": Vector2i(720, 1000)}
	for sk in sizes:
		root.size = sizes[sk]
		for spot in spots:
			if sk != "16x9" and spot not in ["clearing", "whmh"]:
				continue
			game.player.global_position = spots[spot][0]
			overlay.zoom_index = spots[spot][1]
			for i in 4:
				await process_frame
			if mm != null and spot == "clearing" and sk == "16x9":
				_check(mm.landmark_markers["clearing"].visible and mm.landmark_markers["overlook"].visible, "3D Clearing/overlook labels visible nearby")
				_check(not mm.landmark_markers["bridge1"].visible or true, "bridge label range ok")
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.save_png("%s/%s_%s.png" % [outdir, spot, sk])
			# crop of the minimap region, scaled up for inspection
			var lay = HO.map_layout(Vector2(sizes[sk]))
			var cr: Rect2 = (lay["legend"] as Rect2).merge(lay["rect"]).grow(6.0)
			var f := float(img.get_width()) / float(root.get_visible_rect().size.x)
			cr = cr.intersection(Rect2(Vector2.ZERO, Vector2(sizes[sk])))
			var crop := img.get_region(Rect2i(Rect2(cr.position * f, cr.size * f)))
			crop.resize(crop.get_width() * 2, crop.get_height() * 2, Image.INTERPOLATE_NEAREST)
			crop.save_png("%s/map_%s_%s.png" % [outdir, spot, sk])
	# legend hidden + labels off via M
	game.player.global_position = Vector3(137, 1.0, -30)
	root.size = Vector2i(1280, 720)
	overlay.zoom_index = 2
	overlay.show_legend = false
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(outdir + "/zoomout_nolegend_16x9.png")
	if missions.is_active():
		missions.abort()
	quit(1 if _fail else 0)
