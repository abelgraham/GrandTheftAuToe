extends SceneTree
## ~/.local/bin/gta-virtual-test -s tests/oz_shots_test.gd -- OUT_DIR PREFIX
func _initialize() -> void:
	_run.call_deferred()
func _count(n: Node) -> int:
	var c := 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		c += _count(ch)
	return c
func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	var pre: String = a[1] if a.size() > 1 else "oz"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.55, .62, .7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.6, .62, .68)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var oz := CharacterBuilder.build_oz()
	root.add_child(oz)
	print("OZ meshes ", _count(oz))
	await create_timer(0.3).timeout
	var c := Vector3(0, .42, 0)
	var shots := [
		["front", Vector3(0, .6, -2.2), c, 30.0],
		["side", Vector3(2.2, .5, 0), c, 30.0],
		["three", Vector3(1.5, .9, -1.7), c, 30.0],
		["face", Vector3(.35, .62, -1.0), Vector3(0, .58, -.36), 28.0],
		["back", Vector3(-1.4, .8, 1.8), c, 30.0],
	]
	for s in shots:
		cam.fov = s[3]
		cam.global_position = s[1]
		cam.look_at(s[2])
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, pre, s[0]])
	quit()
