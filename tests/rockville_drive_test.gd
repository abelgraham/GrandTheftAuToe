extends SceneTree
## Rockville expansion: real driving from the old west edge to Rockville Main Street and Cross Street,
## prop clearance along every road, continuous ground, graph connectivity both ways, traffic and police
## spawn bounds, Sauk Rapids bridges still connected.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . -s tests/rockville_drive_test.gd [-- graph clear ground drive traffic]
## Driving screenshots (virtual monitor only): gta-virtual-test -s tests/rockville_drive_test.gd -- drive shots=/tmp/rv

var fails := 0
var g: Node
const DT := 1.0 / 60.0
var _frames := 0
var shots_dir := ""


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GameConfig.start_mode = "new"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	root.get_node("Missions").abort()
	var want: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots_dir = a.substr(6)
			DirAccess.make_dir_recursive_absolute(shots_dir)
		else:
			want.append(a)
	var all := want.is_empty()
	if all or "graph" in want:
		_graph()
	if all or "ground" in want:
		await _ground()
	if all or "clear" in want:
		await _clear()
	if all or "drive" in want:
		await _drive()
	if all or "stoneys" in want:
		await _stoneys_arrival()
	if all or "traffic" in want:
		await _traffic()
	print("RESULT: %d failure(s)" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	quit(1 if fails > 0 else 0)


func _tick() -> void:
	await physics_frame
	_frames += 1


func _release_inputs() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(a)


func _clear_cars(keep: Array) -> void:
	for n in get_nodes_in_group("vehicles"):
		if n in keep:
			continue
		n.process_mode = Node.PROCESS_MODE_DISABLED
		n.global_position = Vector3(240, -20, 300)


func _path_len(path: PackedVector3Array) -> float:
	var l := 0.0
	for i in path.size() - 1:
		l += path[i].distance_to(path[i + 1])
	return l


# ------------------------------------------------------------------ graph
func _graph() -> void:
	print("--- graph")
	var gr: RoadGraph = g.world.graph
	var ids := gr.astar.get_point_ids()
	var unreachable := 0
	var out := 0
	for id in ids:
		if gr.astar.get_id_path(ids[0], id).is_empty():
			unreachable += 1
		var p := gr.node_pos(id)
		if p.x < TownLayout.X_MIN or p.x > TownLayout.X_MAX or p.z < TownLayout.Z_MIN or p.z > TownLayout.Z_MAX:
			out += 1
	check(unreachable == 0, "every road node reachable (%d nodes, %d unreachable)" % [ids.size(), unreachable])
	check(out == 0, "every node inside the world limits (%d outside)" % out)
	var rock := Vector3(TownLayout.ROCKVILLE_CENTER.x, 0, TownLayout.ROCKVILLE_Z)
	var there := gr.find_path(Vector3(-42, 0, 0), rock)
	var back := gr.find_path(rock, Vector3(-42, 0, 0))
	check(there.size() >= 5 and back.size() >= 5, "path St. Cloud (WHMH) -> Rockville centre and back exists (%d / %d nodes)" % [there.size(), back.size()])
	check(absf(there[there.size() - 1].x - rock.x) < 1.0 and absf(back[back.size() - 1].x + 42.0) < 30.0, "paths end at their destinations")
	print("  road length WHMH -> Rockville centre: %.0f m (graph centre line)" % _path_len(there))
	# lane paths: westbound on the highway is the north (right) lane, then the jog and Main Street
	var lane := RoadGraph.lane_path(there)
	var on_hwy := 0
	var lane_ok := true
	for p in lane:
		if p.x < -100.0 and p.x > -314.0 and absf(p.z) < 20.0:
			on_hwy += 1
			lane_ok = lane_ok and p.z < -1.5 and p.z > -3.5
	check(on_hwy > 10 and lane_ok, "westbound Hwy 23 lane stays on the right (north) side (%d lane points)" % on_hwy)
	# every named place has a node near it
	for spec in [["ST_AUGUSTA_STOP", TownLayout.ST_AUGUSTA_STOP], ["FARM_STAND", TownLayout.FARM_STAND], ["ROCKVILLE_COOP", TownLayout.ROCKVILLE_COOP], ["STONEYS_LOT", TownLayout.STONEYS_LOT]]:
		var p: Vector3 = spec[1]
		var n := gr.node_pos(gr.nearest(p))
		check(Vector2(n.x, n.z).distance_to(Vector2(p.x, p.z)) < 60.0, "%s within 60 m of a road node (%.0f m)" % [spec[0], Vector2(n.x, n.z).distance_to(Vector2(p.x, p.z))])
	# Sauk Rapids still reachable across both bridges from both sides
	var pth := gr.find_path(Vector3(-42, 0, 0), Vector3(TownLayout.BENTON_X, 0, -60))
	var mids := 0
	for p in pth:
		if absf(p.x - 137.0) < 1.0 and TownLayout.BRIDGE_Z.has(p.z):
			mids += 1
	check(mids >= 1, "St. Cloud -> Benton/-60 crosses a bridge node")
	for z: float in TownLayout.BRIDGE_Z:
		var q := gr.find_path(rock, Vector3(TownLayout.BENTON_X, 0, z))
		var bridged := false
		for p in q:
			bridged = bridged or (absf(p.x - 137.0) < 1.0 and TownLayout.BRIDGE_Z.has(p.z))
		check(bridged and q.size() > 6, "Rockville -> Benton Drive z=%d crosses a bridge" % int(z))
		var q2 := gr.find_path(Vector3(-42, 0, z), Vector3(TownLayout.BENTON_X, 0, z))
		var b2 := false
		for p in q2:
			b2 = b2 or (absf(p.x - 137.0) < 1.0 and absf(p.z - z) < 0.5)
		check(b2, "St. Cloud z=%d -> Benton Drive z=%d crosses its own bridge" % [int(z), int(z)])
	var wet := 0
	for id in ids:
		for o in gr.astar.get_point_connections(id):
			var a := gr.node_pos(id)
			var b := gr.node_pos(o)
			for i in int(a.distance_to(b)) + 1:
				if TownLayout.in_water(a.lerp(b, float(i) / maxf(a.distance_to(b), 1.0))):
					wet += 1
	check(wet == 0, "no road edge in water (%d wet samples)" % wet)
	# the far_end rule: ends near the player first
	var rock_end := gr.far_end(rock, GameConfig.UNIT_MIN_SPAWN_DISTANCE)
	check(gr.node_pos(rock_end).distance_to(rock) <= 400.0, "police spawn end for a player in Rockville is within 400 m (%.0f)" % gr.node_pos(rock_end).distance_to(rock))
	var home_end := gr.far_end(Vector3(0, 0, 0), GameConfig.UNIT_MIN_SPAWN_DISTANCE)
	check(gr.node_pos(home_end).distance_to(Vector3.ZERO) <= 400.0, "police spawn end for a player in St. Cloud is within 400 m (%.0f)" % gr.node_pos(home_end).distance_to(Vector3.ZERO))


# ------------------------------------------------------------------ ground
func _ground() -> void:
	print("--- ground")
	await _tick()
	var gaps := 0
	var n := 0
	var gap_list: Array[Vector2] = []
	var x := TownLayout.X_MIN + 1.0
	while x < TownLayout.X_MAX:
		var z := TownLayout.Z_MIN + 3.0
		while z < TownLayout.Z_MAX - 2.0:
			n += 1
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, -2.0, z), Vector3(x, 0.5, z), 1)   # from below: the slab's underside
			var h: Dictionary = g.get_world_3d().direct_space_state.intersect_ray(q)
			if h.is_empty() or absf(h["position"].y + 1.0) > 0.02:
				gaps += 1
				if gap_list.size() < 8:
					gap_list.append(Vector2(x, z))
			z += 6.0
		x += 6.0
	print("  gaps: ", gap_list)
	check(gaps == 0, "ground collider continuous across x %d..%d (%d samples, %d gaps)" % [TownLayout.X_MIN, TownLayout.X_MAX, n, gaps])
	# the road surface itself: flat ground under every highway / main street / cross street metre
	var bad := 0
	var pts: Array[Vector2] = []
	x = -90.0
	while x > -525.0:
		pts.append(Vector2(x, 0.0 if x > -320.0 else TownLayout.ROCKVILLE_Z))
		x -= 3.0
	for z in range(0, 25, 3):
		pts.append(Vector2(TownLayout.HWY_JOG_X, z))
	for z in range(-50, 59, 3):
		pts.append(Vector2(TownLayout.ROCKVILLE_CROSS_X, z))
	for p in pts:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 0.5, p.y), Vector3(p.x, -3.0, p.y), 1)
		var h: Dictionary = g.get_world_3d().direct_space_state.intersect_ray(q)
		if h.is_empty() or absf(h["position"].y) > 0.02:
			bad += 1
	check(bad == 0, "flat solid ground under every road sample (%d samples, %d bad)" % [pts.size(), bad])
	# old west wall: no barrier where the highway crosses x=-98 and none at the old x=-89 barrier
	for x0: float in [-89.0, -98.0, -101.0]:
		check(_free(Vector3(x0, 0, 0), Vector3(2.0, 1.6, 8.0)), "no wall or barrier on Hwy 23 at x=%d" % int(x0))
	check(not _free(Vector3(TownLayout.X_MIN - 3.0, 0, 0), Vector3(2.0, 1.6, 8.0)), "boundary wall now stands at the new west limit")
	check(not _free(Vector3(-89.0, 0, 60.0), Vector3(1.0, 1.0, 6.0)), "z=60 road still closed at the old edge (barrier kept)")
	check(not _free(Vector3(-300.0, 0, 68.7), Vector3(8.0, 1.0, 1.0)), "south river rail continues west under Hwy 23")


