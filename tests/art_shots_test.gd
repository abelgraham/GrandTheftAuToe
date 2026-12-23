extends SceneTree
## Art-direction views through the real game look (RetroLook): gta-virtual-test -s tests/art_shots_test.gd -- OUTDIR [name ...]
const EYE := {
	"main_west": [Vector3(30, 2.6, 2.5), Vector3(-20, 2.2, -2)], "main_east": [Vector3(-45, 2.4, 1.5), Vector3(0, 2.0, -3)],
	"high": [Vector3(40, 18, 40), Vector3(-10, 0, -10)], "north": [Vector3(2, 2.2, -48), Vector3(0, 2.0, 0)],
	"south": [Vector3(-20, 2.5, 56), Vector3(30, 2.0, 66)],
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
	w.story_interiors = true
	w.build(false)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.far = 900.0
	cam.fov = 70.0
	var we := w.find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment
	RetroLook.apply(we, root, true)
	var views := EYE.duplicate()
	var names: Array = Array(only) if not only.is_empty() else views.keys()
	for k: String in names:
		var v: Array
		if views.has(k):
			v = views[k]
		else:   # ad-hoc view "name:x,y,z:x,y,z"
			var p := k.split(":")
			var a := p[1].split_floats(",")
			var b := p[2].split_floats(",")
			k = p[0]
			v = [Vector3(a[0], a[1], a[2]), Vector3(b[0], b[1], b[2])]
		cam.look_at_from_position(v[0], v[1])
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
		print("DRAW %s %d prims %d" % [k, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
