extends SceneTree
## Compressed-town regression: real driving across both bridges, on-foot crossing, river probes,
## road graph connectivity/lane paths, ambient traffic on the bridges, and a police chase.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . -s tests/town_drive_test.gd [-- drive foot water graph traffic police]
## With no arguments every section runs. All times are SIM seconds (frames / 60).

var fails := 0
var g: Node
var W: Node
const DT := 1.0 / 60.0
var _frames := 0


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GameConfig.start_mode = "new"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	W = root.get_node("Wanted")
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	root.get_node("Missions").abort()
	var want := OS.get_cmdline_user_args()
	var all := want.is_empty()
	if all or "graph" in want:
		_graph()
	if all or "drive" in want:
		await _drive()
	if all or "foot" in want:
		await _foot()
	if all or "water" in want:
		await _water()
	if all or "traffic" in want:
		await _traffic()
	if all or "police" in want:
		await _police()
	print("RESULT: %d failure(s)" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	quit(1 if fails > 0 else 0)


## In the river, allowing for the collision radius of a body leaning on the south rail (z=68.6).
func _wet(p: Vector3) -> bool:
	if p.z > TownLayout.SOUTH_RIVER_Z and p.z < TownLayout.SOUTH_RIVER_Z + 0.6 and p.x < TownLayout.RIVER_X0:
		return false
	return TownLayout.in_water(p)


## True when a body of this size fits at `pos` (probe starts inside buildings and fenced lots are skipped).
func _free(pos: Vector3, size: Vector3, yaw := 0.0) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = size
	q.shape = box
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, size.y * 0.5 + 0.15, 0))
	q.collision_mask = 1 | 4
	return g.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _tick() -> void:
	await physics_frame
	_frames += 1


## Moves every car except `keep` far away and freezes it, so lanes are empty.
func _clear_cars(keep: Array) -> void:
	for n in get_nodes_in_group("vehicles"):
		if n in keep:
			continue
		n.process_mode = Node.PROCESS_MODE_DISABLED
		n.global_position = Vector3(240, -20, 300)


func _release_inputs() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(a)


# ------------------------------------------------------------------ graph
func _graph() -> void:
	print("--- graph")
	var gr: RoadGraph = g.world.graph
	var ids := gr.astar.get_point_ids()
	var unreachable := 0
	for id in ids:
		if gr.astar.get_id_path(ids[0], id).is_empty():
			unreachable += 1
	check(unreachable == 0, "every road node reachable (%d nodes, %d unreachable)" % [ids.size(), unreachable])
	# every edge and every densified lane point stays out of the river; bridges are in the graph
	var wet := 0
	var edges := 0
	var off_deck := 0
	for id in ids:
		for o in gr.astar.get_point_connections(id):
			if o < id:
				continue
			edges += 1
			var a := gr.node_pos(id)
			var b := gr.node_pos(o)
			var n := int(a.distance_to(b))
			for i in n + 1:
				var p := a.lerp(b, float(i) / maxf(n, 1))
				if TownLayout.in_water(p):
					wet += 1
			# lane path of the edge both ways
			for pair in [[a, b], [b, a]]:
				var lp := RoadGraph.lane_path(PackedVector3Array(pair))
				var d: Vector3 = pair[1] - pair[0]
				d.y = 0.0
				d = d.normalized()
				for p in lp:
					if TownLayout.in_water(p):
						wet += 1
					var right := Vector3(-d.z, 0, d.x)
					var lat: float = (p - pair[0]).dot(right)
					if absf(lat - 2.5) > 0.05:
						off_deck += 1
	check(wet == 0, "no road edge or lane point in the river (%d edges, %d wet)" % [edges, wet])
	check(off_deck == 0, "edge lane paths all sit 2.5 m to the right of travel (%d off)" % off_deck)
	# east roads: eastbound on the bridge is south (+z), westbound north
	for z: float in TownLayout.EAST_ROAD_Z:
		var east := RoadGraph.lane_path(gr.find_path(Vector3(0, 0, z), Vector3(TownLayout.EAST_END_X, 0, z)))
		var west := RoadGraph.lane_path(gr.find_path(Vector3(TownLayout.EAST_END_X, 0, z), Vector3(0, 0, z)))
		var e_ok := true
		var w_ok := true
		var span := 0
		for p in east:
			if p.x > 90.0:
				span += 1
				e_ok = e_ok and p.z > z + 1.5 and p.z < z + 3.5
		for p in west:
			if p.x > 90.0:
				w_ok = w_ok and p.z < z - 1.5 and p.z > z - 3.5
		check(e_ok and span > 4, "eastbound lane on z=%d road stays south/right (%d points east of x=90)" % [int(z), span])
		check(w_ok, "westbound lane on z=%d road stays north/right" % int(z))
	var nb := RoadGraph.lane_path(gr.find_path(Vector3(TownLayout.BENTON_X, 0, 62), Vector3(TownLayout.BENTON_X, 0, -92)))
	var sb := RoadGraph.lane_path(gr.find_path(Vector3(TownLayout.BENTON_X, 0, -92), Vector3(TownLayout.BENTON_X, 0, 62)))
	var n_ok := true
	var s_ok := true
	for p in nb:
		n_ok = n_ok and p.x > TownLayout.BENTON_X + 1.5
	for p in sb:
		s_ok = s_ok and p.x < TownLayout.BENTON_X - 1.5
	check(n_ok, "northbound Benton Drive lane is east (right)")
	check(s_ok, "southbound Benton Drive lane is west (right)")
	# a route from the old district to Benton Drive uses a bridge
	var pth := gr.find_path(Vector3(-42, 0, 0), Vector3(TownLayout.BENTON_X, 0, -60))
	var has_mid := false
	for p in pth:
		has_mid = has_mid or (absf(p.x - 137.0) < 1.0 and TownLayout.BRIDGE_Z.has(p.z))
	check(has_mid, "path WHMH -> Benton/-60 passes a bridge midpoint node")