# ------------------------------------------------------------------ clearance
func _free(pos: Vector3, size: Vector3, yaw := 0.0) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = size
	q.shape = box
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, size.y * 0.5 + 0.15, 0))
	q.collision_mask = 1
	return g.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _clear() -> void:
	print("--- road clearance (car-sized box along both lanes of every new road)")
	await _tick()
	var blocked: Array[String] = []
	var checks := 0
	var car := Vector3(2.2, 1.5, 4.8)
	var zr := TownLayout.ROCKVILLE_Z
	# Hwy 23, both lanes, x -90 .. -325
	var x := -92.0
	while x > -324.0:
		for lz in [-2.5, 2.5]:
			checks += 1
			if not _free(Vector3(x, 0, lz), car, PI / 2.0):
				blocked.append("hwy x=%d lz=%.1f" % [int(x), lz])
		x -= 3.0
	for z in range(3, 22, 3):
		for lx in [-2.5, 2.5]:
			checks += 1
			if not _free(Vector3(TownLayout.HWY_JOG_X + lx, 0, z), car):
				blocked.append("jog z=%d" % z)
	x = -316.0
	while x > TownLayout.ROCKVILLE_X_WEST + 2.0:
		for lz in [-2.5, 2.5]:
			checks += 1
			if not _free(Vector3(x, 0, zr + lz), car, PI / 2.0):
				blocked.append("main x=%d lz=%.1f" % [int(x), lz])
		x -= 3.0
	var z := -49.0
	while z < 58.0:
		for lx in [-2.5, 2.5]:
			checks += 1
			if not _free(Vector3(TownLayout.ROCKVILLE_CROSS_X + lx, 0, z), car):
				blocked.append("cross z=%d" % int(z))
		z += 3.0
	print("  blocked: ", blocked.slice(0, 12))
	check(blocked.is_empty(), "no prop or building intrudes on any lane (%d car boxes, %d blocked)" % [checks, blocked.size()])
	# named stops are reachable: a car fits at the pull-in point and on the apron
	check(_free(Vector3(TownLayout.ST_AUGUSTA_STOP.x, 0, TownLayout.ST_AUGUSTA_STOP.z), car), "car fits at ST_AUGUSTA_STOP")
	check(_free(Vector3(TownLayout.FARM_STAND.x, 0, TownLayout.FARM_STAND.z), car), "car fits at FARM_STAND")
	# the town-centre blocks are free of props except roads (nothing of mine collides there)
	var props := 0
	for sx in range(-515, -385, 10):
		for sz in range(-45, 56, 10):
			var onroad := absf(sz - zr) < 6.0 or absf(sx - TownLayout.ROCKVILLE_CROSS_X) < 6.0
			if not onroad and not _free(Vector3(sx, 0, sz), Vector3(1, 1, 1)):
				props += 1
	print("  town-centre colliders found (town worker's, if any): %d" % props)


