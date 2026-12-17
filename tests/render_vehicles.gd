extends SceneTree
## Renders BEFORE (the released sedan builder) vs AFTER (every style) from four angles.
## Needs a display: ~/.local/bin/gta-virtual-test -s tests/render_vehicles.gd -- OUT_DIR BEFORE_SRC.txt
const VIEWS := {
	"front34": [Vector3(-5.2, 2.4, -6.2), Vector3(0, 0.8, 0)],
	"rear34": [Vector3(5.2, 2.4, 6.2), Vector3(0, 0.8, 0)],
	"side": [Vector3(-9.0, 1.3, 0.0), Vector3(0, 0.85, 0)],
	"top": [Vector3(0.01, 9.0, 0.01), Vector3(0, 0, 0)],
}
const W := 520
const H := 300


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(W, H)
	var before_script := GDScript.new()
	before_script.source_code = FileAccess.get_file_as_string(args[1]).replace("class_name VehicleBuilder", "")
	before_script.reload()
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.7, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.88, 0.9, 0.95)
	ground.material_override = gm
	scene.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 38
	scene.add_child(cam)
	var cars := [
		["BEFORE d42c352", func(): return before_script.call("build_sedan", Color(0.1, 0.22, 0.5))],
		["AFTER sedan", func(): return VehicleBuilder.build("sedan", Color(0.2, 0.4, 0.3))],
		["AFTER buick", func(): return VehicleBuilder.build("buick", Color(0.1, 0.22, 0.5))],
		["AFTER cutlass", func(): return VehicleBuilder.build("cutlass", Color(0.55, 0.25, 0.15))],
		["AFTER wagon", func(): return VehicleBuilder.build("wagon", Color(0.7, 0.62, 0.45))],
		["AFTER police", func(): return VehicleBuilder.build("sedan", Color(0.08, 0.08, 0.1), true)],
	]
	var sheet := Image.create(W * cars.size(), H * VIEWS.size(), false, Image.FORMAT_RGB8)
	var row := 0
	for view in VIEWS:
		var col := 0
		for c in cars:
			var car: Node3D = c[1].call()
			scene.add_child(car)
			cam.global_position = VIEWS[view][0]
			cam.look_at(VIEWS[view][1], Vector3.UP if view != "top" else Vector3(0, 0, -1))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.save_png("%s/%s_%s.png" % [out, str(c[0]).replace(" ", "_"), view])
			img.resize(W, H, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(col * W, row * H))
			scene.remove_child(car)
			car.queue_free()
			col += 1
		row += 1
	sheet.save_png(out + "/contact_sheet.png")
	print("Saved ", out)
	quit(0)