# ------------------------------------------------------------------ drive
## Drives `v` through `wps` using real input actions. Returns {t, ok, wet, deck_dev, min_speed...}.
func _drive_route(v, wps: Array, cruise: float, timeout: float, stats: Dictionary) -> bool:
	var i := 0
	var stuck := 0.0
	var f0 := _frames
	stats["wet"] = 0
	stats["max_deck_dev"] = 0.0
	stats["max_speed"] = 0.0
	stats["leg_times"] = []
	var leg_start := _frames
	while i < wps.size():
		await _tick()
		var t := float(_frames - f0) * DT
		if t > timeout:
			_release_inputs()
			stats["fail_at"] = i
			return false
		var wp: Vector3 = wps[i]
		var to: Vector3 = wp - v.global_position
		to.y = 0.0
		var dist: float = to.length()
		var corner := 0.0
		if i + 1 < wps.size():
			var nxt: Vector3 = wps[i + 1] - wp
			nxt.y = 0.0
			corner = absf(to.normalized().angle_to(nxt.normalized()))
		var arrive := 7.0 if corner > 0.5 else 9.0
		if dist < arrive:
			i += 1
			if corner > 0.5:
				stats["leg_times"].append(snappedf(t, 0.1))
			continue
		var local: Vector3 = v.global_transform.basis.inverse() * to
		var ang := atan2(local.x, -local.z)
		var s := clampf(ang * 1.8, -1.0, 1.0)
		Input.action_release("move_left")
		Input.action_release("move_right")
		if s > 0.0:
			Input.action_press("move_right", s)
		else:
			Input.action_press("move_left", -s)
		var limit := cruise * clampf(1.2 - absf(ang) / 0.9, 0.35, 1.0)
		if corner > 0.5:
			limit = minf(limit, lerpf(8.0, cruise, clampf((dist - 10.0) / 40.0, 0.0, 1.0)))
		if v.speed < limit:
			Input.action_release("move_back")
			Input.action_press("move_forward")
		elif v.speed > limit + 2.0:
			Input.action_release("move_forward")
			Input.action_press("move_back")
		else:
			Input.action_release("move_back")
			Input.action_release("move_forward")
		if absf(v.speed) < 0.5 and v.speed < limit:
			stuck += DT
			if stuck > 4.0:
				_release_inputs()
				stats["stuck_at"] = v.global_position
				stats["fail_at"] = i
				return false
		else:
			stuck = 0.0
		stats["max_speed"] = maxf(stats["max_speed"], v.speed)
		var p: Vector3 = v.global_position
		if TownLayout.in_water(p):
			stats["wet"] += 1
		for bz: float in TownLayout.BRIDGE_Z:
			if p.x > TownLayout.RIVER_X0 and p.x < TownLayout.RIVER_X1 and absf(p.z - bz) < 12.0:
				stats["max_deck_dev"] = maxf(stats["max_deck_dev"], absf(p.z - bz))
	_release_inputs()
	stats["total"] = float(_frames - f0) * DT
	return true