# ------------------------------------------------------------------ drive
## Drives `v` through `wps` using real input actions (same controller as town_drive_test).
func _drive_route(v, wps: Array, cruise: float, timeout: float, stats: Dictionary) -> bool:
	var i := 0
	var stuck := 0.0
	var f0 := _frames
	stats["max_speed"] = 0.0
	stats["hits"] = 0
	stats["x_times"] = {}
	var shot_x := [-100.0, -150.0, -190.0, -268.0, -310.0, -335.0, -400.0, -440.0]
	var shot_i := 0
	while i < wps.size():
		await _tick()
		var t := float(_frames - f0) * DT
		if t > timeout:
			_release_inputs()
			stats["fail_at"] = i
			stats["at"] = v.global_position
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
		if stats["x_times"].size() < 40:
			for mark in [-98.0, -190.0, -320.0, -440.0]:
				if not stats["x_times"].has(mark) and p.x < mark and wps[0].x > mark:
					stats["x_times"][mark] = snappedf(t, 0.1)
		if shots_dir != "" and stats.get("shoot", false) and shot_i < shot_x.size() and p.x < shot_x[shot_i]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/drive_%03d_x%d.png" % [shots_dir, shot_i, int(shot_x[shot_i])])
			shot_i += 1
	_release_inputs()
	stats["total"] = float(_frames - f0) * DT
	return true


