extends SceneTree
## Crash detail check. Structural asserts run headless; PNGs need a display:
##   ~/.local/bin/gta-virtual-test -s tests/crash_fx_test.gd -- OUTDIR

var fails := 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _snapshot(v: Vehicle) -> Array:
	var a := []
	for mi in v.model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		a.append([m.transform, m.mesh, m.visible, m.material_override])
	return a


func _run() -> void:
	var out := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	var cars: Array = []
	for i in 4:
		var v := Vehicle.new()
		v.style = ["sedan", "buick", "cutlass", "wagon"][0]
		v.body_color = Color(0.7, 0.12, 0.1)
		v.enterable = false
		world.add_child(v)
		v.position = Vector3(i * 6.0, 0, 0)
		v.set_physics_process(false)
		cars.append(v)
	await process_frame
	var base := _snapshot(cars[0])
	_check(CrashFx.damage_of(cars[0]) == 0.0, "starts undamaged")
	var before := CrashFx.damage_of(cars[1])
	CrashFx.apply_hit(cars[1], Vector3(0.3, 0.7, -2.3), 8.0)
	var light := CrashFx.damage_of(cars[1])
	CrashFx.apply_hit(cars[2], Vector3(0.3, 0.7, -2.3), 15.0)
	var medium := CrashFx.damage_of(cars[2])
	CrashFx.apply_hit(cars[3], Vector3(0.3, 0.7, -2.3), 26.0)
	CrashFx.apply_hit(cars[3], Vector3(0.3, 0.7, -2.3), 26.0)
	var heavy := CrashFx.damage_of(cars[3])
	print("damage light/medium/heavy: ", light, " ", medium, " ", heavy)
	_check(before < light and light < medium and medium < heavy, "damage grows with impact speed")
	_check(heavy <= 1.0, "damage capped at 1")
	_check(_snapshot(cars[1]) != base, "light hit moved panels")
	_check(_snapshot(cars[0]) == base, "undamaged car untouched")
	CrashFx.apply_hit(cars[3], Vector3(0.3, 0.7, -2.3), 26.0)
	_check(CrashFx.damage_of(cars[3]) >= heavy, "damage persists")
	_check(CrashFx._debris.size() <= CrashFx.MAX_DEBRIS, "debris pool capped")
	# collisions through the real hook: a wall hit (slide collision) must not crash with no collisions present
	CrashFx.on_step(cars[0], 20.0)
	# reset restores transforms
	CrashFx.reset(cars[3])
	_check(CrashFx.damage_of(cars[3]) == 0.0, "reset clears damage")
	_check(_snapshot(cars[3]) == base, "reset restores panels")
	# redo for pictures
	CrashFx.apply_hit(cars[3], Vector3(0.3, 0.7, -2.3), 26.0)
	CrashFx.apply_hit(cars[3], Vector3(0.3, 0.7, -2.3), 26.0)
	if out != "":
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.55, 0.65, 0.75)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
		world.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-50, -35, 0)
		world.add_child(sun)
		var floor_mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(80, 40)
		floor_mi.mesh = pm
		floor_mi.position = Vector3(9, 0, 0)
		world.add_child(floor_mi)
		var cam := Camera3D.new()
		world.add_child(cam)
		cam.current = true
		var shots := {
			"crash_all": [Vector3(9, 5.5, -14), Vector3(9, 0.6, 0)],
			"crash_light": [Vector3(6 - 3.5, 2.2, -6.5), Vector3(6, 0.7, -1.5)],
			"crash_medium": [Vector3(12 - 3.5, 2.2, -6.5), Vector3(12, 0.7, -1.5)],
			"crash_heavy": [Vector3(18 - 3.5, 2.2, -6.5), Vector3(18, 0.7, -1.5)],
		}
		for k in shots:
			cam.position = shots[k][0]
			cam.look_at(shots[k][1])
			for f in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	print("crash_fx_test: ", "FAIL" if fails > 0 else "OK")
	quit(1 if fails > 0 else 0)