func _drive() -> void:
	print("--- drive loop WHMH -> Veterans -> Benton -> North bridge -> back")
	var car  = g.mission_car
	_clear_cars([car])
	var p = g.player
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-42, 0.05, 0.0))   # facing east on z=0
	car.speed = 0.0
	car.reset_physics_interpolation()
	p.teleport_to(car.global_position + Vector3(-2.5, 0, 0))
	p.enter_vehicle(car)
	await _tick()
	check(p.in_vehicle == car, "player at the wheel of Corey's Buick")
	var wps := [
		Vector3(0, 0, 0), Vector3(60, 0, 0), Vector3(110, 0, 0), Vector3(137, 0, 0), Vector3(164, 0, 0),
		Vector3(186, 0, 0),
		Vector3(186, 0, -30), Vector3(186, 0, -60),
		Vector3(164, 0, -60), Vector3(137, 0, -60), Vector3(110, 0, -60), Vector3(60, 0, -60), Vector3(0, 0, -60),
		Vector3(0, 0, -30), Vector3(0, 0, 0),
		Vector3(-42, 0, 0),
	]
	var dog = g.dog
	for cruise: float in [12.0, 18.0]:
		car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-42, 0.05, 0.0))
		car.speed = 0.0
		car.reset_physics_interpolation()
		var st := {}
		var ok: bool = await _drive_route(car, wps, cruise, 240.0, st)
		print("  stats: ", st)
		check(ok, "cruise %d: reached every waypoint with real throttle and steering" % int(cruise))
		if ok:
			var t: float = st["total"]
			print("ROUND_TRIP_SECONDS (sim) cruise cap %d m/s (peak %.1f m/s): %.1f s over %d m" % [int(cruise), st["max_speed"], t, 576])
			check(t > 25.0 and t < 120.0, "round trip at %d m/s took %.1fs (design target 60-90 s; accepted 25-120)" % [int(cruise), t])
			if t < 60.0 or t > 90.0:
				print("  NOTE: round trip %.1fs outside the 60-90s design target" % t)
		check(int(st["wet"]) == 0, "cruise %d: never in the river while driving (%d wet frames)" % [int(cruise), int(st["wet"])])
		check(float(st["max_deck_dev"]) < 5.5, "cruise %d: stayed on the decks (max deviation %.2f m)" % [int(cruise), float(st["max_deck_dev"])])
		check(not st.has("stuck_at"), "cruise %d: never stuck" % int(cruise))
		if cruise == 12.0:
			check(dog.mode == dog.Mode.IN_CAR and dog.global_position.distance_to(car.global_position) < 3.0, "Oz rode along in the Buick for the whole loop (mode %d)" % dog.mode)
	p.exit_vehicle()
	car.reset_home()
	_release_inputs()


# ------------------------------------------------------------------ foot
func _walk_to(pt: Vector3, dest: Vector3, secs: float, sprint := true) -> Dictionary:
	var p = g.player
	p.teleport_to(pt)
	await _tick()
	var wet := 0
	var t := 0.0
	var res := {"wet": 0, "arrived": false, "t": 0.0, "end": pt}
	while t < secs:
		var d: Vector3 = dest - p.global_position
		d.y = 0.0
		if d.length() < 1.5:
			res["arrived"] = true
			break
		g.cam_rig.yaw = atan2(-d.x, -d.z)
		Input.action_press("move_forward")
		if sprint:
			Input.action_press("sprint")
		await _tick()
		t += DT
		if _wet(p.global_position):
			wet += 1
	_release_inputs()
	res["wet"] = wet
	res["t"] = t
	res["end"] = p.global_position
	return res