func _drive() -> void:
	print("--- drive St. Cloud west edge -> Rockville Main Street -> Cross Street and back")
	var car = g.mission_car
	_clear_cars([car])
	var p = g.player
	var gr: RoadGraph = g.world.graph
	var rock := Vector3(TownLayout.ROCKVILLE_CENTER.x, 0, TownLayout.ROCKVILLE_Z)
	var start := Vector3(-60, 0.05, 0)
	var legs := [
		["to Rockville centre", start, rock],
		["Cross Street north end", rock, Vector3(TownLayout.ROCKVILLE_CROSS_X, 0, -46)],
		["Cross Street south end", Vector3(TownLayout.ROCKVILLE_CROSS_X, 0, -46), Vector3(TownLayout.ROCKVILLE_CROSS_X, 0, 54)],
		["back to St. Cloud", Vector3(TownLayout.ROCKVILLE_CROSS_X, 0, 54), Vector3(-42, 0, 0)],
	]
	car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), start)
	car.speed = 0.0
	car.reset_physics_interpolation()
	p.teleport_to(car.global_position + Vector3(-2.5, 0, 0))
	p.enter_vehicle(car)
	await _tick()
	check(p.in_vehicle == car, "player at the wheel of Corey's Buick")
	# the Buick starts on the highway facing west (heading -x)
	car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), start)
	car.reset_physics_interpolation()
	var total_t := 0.0
	var first_leg_t := 0.0
	for li in legs.size():
		var leg: Array = legs[li]
		var a: Vector3 = leg[1]
		var b: Vector3 = leg[2]
		var lane := RoadGraph.lane_path(gr.find_path(a, b))
		# start the first waypoint from where the car is, thin to every other lane point
		var wps: Array = []
		for k in range(1, lane.size()):
			wps.append(lane[k])
		var st := {"shoot": li == 0}
		var ok: bool = await _drive_route(car, wps, 15.0, 120.0, st)
		print("  leg %s: %s" % [leg[0], st])
		check(ok and not st.has("stuck_at"), "leg '%s': reached every waypoint with real throttle and steering, never stuck" % leg[0])
		if st.has("total"):
			total_t += st["total"]
			if li == 0:
				first_leg_t = st["total"]
				print("DRIVE_SECONDS (sim) x=-60 -> Rockville centre at 15 m/s cap (peak %.1f): %.1f s over %.0f m of lane path" % [st["max_speed"], first_leg_t, _path_len(RoadGraph.lane_path(gr.find_path(a, b)))])
				print("  x crossing times: ", st["x_times"])
				check(first_leg_t > 15.0 and first_leg_t < 60.0, "old edge to Rockville centre in %.1f s (target about 30 s at 15 m/s)" % first_leg_t)
		else:
			break
		check(not TownLayout.in_water(car.global_position), "leg '%s': ended on dry ground" % leg[0])
	check(car.global_position.x > TownLayout.X_MIN and car.global_position.x < TownLayout.X_MAX, "car stayed inside the world")
	print("DRIVE_ROUND_TRIP (sim) %.1f s" % total_t)
	p.exit_vehicle()
	car.reset_home()
	_release_inputs()


