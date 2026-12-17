extends SceneTree
## Structural + screenshot test for story-mode shop markers, objective beacon and minimap.
## Headless: structural checks only. Virtual monitor: gta-virtual-test -s tests/hud_markers_test.gd -- OUTDIR

var _fail := false


func _check(ok: bool, msg: String) -> void:
	if not ok:
		push_error("FAIL: " + msg)
		_fail = true
	else:
		print("ok: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var outdir := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		outdir = args[0]
	var shots := outdir != "" and DisplayServer.get_name() != "headless"
	var game: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 4:
		await process_frame
	var missions: Node = root.get_node("Missions")
	var mm: Node = game.get_node_or_null("MapMarkers")
	_check(mm != null, "MapMarkers node exists")
	if mm == null:
		quit(1)
		return
	for id in GameConfig.BUILDINGS:
		_check(mm.shop_markers.has(id) and is_instance_valid(mm.shop_markers[id]), "marker for " + id)
	# landmark markers: Clearing/overlook, both bridges, Benton Drive; positions follow TownLayout
	for id in ["clearing", "overlook", "bridge0", "bridge1", "benton_s", "benton_n"]:
		_check(mm.landmark_markers.has(id), "landmark marker " + id)
	var cl: Node3D = mm.landmark_markers["clearing"]
	_check(absf(cl.position.x - TownLayout.THE_CLEARING.x) < 0.01 and absf(cl.position.z - TownLayout.THE_CLEARING.z) < 0.01, "Clearing marker at TownLayout.THE_CLEARING")
	var b1: Node3D = mm.landmark_markers["bridge1"]
	_check(absf(b1.position.z - TownLayout.BRIDGE_Z[1]) < 0.01, "north bridge marker at BRIDGE_Z[1]")
	game.player.global_position = TownLayout.THE_CLEARING + Vector3(0, 0.1, 4)
	await process_frame
	await process_frame
	_check(cl.visible, "Clearing label visible next to it")
	game.player.global_position = Vector3(-30, 0.1, -3)
	await process_frame
	await process_frame
	_check(not cl.visible, "Clearing label hidden from WHMH")
	# no collision objects anywhere in markers
	var bad := 0
	var stack: Array = [mm]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is CollisionObject3D or n is CollisionShape3D:
			bad += 1
		stack.append_array(n.get_children())
	_check(bad == 0, "markers have no collision")
	# stand near the gun store
	var door: Vector3 = GameConfig.BUILDINGS["gun_store"]["door"]
	game.player.global_position = door + Vector3(0, 0.1, 6)
	await process_frame
	await process_frame
	_check(mm.shop_markers["gun_store"].visible, "gun_store marker visible when near")
	_check(not mm.shop_markers["diner"].visible, "far diner marker hidden")
	# objective beacon: none without a mission, follows a started job
	if missions.is_active():
		missions.abort()
	await process_frame
	await process_frame
	_check(missions.target_position() == null and not mm.beacon.visible, "no beacon without mission")
	missions.start(MissionData.make_job(GameConfig.JOB_SPOTS[0], 100))
	var found := false
	for i in 8:
		if missions.target_position() != null:
			found = true
			break
		missions.notify("step_done")
		missions.step_index += 1 if missions.target_position() == null else 0
	await process_frame
	await process_frame
	var tp: Variant = missions.target_position()
	_check(tp != null, "job exposes a target position")
	if tp != null:
		_check(mm.beacon.visible and mm.beacon.global_position.distance_to(tp) < 0.01, "beacon visible at target")
	var hud: Node = game.hud.overlay
	if shots:
		var dir := outdir
		DirAccess.make_dir_recursive_absolute(dir)
		root.size = Vector2i(1280, 720)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir + "/outside_1280.png")
		for spec in [["gun_store", PI], ["curd_shop", PI], ["diner", 0.0]]:
			var d: Vector3 = GameConfig.BUILDINGS[spec[0]]["door"]
			var out: Vector3 = GameConfig.BUILDINGS[spec[0]].get("out", Vector3(0, 0, -1))
			game.player.global_position = d + out * 6.0 + Vector3(0, 0.1, 0)
			game.cam_rig.yaw = atan2(out.x, out.z) + PI + 0.0 if false else spec[1]
			for i in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir + "/%s_1280.png" % spec[0])
		root.size = Vector2i(1024, 768)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir + "/curd_shop_4x3.png")
	# interior hides everything
	game.interior_id = "gun_store"
	await process_frame
	await process_frame
	_check(not mm.beacon.visible, "beacon hidden inside interior")
	var any_shop := false
	for id in mm.shop_markers:
		any_shop = any_shop or mm.shop_markers[id].visible
	_check(not any_shop, "shop markers hidden inside interior")
	if shots:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(outdir + "/interior_1920.png")
	game.interior_id = ""
	await process_frame
	await process_frame
	# no mission -> no beacon
	if missions.has_method("target_position"):
		var saved: Variant = missions.get("step_index")
		missions.set("step_index", 9999)
		await process_frame
		await process_frame
		_check(missions.target_position() == null, "no target when no step")
		_check(not mm.beacon.visible, "beacon gone when no mission target")
		missions.set("step_index", saved)
	quit(1 if _fail else 0)