func _foot() -> void:
	print("--- on foot across both bridges, Oz following")
	_clear_cars([])
	W.reset()
	var p = g.player
	var dog = g.dog
	for bz: float in TownLayout.BRIDGE_Z:
		var r := await _walk_to(Vector3(100, 0.1, bz + 3.0), Vector3(176, 0.1, bz + 3.0), 40.0)
		print("  bridge z=%d on foot (sprint): %s" % [int(bz), r])
		check(r["arrived"] and int(r["wet"]) == 0, "walked across bridge z=%d east in %.1fs, never wet" % [int(bz), r["t"]])
		r = await _walk_to(Vector3(176, 0.1, bz - 3.0), Vector3(100, 0.1, bz - 3.0), 40.0, false)
		check(r["arrived"] and int(r["wet"]) == 0, "walked across bridge z=%d back west at walking pace in %.1fs, never wet" % [int(bz), r["t"]])
	# Oz follows on foot across the Veterans bridge
	dog.mode = dog.Mode.FOLLOW
	p.teleport_to(Vector3(104, 0.1, 3.0))
	dog.global_position = Vector3(102, 0.1, 3.0)
	dog.velocity = Vector3.ZERO
	for i in 60:
		await _tick()
	var wet := 0
	var t := 0.0
	var oz_ok := false
	while t < 40.0:
		var d: Vector3 = Vector3(176, 0, 3.0) - p.global_position
		d.y = 0.0
		if d.length() < 1.5:
			break
		g.cam_rig.yaw = atan2(-d.x, -d.z)
		Input.action_press("move_forward")
		await _tick()
		t += DT
		if TownLayout.in_water(dog.global_position):
			wet += 1
	_release_inputs()
	for i in 240:
		await _tick()
		if dog.global_position.distance_to(p.global_position) < 12.0:
			oz_ok = true
			break
	check(wet == 0, "Oz never in the river following across the bridge (%d wet frames)" % wet)
	check(oz_ok and dog.global_position.x > 150.0, "Oz made it across to the east bank (x %.1f, %.1f m from Aaron)" % [dog.global_position.x, dog.global_position.distance_to(p.global_position)])


