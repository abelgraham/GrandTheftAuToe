extends SceneTree
## Real-GPU benchmark (opens a window):
##   godot --path . -s tests/bench.gd -- [off=a,b,c] [sys] [spots=downtown,drive] [secs=4] [spin] [census] [shot=DIR]
## Per spot: average fps, frame-time percentiles and worst frame, script time (process / physics, measured by
## sentinel nodes), render CPU and GPU time. `off=` disables features to attribute cost.
## `sys` takes over _process/_physics_process of scripted nodes and times them per script (ms per frame).
## The `drive` spot steers the story car round a right-hand-lane loop round the south-east downtown block (clear of
## the showroom car) from a start with no vehicle within 10 m, and reports how well
## it held the road; only runs with similar figures are comparable.
## `chase` is the same drive with a six-star police pursuit (cruisers, officers, roadblocks, helicopter).
## `spin` turns the camera a full circle during the sample. `census` counts meshes by owner.

var off := PackedStringArray()
var want_spots := PackedStringArray()
var secs := 4.0
var sys := false
var spin := false
var census := false
var shot_dir := ""


## Holds the car on a lane loop by pressing the player's own steering and throttle actions.
class Driver extends Node:
	const LANE := 57.5            # inner lanes of the outer roads = right-hand traffic, clockwise
	const R := 6.0                # corner radius
	var car: Node3D
	var path := PackedVector2Array()
	var at := 0
	var worst_off := 0.0
	var off_sum := 0.0
	var ticks := 0
	var hits := 0
	var stuck := 0
	var metres := 0.0
	var _touching := false
	var _slow := 0.0
	var _back := 0.0
	var _last := Vector2.INF

	func build(start_x: float) -> void:
		# eastbound on the middle street, then clockwise round the south-east block in the right-hand lanes
		var corners := [Vector2(2.5, 2.5), Vector2(LANE, 2.5), Vector2(LANE, LANE), Vector2(2.5, LANE)]
		var pts := PackedVector2Array([Vector2(start_x, 2.5)])
		for i in range(1, corners.size() + 1):
			var c: Vector2 = corners[i % 4]
			var a: Vector2 = c - (c - corners[i - 1]).normalized() * R
			var b: Vector2 = c + (corners[(i + 1) % 4] - c).normalized() * R
			for k in 9:
				var t := k / 8.0
				pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
		# resample to one point per metre; after the lead-in (pts[0]) the loop repeats three times
		var order: Array[int] = [0]
		for lap in 3:
			for i in range(1, pts.size()):
				order.append(i)
		for j in order.size() - 1:
				var a2 := pts[order[j]]
				var b2 := pts[order[j + 1]]
				var n := maxi(1, int(a2.distance_to(b2)))
				for k in n:
					path.append(a2.lerp(b2, float(k) / n))

	func reset_stats() -> void:
		worst_off = 0.0
		off_sum = 0.0
		ticks = 0
		hits = 0
		stuck = 0
		metres = 0.0

	func release() -> void:
		for a: String in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
			Input.action_release(a)

	func _hold(action: String, strength: float) -> void:
		if strength > 0.02:
			Input.action_press(action, minf(strength, 1.0))
		else:
			Input.action_release(action)

	func _physics_process(delta: float) -> void:
		var here := Vector2(car.global_position.x, car.global_position.z)
		var best := INF
		for i in range(at, mini(at + 30, path.size())):
			var d := here.distance_squared_to(path[i])
			if d < best:
				best = d
				at = i
		var off := sqrt(best)
		worst_off = maxf(worst_off, off)
		off_sum += off
		ticks += 1
		if _last != Vector2.INF:
			metres += here.distance_to(_last)
		_last = here
		var body := car as CharacterBody3D
		var wall := false
		for i in body.get_slide_collision_count():
			wall = wall or body.get_slide_collision(i).get_normal().y < 0.7
		if wall and not _touching:
			hits += 1
		_touching = wall
		var speed: float = car.get("speed")
		var fwd := -car.global_transform.basis.z
		var right := car.global_transform.basis.x
		var goal := path[mini(at + 5 + int(absf(speed) * 0.35), path.size() - 1)]
		# how sharply the road turns ahead decides the speed
		var far := mini(at + 18, path.size() - 2)
		var bend := absf((path[at + 1] - path[at]).angle_to(path[far + 1] - path[far]))
		var want := 6.0 if bend > 0.4 else 12.0
		# a car standing in the lane ahead: pull toward the centre line and go round it
		var pass_car := false
		for v in car.get_tree().get_nodes_in_group("vehicles"):
			if v == car:
				continue
			var q := Vector2((v as Node3D).global_position.x, (v as Node3D).global_position.z)
			if q.distance_squared_to(here) > 400.0:
				continue
			for i in range(maxi(0, at - 5), mini(at + 16, path.size())):
				if q.distance_squared_to(path[i]) < 7.0:
					pass_car = true
					break
		if pass_car:
			want = minf(want, 7.0)
			var k := mini(at + 7, path.size() - 2)
			var along := (path[k + 1] - path[k]).normalized()
			goal += Vector2(along.y, -along.x) * 3.8
		var to := Vector3(goal.x - here.x, 0.0, goal.y - here.y)
		var ang := atan2(to.dot(right), to.dot(fwd))
		if _back > 0.0:
			_back -= delta
			_hold("move_forward", 0.0)
			_hold("move_back", 0.8)
			_hold("move_left", clampf(ang, 0.0, 1.0))
			_hold("move_right", clampf(-ang, 0.0, 1.0))
			return
		_hold("move_right", clampf(ang * 2.2, 0.0, 1.0))
		_hold("move_left", clampf(-ang * 2.2, 0.0, 1.0))
		_hold("move_forward", clampf((want - speed) * 0.5, 0.0, 1.0))
		_hold("move_back", clampf((speed - want - 1.5) * 0.4, 0.0, 1.0))
		_slow = _slow + delta if absf(speed) < 0.7 else 0.0
		if _slow > 4.0:   # wedged: reverse out
			_slow = 0.0
			_back = 1.2
			stuck += 1