# ------------------------------------------------------------------ arrival at Stoney's
## Drive the last stretch from Cross Street into Stoney's parking lot, step out, walk in through the door with
## real input (no transition) and reach the bar counter.
func _stoneys_arrival() -> void:
	print("--- drive from St. Cloud to Stoney's in Rockville, park, walk in")
	var car = g.mission_car
	_clear_cars([car])
	var p = g.player
	var gr: RoadGraph = g.world.graph
	var start := Vector3(-60, 0.05, 0)
	car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), start)
	car.speed = 0.0
	car.reset_physics_interpolation()
	p.teleport_to(car.global_position + Vector3(-2.5, 0, 0))
	p.enter_vehicle(car)
	await _tick()
	var cross := Vector3(TownLayout.ROCKVILLE_CROSS_X, 0, 24)
	var lane := RoadGraph.lane_path(gr.find_path(start, cross))
	var wps: Array = []
	for k in range(1, lane.size()):
		wps.append(lane[k])
	var ok1: bool = await _drive_route(car, wps, 15.0, 120.0, {"shoot": false})
	check(ok1, "St. Cloud -> Rockville Cross Street by real driving")
	# Cross Street north to the lot entrance (the lot opens east of the Cross Street sidewalk), then into the lot
	var lot := TownLayout.STONEYS_PARKING
	var gate_z := lot.position.y + lot.size.y * 0.5 - 4.0
	var to_lot: Array = [Vector3(TownLayout.ROCKVILLE_CROSS_X + 1.8, 0, 14.0), Vector3(TownLayout.ROCKVILLE_CROSS_X + 1.8, 0, gate_z),
		Vector3(lot.position.x + 5.0, 0, gate_z), Vector3(lot.position.x + 5.0, 0, 6.0)]
	var ok2: bool = await _drive_route(car, to_lot, 6.0, 40.0, {"shoot": false})
	check(ok2, "turned into Stoney's parking lot without hitting anything")
	check(Rect2(lot.position - Vector2(3.0, 3.0), lot.size + Vector2(6, 6)).has_point(Vector2(car.global_position.x, car.global_position.z)), "parked at the lot entrance at (%.1f, %.1f)" % [car.global_position.x, car.global_position.z])
	p.exit_vehicle()
	await create_timer(0.4).timeout
	var door: Vector3 = g.bar.local_to_world(g.bar.anchors["door"])
	p.teleport_to(Vector3(door.x - 3.0, 0.1, door.z))   # step out and stand in front of the doorway
	await create_timer(0.3).timeout
	g.cam_rig.yaw = -PI / 2.0
	Input.action_press("move_forward")
	await create_timer(2.2).timeout
	Input.action_release("move_forward")
	await create_timer(0.3).timeout
	check(g._in_bar, "walked into Stoney's through the door with real input, no scene change")
	check(g.actors.get_node_or_null("stoneys_counter") != null, "the bar counter interaction exists in Rockville")
	car.reset_home()
	_release_inputs()


# ------------------------------------------------------------------ traffic
func _traffic() -> void:
	print("--- traffic and police spawn bounds")
	var vehicles := get_nodes_in_group("vehicles")
	var n0 := vehicles.size()
	var tcars: Array = []
	var homes := [Vector3(62.5, 0.05, 40), Vector3(-62.5, 0.05, -40), Vector3(40, 0.05, -57.5), Vector3(-40, 0.05, 57.5)]
	var yaws := [0.0, PI, -PI / 2.0, PI / 2.0]
	for v in vehicles:
		if "traffic" in v and v.traffic:
			var k := tcars.size()
			tcars.append(v)
			v.process_mode = Node.PROCESS_MODE_INHERIT
			v.global_transform = Transform3D(Basis(Vector3.UP, yaws[k % 4]), homes[k % 4])
			v.speed = 0.0
			v.reset_physics_interpolation()
	check(tcars.size() >= 1, "traffic cars exist (%d)" % tcars.size())
	var out := 0
	var ymin := 0.0
	for i in 60 * 40:
		await _tick()
		if i % 30 == 0:
			for v in tcars:
				var p: Vector3 = v.global_position
				ymin = minf(ymin, p.y)
				if p.x < TownLayout.X_MIN or p.x > TownLayout.X_MAX or p.z < TownLayout.Z_MIN or p.z > TownLayout.Z_MAX:
					out += 1
	check(out == 0 and ymin > -3.0, "traffic stayed in bounds for 40 s (%d samples out, lowest y %.1f)" % [out, ymin])
	check(get_nodes_in_group("vehicles").size() == n0, "vehicle count unchanged by the bigger map (%d)" % n0)
	# police spawn for a player in Rockville
	var p = g.player
	p.teleport_to(Vector3(TownLayout.ROCKVILLE_CENTER.x, 0.1, TownLayout.ROCKVILLE_Z + 10.0))
	var before := get_nodes_in_group("vehicles").size()
	g.spawn_police_car()
	await _tick()
	var cops := get_nodes_in_group("vehicles")
	var last = cops[cops.size() - 1]
	var d: float = last.global_position.distance_to(p.global_position)
	check(cops.size() == before + 1 and d >= GameConfig.UNIT_MIN_SPAWN_DISTANCE - 1.0 and d <= 400.0, "police car spawned %.0f m from a player in Rockville, inside the world" % d)
	check(last.global_position.x >= TownLayout.X_MIN and last.global_position.x <= TownLayout.X_MAX, "police spawn inside x limits")