# ------------------------------------------------------------------ water probes
func _water() -> void:
	print("--- river probes on foot and by car")
	_clear_cars([g.mission_car])
	W.reset()
	var p = g.player
	var wet_total := 0
	var runs := 0
	var inside := 0
	var starts: Array = []
	# west bank, pushing east toward mid-river, away from bridge approaches and straight at them
	for z in [-88.0, -75.0, -60.0, -50.0, -40.0, -30.0, -20.0, -10.0, 0.0, 10.0, 20.0, 35.0, 50.0, 60.0, 66.0]:
		starts.append([Vector3(114.0, 0.1, z), Vector3(137.0, 0.1, z)])
	# east bank pushing west
	for z in [-88.0, -66.0, -60.0, -50.0, -30.0, -20.0, -10.0, 0.0, 10.0, 30.0, 50.0, 62.0]:
		starts.append([Vector3(161.0, 0.1, z), Vector3(137.0, 0.1, z)])
	# diagonal into the bank next to a bridge deck
	starts.append([Vector3(108, 0.1, 12.0), Vector3(135, 0.1, 5.0)])
	starts.append([Vector3(108, 0.1, -12.0), Vector3(135, 0.1, -5.0)])
	starts.append([Vector3(108, 0.1, -48.0), Vector3(135, 0.1, -55.0)])
	starts.append([Vector3(108, 0.1, -72.0), Vector3(135, 0.1, -65.0)])
	# south bank (the river strip along the old south edge)
	for x in [60.0, 90.0, 110.0, 165.0, 175.0, 230.0]:
		starts.append([Vector3(x, 0.1, 64.0), Vector3(x, 0.1, 85.0)])
	var skipped := 0
	for s in starts:
		if not _free(s[0], Vector3(0.9, 1.7, 0.9)):
			skipped += 1
			continue
		var r := await _walk_to(s[0], s[1], 2.6)
		runs += 1
		wet_total += int(r["wet"])
		if int(r["wet"]) > 0:
			print("  WET foot probe from ", s[0], " toward ", s[1], " ended ", r["end"])
	check(wet_total == 0 and runs >= 25, "on foot: %d probes toward the water (%d starts inside props skipped), %d wet frames" % [runs, skipped, wet_total])
	# by car, full throttle, no steering
	var car  = g.mission_car
	car.process_mode = Node.PROCESS_MODE_INHERIT
	var cwet := 0
	var cruns := 0
	var cstarts: Array = []
	for z in [-85.0, -70.0, -45.0, -30.0, -12.0, 12.0, 40.0, 60.0]:
		cstarts.append([Vector3(113.0, 0.05, z), Vector3(137.0, 0.05, z)])
	for z in [-85.0, -45.0, -30.0, 12.0, 40.0, 55.0]:
		cstarts.append([Vector3(176.0, 0.05, z), Vector3(137.0, 0.05, z)])
	for x in [0.0, 60.0, 112.0, 165.0, 175.0, 215.0]:
		cstarts.append([Vector3(x, 0.05, 50.0), Vector3(x, 0.05, 95.0)])
	# diagonal hits at the bridge flanks
	cstarts.append([Vector3(96, 0.05, 3.0), Vector3(137, 0.05, 20.0)])
	cstarts.append([Vector3(96, 0.05, -3.0), Vector3(137, 0.05, -20.0)])
	cstarts.append([Vector3(96, 0.05, -57.0), Vector3(137, 0.05, -40.0)])
	cstarts.append([Vector3(96, 0.05, -63.0), Vector3(137, 0.05, -80.0)])
	cstarts.append([Vector3(176, 0.05, 3.0), Vector3(137, 0.05, 20.0)])
	cstarts.append([Vector3(176, 0.05, -63.0), Vector3(137, 0.05, -80.0)])
	cstarts.append([Vector3(100, 0.05, 0.0), Vector3(137, 0.05, 6.8)])    # grazing the deck edge
	var cskipped := 0
	for s in cstarts:
		var d: Vector3 = s[1] - s[0]
		if not _free(s[0], Vector3(2.2, 1.4, 5.2), atan2(-d.x, -d.z)):
			cskipped += 1
			print("  skipped car start ", s[0])
			continue
		d.y = 0.0
		car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), s[0])
		car.speed = 0.0
		car.velocity = Vector3.ZERO
		p.teleport_to(s[0] + Vector3(0, 0, 0))
		p.enter_vehicle(car)
		await _tick()
		Input.action_press("move_forward")
		var w := 0
		var minb := 0.0
		for i in 60 * 5:
			await _tick()
			if _wet(car.global_position):
				w += 1
		_release_inputs()
		cruns += 1
		cwet += w
		if car.global_position.y < -2.0:
			cwet += 1000
			print("  FELL car probe from ", s[0], " ended ", car.global_position)
		if w > 0:
			print("  WET car probe from ", s[0], " toward ", s[1], " ended ", car.global_position, " speed ", car.speed)
		p.exit_vehicle()
	check(cwet == 0 and cruns >= 16, "by car at full throttle: %d probes toward the water (%d starts inside props skipped), %d wet frames" % [cruns, cskipped, cwet])
	car.reset_home()


# ------------------------------------------------------------------ traffic
func _lane_state(pos: Vector3, h: Vector3) -> int:
	# 1 right lane, 0 wrong lane, -1 not checkable. East roads (away from junctions) and Benton Drive.
	for z: float in TownLayout.EAST_ROAD_Z:
		if absf(pos.z - z) < 5.0 and pos.x > 96.0 and pos.x < TownLayout.EAST_END_X - 4.0 and absf(pos.x - TownLayout.BENTON_X) > 9.0 and absf(h.x) > 0.9:
			return 1 if (pos.z - z) * h.x > 0.0 else 0
	if absf(pos.x - TownLayout.BENTON_X) < 4.8 and absf(h.z) > 0.9:
		var near := false
		for z: float in TownLayout.EAST_ROAD_Z:
			near = near or absf(pos.z - z) < 9.0
		if not near:
			return 1 if (pos.x - TownLayout.BENTON_X) * -h.z > 0.0 else 0
	return -1


