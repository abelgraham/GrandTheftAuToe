extends SceneTree
## Before/after shots of one furnished room per type, rendered on its own (no town, so it is quick):
## gta-virtual-test -s tests/env_interior_shots_test.gd -- OUTDIR
## Scripts are loaded at run time so autoloads exist when they compile.
const ROOMS := [["diner", "HOTDISH HUT", 16.0, 20.0], ["house", "house", 8.0, 7.0], ["garage", "AUTO", 22.0, 9.0], ["shop", "BAIT", 16.0, 22.0],
	["bar", "BINGO", 18.0, 20.0], ["office", "FM", 24.0, 10.0], ["church", "CHURCH", 12.0, 18.0], ["apartment", "", 22.0, 24.0], ["clinic", "PHARMACY", 13.0, 12.0]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var rooms: Script = load("res://scripts/world/interiors.gd")
	var it: Node3D = rooms.new()
	root.add_child(it)
	it.set_process(false)
	var cam := Camera3D.new()
	cam.fov = 80.0
	cam.near = 0.1
	root.add_child(cam)
	cam.current = true
	var only := OS.get_cmdline_user_args().slice(1)
	for r: Array in ROOMS:
		if not only.is_empty() and not only.has(r[0]):
			continue
		var hw: float = r[2] * 0.5
		var hd: float = r[3] * 0.5
		it.add_site({"pos": Vector3.ZERO, "out": Vector3(0, 0, 1), "lat": r[2], "depth": r[3], "ceil": 3.4, "door_w": 2.0,
			"door_off": 0.0, "door_h": 2.75, "type": r[0], "name": r[1], "hide": [], "slabs": []})
		var s: Dictionary = it.sites.back()
		for dressed in [false, true]:
			rooms.set("dressed", dressed)
			var t0 := Time.get_ticks_msec()
			it._build_site(s, 3)
			var ms := Time.get_ticks_msec() - t0
			var views := {"door": [Vector3(0.3, 2.5, hd - 0.4), Vector3(0, 0.8, hd - 6.0)], "corner": [Vector3(-hw + 0.8, 2.65, hd - 0.7), Vector3(hw * 0.35, 0.6, hd - 7.0)]}
			if hd > 6.0:
				views["back"] = [Vector3(0.2, 2.8, hd - 9.5), Vector3(-2.0, 0.2, -hd + 3.0)]
			for v: String in views:
				cam.global_position = views[v][0]
				cam.look_at(views[v][1])
				for i in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				var tag := "after" if dressed else "before"
				root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, r[0], v, tag])
				print("ROOM %s_%s_%s draws %d build_ms %d" % [r[0], v, tag, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), ms])
			it._free_site(s)
			await process_frame
		it.sites.clear()
	quit()
