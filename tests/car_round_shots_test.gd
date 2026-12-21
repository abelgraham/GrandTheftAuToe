extends SceneTree
## Every body style (plus police) from front 3/4, side and rear 3/4, one sheet per view.
##   ~/.local/bin/gta-virtual-test -s tests/car_round_shots_test.gd -- OUTDIR
const VIEWS := {
	"front34": Vector3(-4.6, 2.3, -5.6),
	"side": Vector3(-8.2, 1.2, 0.0),
	"rear34": Vector3(4.6, 2.3, 5.6),
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(640, 360)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.65, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.68)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -55, 0)
	root.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	floor_mi.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.82, 0.84, 0.9)
	floor_mi.material_override = gm
	root.add_child(floor_mi)
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.current = true
	var cars := [["sedan", Color(0.2, 0.45, 0.32)], ["buick", Color(0.12, 0.25, 0.6)], ["cutlass", Color(0.65, 0.22, 0.1)],
		["wagon", Color(0.72, 0.62, 0.42)], ["pickup", Color(0.5, 0.1, 0.1)], ["plow", Color(0.9, 0.55, 0.1)],
		["gt", Color(1.0, 0.36, 0.02)], ["muscle", Color(0.95, 0.75, 0.02)], ["police", Color(0.08, 0.08, 0.1)]]
	var sheets := {}
	for v in VIEWS:
		sheets[v] = Image.create(640 * 3, 360 * 3, false, Image.FORMAT_RGB8)
	for i in cars.size():
		var st: String = cars[i][0]
		var car: Node3D = VehicleBuilder.build("sedan" if st == "police" else st, cars[i][1], st == "police")
		root.add_child(car)
		var tris := 0
		for m in car.find_children("*", "MeshInstance3D", true, false):
			if m.mesh is ArrayMesh:
				tris += m.mesh.get_faces().size() / 3
		var body := 0
		for m in car.get_children():
			if m is MeshInstance3D and (str(m.name).begins_with("Fender") or str(m.name).begins_with("Door") or str(m.name).begins_with("Quarter") or str(m.name) in ["Hood", "Trunk", "Deck", "NoseCap", "TailCap", "Underside", "Cabin"] or str(m.name).begins_with("Glass")):
				body += m.mesh.get_faces().size() / 3
		print(st, ": lofted body+glass tris ", body, ", all ArrayMesh tris ", tris, ", meshes ", car.find_children("*", "MeshInstance3D", true, false).size())
		for v: String in VIEWS:
			cam.position = VIEWS[v]
			cam.look_at(Vector3(0, 0.75, 0))
			for f in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			if img.get_size() != Vector2i(640, 360):
				img.resize(640, 360)
			sheets[v].blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((i % 3) * 640, (i / 3) * 360))
		car.free()
	for v in VIEWS:
		sheets[v].save_png("%s/%s.png" % [out, v])
	quit(0)
