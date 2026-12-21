extends SceneTree
## ~/.local/bin/gta-virtual-test -s tests/chars2_shot_test.gd -- OUT_DIR PREFIX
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
	var pre: String = a[1]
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
	cam.fov = 35
	var people: Array = []
	people.append(CharacterBuilder.build_aaron())
	for i in 7:
		people.append(CharacterBuilder.build_person(Color.from_hsv(i * .14, .6, .6), Color(.2, .25, .4), Color(0, 0, 0, 0) if i % 2 else Color(.3, .2, .2), Color(.9, .72, .6), 100 + i * 7))
	people.append(CharacterBuilder.build_oz())
	var tot := 0
	for i in people.size():
		var p: Node3D = people[i]
		p.position = Vector3((i - 4) * 1.0, 0, 0)
		root.add_child(p)
		tot += _count(p)
		print("char ", i, " meshes ", _count(p))
	print("TOTAL ", tot)
	await create_timer(0.3).timeout
	var shots := [["line", Vector3(0, 1.4, -9), Vector3(0, .9, 0), 45.0]]
	for i in people.size():
		var c: Vector3 = people[i].position
		shots.append(["face%d" % i, c + Vector3(0.12, 1.66, -0.75), c + Vector3(0, 1.68, 0), 20.0])
		shots.append(["body%d" % i, c + Vector3(1.6, 1.1, -3.4), c + Vector3(0, .9, 0), 30.0])
	for s in shots:
		cam.fov = s[3]
		cam.global_position = s[1]
		cam.look_at(s[2])
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, pre, s[0]])
	quit()