## Brackets all other callbacks, so script time does not rely on the engine's averaged monitors.
class Mark extends Node:
	var first := false
	var book: Dictionary
	func _process(_d: float) -> void:
		if first:
			book["p0"] = Time.get_ticks_usec()
		else:
			book["proc"] += Time.get_ticks_usec() - int(book["p0"])
	func _physics_process(_d: float) -> void:
		if first:
			book["f0"] = Time.get_ticks_usec()
		else:
			book["phys"] += Time.get_ticks_usec() - int(book["f0"])
			book["ticks"] += 1


## Calls taken-over callbacks itself and adds up the time per script.
class Profiler extends Node:
	var proc: Array = []
	var phys: Array = []
	var cost := {}
	var seen := {}
	var age := 0

	func scan() -> void:
		for n: Node in [get_tree().root] + get_tree().root.find_children("*", "", true, false):
			var s := n.get_script() as Script
			if n == self or n is Mark or s == null or s.resource_path == "":
				continue
			var key := s.resource_path.get_file()
			var id := n.get_instance_id()
			if n.has_method("_process") and n.is_processing() and not seen.has([id, 0]):
				seen[[id, 0]] = true
				n.set_process(false)
				proc.append([n, key])
			if n.has_method("_physics_process") and n.is_physics_processing() and not seen.has([id, 1]):
				seen[[id, 1]] = true
				n.set_physics_process(false)
				phys.append([n, key + " (physics)"])

	func _run_list(list: Array, method: StringName, d: float) -> void:
		for e: Array in list:
			if not is_instance_valid(e[0]):
				continue
			var n: Node = e[0]
			if not n.is_inside_tree() or not n.can_process():
				continue
			var t := Time.get_ticks_usec()
			n.call(method, d)
			cost[e[1]] = int(cost.get(e[1], 0)) + Time.get_ticks_usec() - t

	func _process(d: float) -> void:
		age += 1
		if age % 30 == 0:
			scan()
		_run_list(proc, &"_process", d)

	func _physics_process(d: float) -> void:
		_run_list(phys, &"_physics_process", d)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("off="):
			off = a.substr(4).split(",")
		elif a.begins_with("spots="):
			want_spots = a.substr(6).split(",")
		elif a.begins_with("secs="):
			secs = float(a.substr(5))
		elif a.begins_with("shot="):
			shot_dir = a.substr(5)
		elif a == "sys":
			sys = true
		elif a == "spin":
			spin = true
		elif a == "census":
			census = true
	_run.call_deferred()