func _traffic() -> void:
	print("--- ambient traffic across the bridges")
	W.reset()
	var player = g.player
	player.teleport_to(Vector3(140, 0.1, 30))   # nobody parks on the road in front of the cars
	var cars: Array = []
	# eastbound and westbound cars right at the bridge approaches, headed across
	var specs := [
		[Vector3(96, 0.05, 2.5), -PI / 2.0, Vector3(186, 0, -60)],       # eastbound over Veterans, then north
		[Vector3(96, 0.05, -57.5), -PI / 2.0, Vector3(186, 0, 62)],      # eastbound over the north bridge
		[Vector3(190, 0.05, 2.5 * -1.0 - 0.0), PI / 2.0, Vector3(-60, 0, 0)],  # placeholder, fixed below
		[Vector3(215, 0.05, -62.5), PI / 2.0, Vector3(-60, 0, -60)],     # westbound over north
		[Vector3(215, 0.05, -2.5), PI / 2.0, Vector3(-60, 0, 60)],       # westbound over Veterans
	]
	specs[2] = [Vector3(190, 0.05, -2.5), PI / 2.0, Vector3(-60, 0, 0)]
	for s in specs:
		var c  = g._make_car(s[0], s[1], Color(0.5, 0.5, 0.5), "TestTraffic", true, true, "sedan")
		c.set_path(RoadGraph.lane_path(g.world.graph.find_path(c.global_position, s[2])))
		cars.append(c)
	var all_traffic: Array = []
	for n in get_nodes_in_group("vehicles"):
		if n.get("traffic") and n.process_mode != Node.PROCESS_MODE_DISABLED:
			all_traffic.append(n)
	var good := 0
	var bad := 0
	var wet := 0
	var fell := 0
	var crossed := {}      # "bridge|dir" -> true
	var deck_dev := 0.0
	var last_x := {}
	var stalled := {}
	var last_pos := {}
	var t := 0.0
	while t < 150.0:
		await _tick()
		t += DT
		if _frames % 6 != 0:
			continue
		for c in all_traffic:
			if not is_instance_valid(c):
				continue
			var pos: Vector3 = c.global_position
			if pos.y < -1.0:
				fell += 1
			if TownLayout.in_water(pos):
				wet += 1
			var id: int = c.get_instance_id()
			if last_x.has(id):
				for bi in TownLayout.BRIDGE_Z.size():
					var bz: float = TownLayout.BRIDGE_Z[bi]
					if absf(pos.z - bz) < 6.0:
						if last_x[id] < 137.0 and pos.x >= 137.0:
							crossed["b%d east" % bi] = true
						if last_x[id] > 137.0 and pos.x <= 137.0:
							crossed["b%d west" % bi] = true
			last_x[id] = pos.x
			for bz: float in TownLayout.BRIDGE_Z:
				if pos.x > TownLayout.RIVER_X0 and pos.x < TownLayout.RIVER_X1 and absf(pos.z - bz) < 12.0:
					deck_dev = maxf(deck_dev, absf(pos.z - bz))
			if c.speed < 3.0:
				continue
			var h: Vector3 = -c.global_transform.basis.z
			h.y = 0.0
			h = h.normalized()
			var r := _lane_state(pos, h)
			if r == 1:
				good += 1
			elif r == 0:
				bad += 1
				print("  wrong lane at ", pos, " heading ", h)
		# stall watch: a traffic car that has not moved 1 m in 20 s
		if _frames % 600 == 0:
			for c in all_traffic:
				if not is_instance_valid(c):
					continue
				var id2: int = c.get_instance_id()
				if last_pos.has(id2) and (last_pos[id2] as Vector3).distance_to(c.global_position) < 1.0 and c.global_position.x > 90.0:
					stalled[id2] = [c.display_name, c.global_position, c.process_mode, c.speed]
				last_pos[id2] = c.global_position
	print("  lane samples good=%d bad=%d wet=%d fell=%d deck_dev=%.2f crossings=%s stalled=%s" % [good, bad, wet, fell, deck_dev, crossed.keys(), stalled.values()])
	check(wet == 0 and fell == 0, "no traffic car entered the water or fell (%d, %d)" % [wet, fell])
	check(good > 100 and bad <= good * 0.02, "traffic keeps right on the east roads (%d right, %d wrong)" % [good, bad])
	check(deck_dev < 5.5, "traffic stayed on the decks (max deviation %.2f m)" % deck_dev)
	for k in ["b0 east", "b0 west", "b1 east", "b1 west"]:
		check(crossed.has(k), "traffic crossed %s" % k)
	check(stalled.is_empty(), "no traffic car stalled for 20 s (%d)" % stalled.size())
	for c in cars:
		c.queue_free()


