extends SceneTree
## Environment shots + draw-call counts: gta-virtual-test -s tests/env_shots_test.gd -- OUTDIR [name ...]
const TOP := {
	"top_stc": [Vector3(0, 0, -10), 190.0], "top_stc_nw": [Vector3(-48, 0, -48), 90.0], "top_stc_ne": [Vector3(48, 0, -48), 90.0],
	"top_stc_sw": [Vector3(-48, 0, 32), 90.0], "top_stc_se": [Vector3(48, 0, 32), 90.0],
	"top_east": [Vector3(130, 0, -15), 170.0], "top_sauk": [Vector3(204, 0, -20), 130.0],
	"top_rock": [Vector3(-448, 0, 10), 160.0], "top_rockw": [Vector3(-515, 0, 20), 110.0], "top_hwy": [Vector3(-220, 0, 10), 190.0],
}
const EYE := {
	"st_main": [Vector3(-45, 2.2, 1.5), Vector3(0, 2.0, -3)], "st_north": [Vector3(2, 2.2, -48), Vector3(0, 2.0, 0)],
	"st_blockA": [Vector3(-8, 4.0, -8), Vector3(-45, 1.0, -40)], "st_alley": [Vector3(-55, 3.0, 18), Vector3(-35, 1.5, 40)],
	"st_lots": [Vector3(55, 4.0, -8), Vector3(30, 1.0, -45)], "st_south": [Vector3(-20, 2.5, 56), Vector3(30, 2.0, 66)],
	"sauk_row": [Vector3(184, 3.0, 25), Vector3(197, 2.0, -20)], "sauk_park": [Vector3(184, 5.0, -10), Vector3(162, 1.0, -36)],
	"rock_main": [Vector3(-400, 2.4, 24), Vector3(-470, 2.0, 22)], "rock_homes": [Vector3(-385, 6.0, 32), Vector3(-355, 0.5, 5)],
	"rock_square": [Vector3(-404, 6.0, 30), Vector3(-428, 0.5, 52)], "rock_farm": [Vector3(-505, 7.0, 24), Vector3(-550, 0.5, 30)],
	"hwy_rural": [Vector3(-200, 3.5, 3), Vector3(-280, 1.0, 0)], "east_yard": [Vector3(92, 6.0, 0), Vector3(105, 0.5, -40)],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var only := args.slice(1)
	DirAccess.make_dir_recursive_absolute(out)
	var w: Node3D = load("res://scripts/world/world_builder.gd").new()
	root.add_child(w)
	w.build(false)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.far = 900.0
	var names := TOP.keys() + EYE.keys()
	for k: String in names:
		if not only.is_empty() and not only.has(k):
			continue
		var top := TOP.has(k)
		if top:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = TOP[k][1]
			cam.position = TOP[k][0] + Vector3(0, 200, 0)
			cam.rotation = Vector3(-PI / 2.0, 0, 0)
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 70.0
			cam.look_at_from_position(EYE[k][0], EYE[k][1])
		var env: Environment = (w.find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment).environment
		env.fog_enabled = not top
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
		print("DRAW %s %d prims %d" % [k, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