func _run() -> void:
	seed(1)
	create_timer(280.0).timeout.connect(quit)   # never linger if a script error stops the run
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var t0 := Time.get_ticks_msec()
	var packed: PackedScene = load("res://scenes/game.tscn")
	var t1 := Time.get_ticks_msec()
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	current_scene = scene
	# fill whatever screen the launcher put us on (the game's own settings may have made it windowed)
	if not DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var t2 := Time.get_ticks_msec()
	await process_frame
	await process_frame
	print("BENCH load_ms scripts=%d build=%d first_frames=%d since_start=%d" % [t1 - t0, t2 - t1, Time.get_ticks_msec() - t2, Time.get_ticks_msec()])
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 240:
		await process_frame
	_disable(scene)
	# the retro look renders 3D at ~552 px high whatever the window size, so GPU load barely depends on it
	print("BENCH window=%s 3d_scale=%.3f screen=%s" % [DisplayServer.window_get_size(), root.scaling_3d_scale, DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())])
	var p: Node3D = scene.get("player")
	var book := {"p0": 0, "f0": 0, "proc": 0, "phys": 0, "ticks": 0}
	for first in [true, false]:
		var m := Mark.new()
		m.first = first
		m.book = book
		m.process_priority = -1000000 if first else 1000000
		m.process_physics_priority = m.process_priority
		root.add_child(m)
	var prof: Profiler = null
	if sys:
		prof = Profiler.new()
		root.add_child(prof)
	var spots := [["home", p.global_position], ["downtown", Vector3(-30, 0.1, -6.5)], ["mainst", Vector3(10, 0.1, 8)], ["rockville", Vector3(-420, 0.1, 20)], ["drive", Vector3(-40, 0.1, 0)], ["chase", Vector3(-40, 0.1, 0)]]
	for spot in spots:
		if not want_spots.is_empty() and not want_spots.has(spot[0]):
			continue
		var car: Node3D = null
		var driver: Driver = null
		if spot[0] in ["drive", "chase"]:
			car = scene.get("mission_car")
			var start_x := _clear_start(car)
			car.global_position = Vector3(start_x, 0.1, 2.5)
			car.rotation.y = -PI / 2.0
			car.reset_physics_interpolation()
			p.call("teleport_to", car.global_position + Vector3(0, 0, 1.6))
			for i in 30:
				await process_frame
			p.call("enter_vehicle", car)
			driver = Driver.new()
			driver.car = car
			driver.build(start_x)
			if shot_dir != "":
				for i in 45:
					await process_frame
				root.get_texture().get_image().save_png(shot_dir.path_join("drive_start.png"))
			root.add_child(driver)
		var law: Node = root.get_node("Wanted") if spot[0] == "chase" else null
		if law:
			law.set("_peak_cap", 6)
			law.call("_set_heat", 6)
			law.call("_set_state", law.get_script().get_script_constant_map()["State"]["PURSUIT"])
			var until := Time.get_ticks_msec() + 12000   # let the whole force arrive
			while Time.get_ticks_msec() < until:
				_hunt(law)
				await process_frame
		if not car:
			p.call("teleport_to", spot[1])
		for i in (30 if car else 150):
			await process_frame
		if prof:
			prof.scan()
			await process_frame
			prof.cost.clear()
		var rig: Node3D = scene.get("cam_rig")
		paused = false
		var yaw0: float = rig.get("yaw")
		var times := PackedFloat64Array()
		var gpu := 0.0
		var rcpu := 0.0
		var draws := 0.0
		var max_draws := 0
		book["proc"] = 0
		book["phys"] = 0
		book["ticks"] = 0
		if driver:
			driver.reset_stats()
		var born := {}   # what was added during the current frame, for naming slow frames
		var note := func(n: Node) -> void:
			var key := n.get_class()
			if n.get_script() != null:
				key = (n.get_script() as Script).resource_path.get_file()
			born[key] = int(born.get(key, 0)) + 1
		if "slow" in OS.get_cmdline_user_args():
			node_added.connect(note)
		var start := Time.get_ticks_usec()
		var last := start
		while last - start < int(secs * 1e6):
			if paused:   # a focus change or a prompt paused the game: say so and carry on
				print("BENCH   (game was paused at %s; unpaused)" % spot[0])
				paused = false
			if law:
				_hunt(law)
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			if "slow" in OS.get_cmdline_user_args() and now - last > 40000:
				print("SLOW %.0f ms proc=%.0f phys=%.0f added=%s" % [(now - last) / 1000.0,
					Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, born])
			born.clear()
			last = now
			if spin:
				rig.set("yaw", yaw0 + TAU * (now - start) / (secs * 1e6))
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
			var d := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			draws += d
			max_draws = maxi(max_draws, d)
		if node_added.is_connected(note):
			node_added.disconnect(note)
		var n := times.size()
		var total := (last - start) / 1000.0
		times.sort()
		print("BENCH %s fps=%.1f avg=%.1f p50=%.1f p95=%.1f p99=%.1f worst=%.1f | script proc=%.2f phys=%.2f (%.2f/tick) render cpu=%.2f gpu=%.2f | draws=%d max=%d objs=%d prims=%d nodes=%d" % [
			spot[0], n * 1000.0 / total, total / n, times[n / 2], times[int(n * 0.95)], times[int(n * 0.99)], times[n - 1],
			book["proc"] / 1000.0 / n, book["phys"] / 1000.0 / n, book["phys"] / 1000.0 / maxi(1, book["ticks"]), rcpu / n, gpu / n,
			int(draws / n), max_draws, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		if prof:
			var keys := prof.cost.keys()
			keys.sort_custom(func(a: Variant, b: Variant) -> bool: return prof.cost[a] > prof.cost[b])
			for k in keys.slice(0, 18):
				print("BENCH   sys %-36s %.3f ms/frame" % [k, prof.cost[k] / 1000.0 / n])
		if shot_dir != "":
			rig.set("yaw", yaw0)
			for i in 30:
				await process_frame
			root.get_texture().get_image().save_png(shot_dir.path_join(spot[0] + ".png"))
		if census:
			_census(scene)
			print("BENCH   census static materials=%d" % _material_count(scene))
		if law:
			print("BENCH   chase: heat %d, cruisers %d, officers %d, aircraft %d" % [law.get("heat"), get_nodes_in_group("police_cars").size(),
				get_nodes_in_group("officers").size(), get_nodes_in_group("police_air").size()])
			law.call("_clear")
		if driver:
			print("BENCH   drive road: max off path %.1f m, mean %.2f m, wall/car hits %d, stuck %d, driven %.0f m" % [
				driver.worst_off, driver.off_sum / maxi(1, driver.ticks), driver.hits, driver.stuck, driver.metres])
			driver.release()
			driver.queue_free()
	quit()


func _material_count(scene: Node) -> int:
	var mats := {}
	for mi: MeshInstance3D in scene.get_node("World").find_children("*", "MeshInstance3D", true, false):
		if mi.material_override != null:
			mats[mi.material_override] = true
	return mats.size()


## Keeps the pursuit hot: always "seen", never arrested or wounded.
func _hunt(law: Node) -> void:
	paused = false
	law.set("_last_seen_msec", Time.get_ticks_msec())
	law.set("_arrest_hold", 5.0)
	law.set("cork_hits", 0)


## A place on the middle street with no vehicle within 10 m, so the story car is never dropped onto another.
func _clear_start(car: Node3D) -> float:
	for x: float in [10.0, 14.0, 6.0, 30.0, 34.0, 38.0, -20.0, -24.0, 42.0]:
		var at := Vector3(x, 0.1, 2.5)
		var nearest := INF
		for v: Node3D in get_nodes_in_group("vehicles"):
			if v != car:
				nearest = minf(nearest, v.global_position.distance_to(at))
		if nearest > 10.0:
			print("BENCH   drive start x=%.0f, nearest other vehicle %.1f m" % [x, nearest])
			return x
	push_error("no clear drive start")
	return 30.0


## What would be drawn near the camera (in frustum or not), grouped by the nearest named or scripted owner.
func _census(scene: Node) -> void:
	var cam := root.get_camera_3d()
	var planes := cam.get_frustum()
	var tally := {}
	for g in scene.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var box := gi.global_transform * gi.get_aabb()
		var c := box.get_center()
		var dist := c.distance_to(cam.global_position)
		var r := box.size.length() * 0.5
		if gi.visibility_range_end > 0.0 and dist > gi.visibility_range_end:
			continue
		var inside := dist < cam.far + r
		for plane in planes:
			if plane.distance_to(c) > r:
				inside = false
				break
		if not inside:
			continue
		var owner_name := ""
		var at: Node = gi.get_parent()
		while at != null and at != scene:
			var s := at.get_script() as Script
			if s != null:
				owner_name = s.resource_path.get_file()
				break
			at = at.get_parent()
		var surfaces := 1
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
			surfaces = (gi as MeshInstance3D).mesh.get_surface_count()
		var key := "%s %s" % [owner_name, gi.get_class()]
		var e: Array = tally.get(key, [0, 0, 0])
		e[0] += 1
		e[1] += surfaces
		e[2] += 1 if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else 0
		tally[key] = e
	var keys := tally.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return tally[a][1] > tally[b][1])
	for k in keys.slice(0, 14):
		print("BENCH   census %-44s nodes=%d surfaces=%d casters=%d" % [k, tally[k][0], tally[k][1], tally[k][2]])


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
			"split2":
				for n in all:
					if n is DirectionalLight3D:
						n.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			"proxy":
				for n in get_nodes_in_group("vehicles"):
					load("res://scripts/gfx/static_merge.gd").call("drop_proxy", n.get("model"))
			"vehicles":
				for n in get_nodes_in_group("vehicles"):
					(n.get("model") as Node3D).visible = false
			"world":
				(scene.get_node("World") as Node3D).visible = false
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
					var s := n.get_script() as Script
					if s != null and s.resource_path.get_file() in ["skeleton_driver.gd", "ubc_driver.gd"]:
						n.set_process(false)
			"peds":
				for n in get_nodes_in_group("pedestrians"):
					n.process_mode = Node.PROCESS_MODE_DISABLED
					n.visible = false
			"retro":
				for n in all:
					if n is CanvasLayer and String(n.name).contains("Retro"):
						n.visible = false
			"hud":
				for n in all:
					if n is CanvasLayer:
						n.visible = false
						n.process_mode = Node.PROCESS_MODE_DISABLED
			"labels":
				for n in all:
					if n is Label3D:
						(n as Node3D).visible = false
			"scripts":
				for n in all:
					if n.get_script() != null and String(n.get_script().resource_path).get_file() in ["ambient_motion.gd", "anim_life.gd", "banter.gd", "swing_door.gd", "footprints.gd", "destructibles.gd", "interiors.gd", "scenery_cars.gd"]:
						n.process_mode = Node.PROCESS_MODE_DISABLED
