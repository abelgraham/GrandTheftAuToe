extends SceneTree
## Draw calls / node counts at three spots, with screenshots (virtual monitor).
##   ~/.local/bin/gta-virtual-test -s tests/static_merge_perf_test.gd -- OUT_DIR [off]
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp"
	var off := args.size() > 1 and args[1] == "off"
	var tag := "before" if off else "after"
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/gfx/static_merge.gd").set("enabled", not off)
	var config: Variant = load("res://scripts/core/game_config.gd")
	config.set("start_mode", "new")
	var t0 := Time.get_ticks_msec()
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	print("load ms: ", Time.get_ticks_msec() - t0)
	for i in 3:
		await process_frame
	root.get_node("Missions").abort()
	root.get_node("Wanted").enabled = false
	var spots := {"start": Vector3.INF, "downtown": Vector3(-20, 0, 3), "rockville": Vector3(-440, 0, 16)}
	for k: String in spots:
		if spots[k] != Vector3.INF:
			g.player.teleport_to(spots[k])
		var t1 := Time.get_ticks_msec()
		for i in 3:
			await process_frame
		print("  3 frames ms: ", Time.get_ticks_msec() - t1)
		await RenderingServer.frame_post_draw
		print("%s %s: draw calls %d  objects %d  nodes %d  MeshInstance3D %d" % [tag, k,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			root.find_children("*", "MeshInstance3D", true, false).size()])
		root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, tag, k])
	quit()
