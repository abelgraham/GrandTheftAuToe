extends SceneTree
## Dev tool: renders character poses to /tmp/models_*.png (needs a display).
##   godot --path . -s tests/render_models.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var win := root
	win.size = Vector2i(1280, 640)
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.55, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.7)
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -30, 0)
	scene.add_child(sun)
	var cam := Camera3D.new()
	scene.add_child(cam)
	var poses := [[0.0, false], [2.0, false], [6.5, false], [0.0, true]]
	var x := -3.0
	var models: Array = []
	for i in poses.size():
		var a := CharacterBuilder.build_aaron()
		a.position = Vector3(x, 0, 0)
		a.rotation.y = PI
		scene.add_child(a)
		var o := CharacterBuilder.build_oz()
		o.position = Vector3(x + 0.9, 0, 0)
		o.rotation.y = PI
		o.scale = Vector3.ONE * 1.4
		scene.add_child(o)
		CharacterBuilder.animate(a, poses[i][0], 0.7, poses[i][1])
		CharacterBuilder.animate(o, poses[i][0], 0.7)
		x += 2.1
	await process_frame
	var views := {
		"front": [Vector3(0, 1.2, 9.5), Vector3(0, 0.95, 0)],
		"side": [Vector3(0, 1.2, 9.5), Vector3(0, 0.95, 0)],
	}
	cam.position = Vector3(0.1, 1.15, 8.5)
	cam.look_at(Vector3(0.1, 0.9, 0))
	cam.fov = 45
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("/tmp/models_front.png")
	# close-up on the first pair
	cam.position = Vector3(-2.3, 1.45, 2.6)
	cam.look_at(Vector3(-2.3, 1.15, 0))
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("/tmp/models_close.png")
	quit()
