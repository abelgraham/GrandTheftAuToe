extends SceneTree
## Screenshots of every car style (front / side / rear / 3-quarter at game-camera distance, plus the
## police cruiser) and every gun held and aimed. Needs the virtual monitor:
##   ~/.local/bin/gta-virtual-test -s tests/weapons_cars_visual_test.gd -- OUT_DIR
## Also prints node counts and asserts nothing is wildly over budget.
const W := 640
const H := 400
const VIEWS := {
	"front": [Vector3(0.0, 2.6, -8.5), Vector3(0, 0.8, 0)],
	"side": [Vector3(-8.5, 2.2, 0.0), Vector3(0, 0.8, 0)],
	"rear": [Vector3(0.0, 2.6, 8.5), Vector3(0, 0.8, 0)],
	"three_q": [Vector3(-6.0, 3.0, -6.5), Vector3(0, 0.7, 0)],
}
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _shot() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(W, H, Image.INTERPOLATE_BILINEAR)
	return img


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/wcv"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(W, H)
	await _cars(out)
	await _weapons(out)
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


func _cars(out: String) -> void:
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
	gm.albedo_color = Color(0.3, 0.3, 0.33)
	ground.material_override = gm
	scene.add_child(ground)
	var snow := MeshInstance3D.new()   # snowbank beside the 4 m lane
	var sb := BoxMesh.new()
	sb.size = Vector3(30, 0.3, 12)
	snow.mesh = sb
	snow.position = Vector3(-22, 0.1, 0)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.92, 0.94, 0.98)
	snow.material_override = sm
	scene.add_child(snow)
	var cam := Camera3D.new()
	cam.fov = 60
	scene.add_child(cam)
	cam.current = true
	var cars := {
		"sedan": ["sedan", Color(0.2, 0.4, 0.3), false],
		"buick": ["buick", Color(0.1, 0.22, 0.5), false],
		"cutlass": ["cutlass", Color(0.55, 0.25, 0.15), false],
		"wagon": ["wagon", Color(0.7, 0.62, 0.45), false],
		"pickup": ["pickup", Color(0.6, 0.15, 0.12), false],
		"plow": ["plow", Color(0.15, 0.35, 0.2), false],
		"cruiser": ["sedan", Color(0.08, 0.08, 0.1), true],
	}
	for key in cars:
		var c: Array = cars[key]
		var car: Node3D = VehicleBuilder.build(c[0], c[1], c[2])
		scene.add_child(car)
		var meshes := car.find_children("*", "MeshInstance3D", true, false).size()
		var nodes := car.find_children("*", "", true, false).size() + 1
		print("COUNT %s meshes=%d nodes=%d" % [key, meshes, nodes])
		if meshes > 150:
			fails += 1
		var sheet := Image.create(W * 2, H * 2, false, Image.FORMAT_RGB8)
		var i := 0
		for v in VIEWS:
			cam.global_position = VIEWS[v][0]
			cam.look_at(VIEWS[v][1])
			var img := await _shot()
			sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i((i % 2) * W, (i / 2) * H))
			i += 1
		sheet.save_png("%s/car_%s.png" % [out, key])
		scene.remove_child(car)
		car.queue_free()
	scene.queue_free()
	await process_frame


func _weapons(out: String) -> void:
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	root.get_node("Missions").abort()
	var p: Node = g.player
	root.get_node("SaveManager").arsenal.clear()
	p.teleport_to(Vector3(20, 0.1, 0))
	var cam := Camera3D.new()
	cam.fov = 45
	g.add_child(cam)
	cam.current = true
	var sheet := Image.create(W * 2, H * 3, false, Image.FORMAT_RGB8)
	var row := 0
	for id in ["mitten_popper", "walleye_scattergun", "hotdish_hose"]:
		p.grant_weapon(id, 10)
		p.equip(id)
		for k in 2:
			if k == 1:
				Input.action_press("aim")
			else:
				Input.action_release("aim")
			await create_timer(0.7).timeout
			var pos: Vector3 = p.global_position
			var fwd: Vector3 = (p.model.global_transform.basis * Vector3(0, 0, -1)).normalized()
			var right := fwd.cross(Vector3.UP).normalized()
			cam.global_position = pos + right * 2.6 + fwd * 1.4 + Vector3(0, 1.5, 0)   # 3/4 view from his right
			cam.look_at(pos + Vector3(0, 1.1, 0) + fwd * 0.3)
			var img := await _shot()
			img.save_png("%s/weapon_%s_%s.png" % [out, id, "aim" if k == 1 else "held"])
			sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(k * W, row * H))
		row += 1
	Input.action_release("aim")
	sheet.save_png(out + "/weapons.png")