# ------------------------------------------------------------------ police
func _make_cruiser(pos: Vector3, yaw: float) :
	var car = load("res://scripts/actors/police_car.gd").new()
	car.graph = g.world.graph
	car.position = pos
	car.rotation.y = yaw
	g.actors.add_child(car)
	return car


func _police() -> void:
	print("--- police pursuit across both bridges")
	_clear_cars([g.mission_car])
	W.reset()
	for u in get_nodes_in_group("police_units"):
		u.queue_free()
	var p = g.player
	var cases := [
		["Veterans west->east", Vector3(60, 0.1, 0), Vector3(172, 0.1, 6), PI / 2.0 * -1.0 + PI, 0],
		["Veterans east->west", Vector3(190, 0.1, 6), Vector3(60, 0.1, 6), PI / 2.0, 0],
		["North east->west", Vector3(200, 0.1, -60), Vector3(70, 0.1, -66), PI / 2.0, 1],
		["North west->east", Vector3(60, 0.1, -60), Vector3(176, 0.1, -66), -PI / 2.0, 1],
	]
	for c in cases:
		for u in get_nodes_in_group("police_units"):
			u.queue_free()
		W.reset()
		await _tick()
		p.teleport_to(c[2])
		p.input_enabled = false   # standing target; arrest logic is not under test
		W.commit_crime("theft_job", p.global_position, true)
		W.last_known_pos = c[2]
		await _tick()
		var dd: Vector3 = c[2] - c[1]
		var car = _make_cruiser(c[1], atan2(-dd.x, -dd.z))   # facing the player
		await _tick()
		var t := 0.0
		var wet := 0
		var reached := false
		var dev := 0.0
		var crossed := false
		var start_side := signf(c[1].x - 137.0)
		var slow_t := 0.0
		var last_car_pos := Vector3.ZERO
		var last_car_speed := 0.0
		var worst_slow := 0.0
		while t < 60.0:
			await _tick()
			t += DT
			if not is_instance_valid(car):
				print("~ cruiser freed at t=%.1f heat=%d state=%s player=%s last car pos %s speed %.1f" % [t, W.heat, W.state, p.global_position, last_car_pos, last_car_speed])
				break
			p.global_position = c[2]
			W.last_known_pos = c[2]
			last_car_pos = car.global_position
			last_car_speed = car.speed
			if TownLayout.in_water(car.global_position):
				wet += 1
			var bz: float = TownLayout.BRIDGE_Z[c[4]]
			if car.global_position.x > TownLayout.RIVER_X0 and car.global_position.x < TownLayout.RIVER_X1:
				dev = maxf(dev, absf(car.global_position.z - bz))
			if signf(car.global_position.x - 137.0) != start_side and absf(car.global_position.z - bz) < 6.0:
				crossed = true
			if absf(car.speed) < 1.0 and car.global_position.distance_to(c[2]) > 15.0:
				slow_t += DT
				worst_slow = maxf(worst_slow, slow_t)
			else:
				slow_t = 0.0
			if car.global_position.distance_to(c[2]) < 24.0 or not car.has_driver:   # units dismount ~22 m from a pedestrian
				reached = true
				break
		print("  [%s] reached=%s crossed=%s t=%.1fs dev=%.2f wet=%d worst_stall=%.1fs" % [c[0], reached, crossed, t, dev, wet, worst_slow])
		check(reached and crossed and wet == 0 and dev < 5.5 and worst_slow < 5.0, "cruiser pursued across: %s (%.1fs)" % [c[0], t])
		if is_instance_valid(car):
			car.queue_free()
		p.input_enabled = true
	# player in the Buick drives the full loop with heat 2 and a cruiser on the tail
	print("  chase: Buick loop with cruisers")
	for u in get_nodes_in_group("police_units"):
		u.queue_free()
	W.reset()
	var buick  = g.mission_car
	buick.process_mode = Node.PROCESS_MODE_INHERIT
	buick.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(40, 0.05, 0.0))
	buick.speed = 0.0
	p.teleport_to(buick.global_position + Vector3(-2.5, 0, 0))
	p.enter_vehicle(buick)
	await _tick()
	W.commit_crime("theft_job", p.global_position, true)
	var cruiser = _make_cruiser(Vector3(0, 0.1, 0), -PI / 2.0)
	var wps := [
		Vector3(70, 0, 0), Vector3(110, 0, 0), Vector3(137, 0, 0), Vector3(164, 0, 0), Vector3(186, 0, 0),
		Vector3(186, 0, -30), Vector3(186, 0, -60),
		Vector3(164, 0, -60), Vector3(137, 0, -60), Vector3(110, 0, -60), Vector3(60, 0, -60), Vector3(0, 0, -60),
	]
	# keep wanted level high while we drive
	var st := {}
	var keep := true
	_chase_watch(cruiser, st)
	var ok := await _drive_route(buick, wps, 22.0, 120.0, st)
	keep = false
	check(ok, "Buick completed the chase loop (%s)" % str(st.get("fail_at", "")))
	check(int(st["wet"]) == 0, "chase: player never in the river")
	var cwet: int = cruiser_wet
	print("  chase: cruiser wet frames=%d, min gap %.1f max gap %.1f, units=%d" % [cwet, chase_min_gap, chase_max_gap, get_nodes_in_group("police_units").size()])
	check(cwet == 0, "chase: no cruiser entered the river")
	check(chase_max_gap < 110.0, "chase: cruiser kept up across both bridges, never wedged (max gap %.1f m)" % chase_max_gap)
	p.exit_vehicle()
	for u in get_nodes_in_group("police_units"):
		u.queue_free()
	W.reset()


