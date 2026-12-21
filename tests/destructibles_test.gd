extends SceneTree
## godot --headless --path . -s tests/destructibles_test.gd   (screenshot: run windowed with -- OUTDIR)
var fails := 0
var Kit: GDScript   # destructibles.gd, loaded once the autoloads exist


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _layout(d: Node) -> String:
	var s := ""
	for e: Dictionary in d.props:
		s += "%s%s;" % [e["type"], (e["pos"] as Vector3).snapped(Vector3.ONE * 0.01)]
	return s


func _run() -> void:
	Kit = load("res://scripts/world/destructibles.gd")
	var builder: GDScript = load("res://scripts/world/world_builder.gd")
	builder.story_interiors = true
	var w: Node3D = builder.new()
	root.add_child(w)
	w.build(false)
	var d: Node = w.get_node("Destructibles")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var cam := Camera3D.new()
		cam.fov = 45.0
		root.add_child(cam)
		# a contact sheet: one of each type in a row on open snow
		var mid := Vector3(-250, 0, -40)
		var shown: Array[Node] = []
		for i in Kit.TYPES.size():
			var mi := MeshInstance3D.new()
			mi.mesh = d._meshes[Kit.TYPES[i]]
			mi.position = mid + Vector3((i % 5) * 2.4 - 4.8, 0.05, (i / 5) * 3.0)
			mi.rotation.y = 0.35
			root.add_child(mi)
			shown.append(mi)
		cam.position = mid + Vector3(0, 5.0, 12.0)
		cam.look_at(mid + Vector3(0, 0.5, 1.2))
		cam.current = true
		for i in 20:
			await process_frame
		root.get_texture().get_image().save_png(args[0] + "/props.png")
		cam.position = Vector3(16, 6.0, 12)
		cam.look_at(Vector3(-4, 0.5, 4))
		for i in 20:
			await process_frame
		root.get_texture().get_image().save_png(args[0] + "/street.png")
		quit()
		return
	var counts := {}
	var bad_road := 0
	var zones := [0, 0, 0]   # Rockville/west, St. Cloud, Sauk Rapids
	for e: Dictionary in d.props:
		counts[e["type"]] = int(counts.get(e["type"], 0)) + 1
		if Kit.road_distance(e["pos"]) < 5.4:
			bad_road += 1
		var x: float = e["pos"].x
		zones[0 if x < -200.0 else (1 if x < 100.0 else 2)] += 1
	print(d.props.size(), " props ", counts, " zones ", zones, " batches ", d.find_children("Props_*", "MultiMeshInstance3D", false, false).size())
	check(d.props.size() > 100 and counts.size() == Kit.TYPES.size(), "props placed, every type present")
	check(zones[0] > 10 and zones[1] > 30 and zones[2] > 10, "props in all three towns")
	check(bad_road == 0, "no prop on a road")
	check(d.find_children("*", "CollisionShape3D", true, false).is_empty(), "no static colliders")
	var first := _layout(d)
	var w2: Node3D = builder.new()
	root.add_child(w2)
	w2.build(false)
	check(_layout(w2.get_node("Destructibles")) == first, "placement is deterministic")
	w2.free()
	await frames(3)

	var k := 0
	while d.props[k]["type"] != "hydrant":
		k += 1
	var at: Vector3 = d.props[k]["pos"]
	var car: Node3D = load("res://scripts/actors/vehicle.gd").new()
	car.position = at + Vector3(0, 0.1, 0)
	root.add_child(car)
	car.set_physics_process(false)
	car.speed = 2.0
	await frames(3)
	check(not d.props[k]["down"], "a creeping car leaves the prop standing")
	car.speed = 14.0
	await frames(2)
	check(d.props[k]["down"], "a fast car breaks it")
	check(car.speed < 14.0, "the car loses a little speed")
	check(d.debris.size() > 0 and d.sprays.size() == 1, "debris and hydrant spray spawned")
	car.free()
	for i in 30:
		d.smash(i, Vector3(8, 0, 0))
	check(d.debris.size() <= Kit.MAX_DEBRIS and d.sprays.size() <= Kit.MAX_SPRAYS, "debris capped")
	await frames(60 * 8)
	check(d.debris.is_empty() and d.sprays.is_empty(), "debris and spray free themselves")
	for i: int in d._down:
		d.props[i]["t"] = Kit.RESPAWN_S
	await frames(3)
	check(not d.props[k]["down"], "props respawn when nobody is near")

	print("FAILS: ", fails)
	quit(1 if fails else 0)
