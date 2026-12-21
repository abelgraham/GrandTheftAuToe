extends SceneTree
## Offline check of the online view's cosmetic layer: fed with hand-made snapshots, no server.
## Headless it asserts; with an output directory argument (windowed) it also saves screenshots.

var fails := 0
var out := ""
var roam
var t := 0.0
var players := []
var cars := []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _row(id: int, x: float, z: float, extra := {}) -> Dictionary:
	var r := {"id": id, "name": "P%d" % id, "guest": true, "x": x, "y": 0.07, "z": z, "yaw": PI, "speed": 0.0,
		"car": 0, "down": 0, "armed": false, "ammo": 6, "cash": 0, "heat": 0}
	r.merge(extra, true)
	return r


func _step(frames := 4) -> void:
	for i in frames:
		t += 0.05
		roam.clock_override = t
		roam.apply_snapshot({"players": players, "cars": cars, "officers": []})
		await process_frame


func _shot(name: String, from: Vector3, to: Vector3) -> void:
	if out == "":
		return
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(from, to)
	cam.current = true
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	cam.queue_free()
	roam.cam_rig.cam.current = true


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	var holder := Node3D.new()
	root.add_child(holder)
	current_scene = holder
	roam = load("res://scripts/online/roam.gd").new()
	roam.radio_enabled = false
	roam.walk_ins = args.size() > 1   # second argument: build the walk-in variant
	roam.clock_override = 0.0
	holder.add_child(roam)
	roam.setup(1)
	roam.set_controls_enabled(false)
	var at := GameConfig.loc("start")
	var looks := [{"build": 0, "skin": 0, "hair": 1, "hairc": 4, "beard": 0, "hat": 0, "glasses": 1, "shirt": 0, "pants": 1},
		{"build": 2, "skin": 4, "hair": 5, "hairc": 0, "beard": 2, "hat": 3, "glasses": 3, "shirt": 7, "pants": 4},
		{"build": 1, "skin": 2, "hair": 0, "hairc": 2, "beard": 0, "hat": 2, "glasses": 0, "shirt": 3, "pants": 0}]
	players = [_row(1, at.x, at.z)]
	for i in 3:
		players.append(_row(i + 2, at.x - 2.0 + i * 2.0, at.z - 4.0, {"look": looks[i]}))
	cars = [{"id": 1, "x": at.x - 4.0, "y": 0.07, "z": at.z - 9.0, "yaw": PI / 2.0, "speed": 0.0, "driver": 0},
		{"id": 2, "x": at.x + 3.0, "y": 0.07, "z": at.z - 9.0, "yaw": PI / 2.0, "speed": 0.0, "driver": 0},
		{"id": 5, "x": at.x + 10.0, "y": 0.07, "z": at.z - 9.0, "yaw": PI / 2.0, "speed": 0.0, "driver": 0}]
	await _step(10)
	_check(roam.avatars[2].get_node("Model").has_meta("skinned"), "customised avatar uses the skinned body")
	_check(roam.avatars[1].get_node("Model").has_meta("skinned"), "default avatar is skinned")
	await _shot("avatars", Vector3(at.x, 2.0, at.z + 0.8), Vector3(at.x, 1.0, at.z - 4.0))
	await _shot("cars", Vector3(at.x + 2.0, 4.5, at.z - 1.0), Vector3(at.x + 2.0, 0.5, at.z - 9.0))
	roam.district.punch(3)
	roam.fx.emote(4, "Idle_Talking_Loop", 3.0)
	await _step(4)
	await _shot("punch", Vector3(at.x, 1.8, at.z - 0.5), Vector3(at.x, 1.1, at.z - 4.0))
	players[1] = _row(2, at.x - 2.0, at.z - 4.0, {"look": looks[0], "down": 1})
	roam.fx.combat("down", {"id": 2, "by": 3})
	await _step(30)
	_check(roam.fx.ragdolled(2), "downed player ragdolls")
	await _shot("knockdown", Vector3(at.x - 1.0, 3.0, at.z + 0.5), Vector3(at.x - 2.5, 0.3, at.z - 4.0))
	players[1] = _row(2, at.x - 2.0, at.z - 4.0, {"look": looks[0]})
	await _step(4)
	_check(not roam.fx.ragdolled(2) and roam.avatars[2].get_node_or_null("Model") != null, "respawn stands the body up")
	players[2] = _row(3, at.x, at.z - 4.0, {"look": looks[1], "car": 2})
	cars[1].driver = 3
	await _step(8)
	var seated: Node3D = roam.cars[2].get_node("DriverSeat").get_child(0)
	_check(seated.get_node("SkeletonDriver").clip == "Driving_Loop", "seated player plays the driving clip")
	await _shot("seated", Vector3(at.x + 3.0, 2.2, at.z - 5.0), Vector3(at.x + 3.0, 0.8, at.z - 9.0))
	# a fast hard turn leaves marks, then a dead stop dents the front
	cars[1].speed = 18.0
	for i in 30:
		cars[1].yaw += 0.07
		cars[1].x += -sin(cars[1].yaw) * 0.9
		cars[1].z += -cos(cars[1].yaw) * 0.9
		await _step(1)
	_check(SkidFx._field != null and SkidFx._field.multimesh.visible_instance_count > 0, "skid marks appear")
	var car_pos: Vector3 = roam.cars[2].position
	await _shot("skid", car_pos + Vector3(0, 9, 9), car_pos)
	cars[1].speed = 0.0
	await _step(8)
	_check(float(roam.cars[2].get_child(0).get_meta("crash_damage", 0.0)) > 0.0, "sudden stop crumples the car")
	car_pos = roam.cars[2].position
	await _shot("crash", car_pos + Vector3(3, 2.5, 4), car_pos + Vector3(0, 0.6, 0))
	# wheel, law and server events
	players[2] = _row(3, at.x, at.z - 4.0, {"look": looks[1]})
	cars[1].driver = 0
	players[0] = _row(1, at.x, at.z, {"heat": 5})
	await _step(4)
	roam.set_controls_enabled(true)
	var sent := []
	roam.action_requested.connect(func(m): sent.append(m))
	var tab := InputEventAction.new()
	tab.action = "weapon_wheel"
	tab.pressed = true
	roam._unhandled_input(tab)
	_check(roam.wheel_open, "Tab opens the wheel")
	roam.wheel_hover = 1
	var up := InputEventAction.new()
	up.action = "weapon_wheel"
	roam._unhandled_input(up)
	_check(not roam.wheel_open and sent.size() == 1 and sent[0] == {"type": "equip", "armed": true}, "releasing Tab equips the pistol")
	roam.set_controls_enabled(false)
	roam.fx.world_event("officer_shot", {"officer": 1, "x": at.x, "z": at.z, "tx": at.x, "tz": at.z - 4.0, "vid": 3, "hit": true})
	roam.fx.world_event("shove", {"id": 3, "vid": 4})
	roam.fx.world_event("emote", {"id": 3, "kind": "wave"})
	roam.fx.combat("arrest", {"id": 1, "fine": 10})
	await _step(2)
	_check(roam.fx._busted != null, "arrest shows the BUSTED screen")
	# server traffic: an NPC sits in it; carjacking throws them out
	cars.append({"id": 101, "x": at.x, "y": 0.07, "z": at.z - 14.0, "yaw": PI / 2.0, "speed": 0.0, "driver": 0, "ai": 1, "parked": 0, "style": "wagon"})
	await _step(6)
	_check(roam.cars[101].has_node("Npc"), "traffic car shows a driver")
	cars[-1].ai = 0
	cars[-1].driver = 3
	roam.fx.world_event("carjack", {"id": 3, "car": 101, "kind": "traffic", "x": at.x, "z": at.z - 14.0, "yaw": PI / 2.0})
	await _step(6)
	_check(not roam.cars[101].has_node("Npc"), "carjacked driver leaves the seat")
	_check(roam.nearest_car_id(100.0) != 101, "a car someone else drives is not offered")
	var box = roam.fx.jukebox()
	_check(box != null and roam.fx.near_jukebox(box.global_position), "jukebox found at Stoney's")
	if box:
		var bar = roam.world.get_extra("stoneys")
		players[0] = _row(1, box.global_position.x, box.global_position.z)
		await _step(6)
		bar.roof.visible = false
		await _shot("stoneys", box.global_position + Vector3(-5, 4.5, 4), box.global_position + Vector3(-1, 0.8, -0.5))
	if roam.walk_ins:
		var rooms = roam.world.interiors
		_check(rooms != null and rooms.sites.size() > 10, "walk-in sites registered")
		var site: Dictionary = rooms.sites[0]
		var door: Vector3 = rooms.door_point(site, -2.0)
		players[0] = _row(1, door.x, door.z)
		await _step(20)
		_check(site.node != null and rooms.npc_count() > 0, "room built with local inhabitants")
		await _shot("interior", rooms.door_point(site, -0.5) + Vector3(0, 2.2, 0), rooms.door_point(site, -5.0) + Vector3(0, 0.9, 0))
	if out != "":
		var menu = load("res://scripts/online/avatar_menu.gd").new()
		var layer := CanvasLayer.new()
		root.add_child(layer)
		layer.add_child(menu)
		menu.open(looks[1])
		await create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("menu.png"))
		layer.queue_free()
	roam.queue_free()
	await process_frame
	await process_frame
	print("online_fx: ", "OK" if fails == 0 else "%d failures" % fails)
	quit(1 if fails else 0)
