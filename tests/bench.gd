extends SceneTree
## Real-GPU benchmark (opens a window):  godot --path . -s tests/bench.gd -- [off=a,b,c]
## Reports fps and frame costs at a few spots; `off=` disables features to attribute cost.

var off := PackedStringArray()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("off="):
			off = a.substr(4).split(",")
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	var scene: Node = load("res://scenes/game.tscn").instantiate()
	var t0 := Time.get_ticks_msec()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	print("BENCH load_ms ", Time.get_ticks_msec() - t0)
	for i in 240:
		await process_frame
	_disable(scene)
	var p: Node3D = scene.get("player")
	for spot in [["home", p.global_position], ["downtown", Vector3(-30, 0.1, -6.5)], ["mainst", Vector3(10, 0.1, 8)], ["rockville", Vector3(-420, 0.1, 20)]]:
		p.call("teleport_to", spot[1])
		for i in 150:
			await process_frame
		var frames := 0
		var cpu := 0.0
		var phys := 0.0
		var start := Time.get_ticks_usec()
		while Time.get_ticks_usec() - start < 3_000_000:
			await process_frame
			frames += 1
			cpu += Performance.get_monitor(Performance.TIME_PROCESS)
			phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		var secs := (Time.get_ticks_usec() - start) / 1e6
		print("BENCH %s fps=%.1f ms=%.1f proc=%.1f phys=%.1f draws=%d objs=%d prims=%d nodes=%d" % [spot[0], frames / secs, secs / frames * 1000.0,
			cpu / frames * 1000.0, phys / frames * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	quit()


func _disable(scene: Node) -> void:
	var all := scene.find_children("*", "", true, false)
	for what in off:
		match what:
			"lights":
				for n in all:
					if n is OmniLight3D or n is SpotLight3D:
						(n as Node3D).visible = false
			"shadows":
				for n in all:
					if n is DirectionalLight3D:
						n.shadow_enabled = false
			"msaa":
				root.msaa_3d = Viewport.MSAA_DISABLED
			"snow":
				for n in all:
					if n.name == "SnowPiles":
						n.set_physics_process(false)
			"snowfall":
				for n in all:
					if n is CPUParticles3D or n is GPUParticles3D:
						n.visible = false
						n.emitting = false
			"anim":
				for n in all:
					if n.name == "SkeletonDriver":
						n.set_process(false)
			"peds":
				for n in get_nodes_in_group("pedestrians"):
					n.process_mode = Node.PROCESS_MODE_DISABLED
					n.visible = false
			"retro":
				for n in all:
					if n is CanvasLayer and String(n.name).contains("Retro"):
						n.visible = false
			"scripts":
				for n in all:
					if n.get_script() != null and String(n.get_script().resource_path).get_file() in ["ambient_motion.gd", "anim_life.gd", "banter.gd", "swing_door.gd", "footprints.gd", "destructibles.gd", "interiors.gd", "scenery_cars.gd"]:
						n.process_mode = Node.PROCESS_MODE_DISABLED