var _chase_n := 0
var cruiser_wet := 0
var chase_min_gap := 1.0e9
var chase_max_gap := 0.0


func _chase_watch(cruiser, _st: Dictionary) -> void:
	cruiser_wet = 0
	chase_min_gap = 1.0e9
	chase_max_gap = 0.0
	var timer := Timer.new()
	timer.wait_time = 0.1
	root.add_child(timer)
	timer.timeout.connect(func():
		for u in get_nodes_in_group("police_cars"):
			if TownLayout.in_water(u.global_position):
				cruiser_wet += 1
		if is_instance_valid(cruiser):
			var d: float = cruiser.global_position.distance_to(g.player.global_position)
			chase_min_gap = minf(chase_min_gap, d)
			chase_max_gap = maxf(chase_max_gap, d)
			_chase_n += 1
			if absf(cruiser.speed) < 1.0 and _chase_n > 30:
				var cs := ""
				for i in cruiser.get_slide_collision_count():
					var cc = cruiser.get_slide_collision(i)
					cs += " %s@%s n=%s" % [cc.get_collider().name, cc.get_position().snapped(Vector3(0.1, 0.1, 0.1)), cc.get_normal().snapped(Vector3(0.1, 0.1, 0.1))]
				print("~ cruiser slow t+%.1f at %s yaw %.0f path_i %d/%d reverse_t %.1f st %s cols:%s" % [_chase_n * 0.1, cruiser.global_position.snapped(Vector3(0.1, 0.1, 0.1)), rad_to_deg(cruiser.rotation.y), cruiser._path_i, cruiser._path.size(), cruiser._reverse_t, W.state, cs])
			if _chase_n % 30 == 0:
				print("    chase t+%.0fs gap %.0f cruiser at %s speed %.1f heat %d state %s" % [_chase_n * 0.1, d, cruiser.global_position.snapped(Vector3.ONE), cruiser.speed, W.heat, W.state]))
	timer.start()
