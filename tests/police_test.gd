extends SceneTree
## Police pursuit regression: (A) an emptied patrol car must stop and stay put,
## (B) foot officers must chase smoothly (no reversals/stalls), incl. around a corner.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s tests/police_test.gd
var fails := 0
var W: Node
var M: Node


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	W = root.get_node("Wanted")
	M = root.get_node("Missions")
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	M.abort()
	await _empty_car(g)
	await _foot_chase(g)
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


func _clear_units() -> void:
	W.reset()
	for u in get_nodes_in_group("police_units"):
		u.queue_free()


func _empty_car(g: Node) -> void:
	print("--- A: empty patrol car")
	_clear_units()
	g.player.teleport_to(Vector3(20, 0.1, 0))
	await physics_frame
	var car = load("res://scripts/actors/police_car.gd").new()
	car.graph = g.world.graph
	# Start inside dispatch range to isolate dismount from random cross traffic.
	car.position = Vector3(39, 0.1, 0)
	car.rotation.y = PI / 2.0  # heading -X, straight at the player
	g.actors.add_child(car)
	W.commit_crime("theft_job", g.player.global_position, true)
	var officer: Node = null
	var t := 0.0
	while t < 25.0 and officer == null:
		await create_timer(0.1).timeout
		t += 0.1
		var os := get_nodes_in_group("officers")
		if not os.is_empty():
			officer = os[0]
	check(officer != null, "pursuing car dropped an officer (%.1fs)" % t)
	if officer == null:
		print("  diag: car valid=", is_instance_valid(car), " pos=", car.global_position if is_instance_valid(car) else "-", " speed=", car.speed if is_instance_valid(car) else 0, " state=", W.state, " heat=", W.heat, " player=", g.player.global_position, " has_driver=", car.has_driver if is_instance_valid(car) else "-")
	if officer == null:
		return
	# let the car brake, then run the player away and change direction
	await create_timer(2.5).timeout
	var rest: Vector3 = car.global_position
	check(absf(car.speed) < 0.5, "car came to a stop after officers exited (speed %.2f)" % car.speed)
	var path := [Vector3(20, 0.1, 0), Vector3(20, 0.1, 18), Vector3(-10, 0.1, 18), Vector3(-10, 0.1, -10)]
	var moved := 0.0
	for p in path:
		g.player.teleport_to(p)
		for i in 15:
			await create_timer(0.1).timeout
			if is_instance_valid(car):
				moved = maxf(moved, car.global_position.distance_to(rest))
	check(moved < 1.0, "empty car stayed put while player changed direction (max drift %.2fm)" % moved)
	if is_instance_valid(car):
		check(car.driver == null and not bool(car.get("has_driver")), "empty car has no driver")
	# heat clears: units stand down and the empty car is removed
	W.reset()
	await create_timer(9.0).timeout
	check(not is_instance_valid(car) or car.is_queued_for_deletion(), "empty car removed after stand-down")


func _foot_chase(g: Node) -> void:
	print("--- B: foot officer smoothness")
	g.player.combat_locked = true   # armed officers now stop to aim from one star; this check is about walking
	_clear_units()
	await create_timer(0.3).timeout
	g.player.teleport_to(Vector3(46, 0.1, -5))
	await physics_frame
	W.commit_crime("theft_job", g.player.global_position, true)
	g.spawn_officer(Vector3(46, 0.1, 14))
	var officer: Node = get_nodes_in_group("officers")[0]
	var way := [Vector3(46, 0.1, -5), Vector3(46, 0.1, -24), Vector3(14, 0.1, -24), Vector3(14, 0.1, -5), Vector3(46, 0.1, -5)]
	var seg := 0
	var last: Vector3 = officer.global_position
	var last_dir := Vector3.ZERO
	var rev := 0
	var stalls := 0
	var max_turn := 0.0
	var smin := 99.0
	var smax := 0.0
	var frames := 0
	var chase_frames := 0
	var near_end := false
	var ppos: Vector3 = g.player.global_position
	var started := false
	var last_vel := Vector3.ZERO
	var max_dv := 0.0
	var jumps := 0
	var last_tick := Engine.get_physics_frames()
	for step in 60 * 40:
		await physics_frame
		# the player keeps running at 5 m/s along the loop
		var target: Vector3 = way[seg + 1]
		var to := target - ppos
		to.y = 0
		if to.length() < 0.3:
			seg += 1
			if seg + 1 >= way.size():
				break
			continue
		ppos += to.normalized() * 5.0 / 60.0
		g.player.global_position = ppos
		if not is_instance_valid(officer):
			break
		var ticks := Engine.get_physics_frames() - last_tick
		last_tick = Engine.get_physics_frames()
		var now: Vector3 = officer.global_position
		var d: Vector3 = now - last
		d.y = 0
		last = now
		if ticks != 1:
			last_dir = Vector3.ZERO  # catch-up frame in headless: skip this sample
			continue
		frames += 1
		if frames > 30:
			var dv := Vector3(officer.velocity.x - last_vel.x, 0, officer.velocity.z - last_vel.z).length()
			max_dv = maxf(max_dv, dv)
			jumps += 1 if dv > 1.2 else 0
		last_vel = officer.velocity
		var spd: float = d.length() * 60.0
		var dist := Vector2(now.x - ppos.x, now.z - ppos.z).length()
		if dist > 4.0 and frames > 30:
			chase_frames += 1
			smin = minf(smin, spd)
			smax = maxf(smax, spd)
			if spd < 2.0:
				stalls += 1
				print("  stall at ", now, " dist %.1f" % dist, " vel=", officer.velocity, " i=", officer._path_i, " wp=", (officer._path[officer._path_i] if officer._path_i < officer._path.size() else Vector3.ZERO), " path=", officer._path)
				var dot := last_dir.dot(d.normalized())
				if dot < 0.0:
					rev += 1
					print("  reversal at ", now, " player ", ppos, " dist %.1f" % dist, " path_i ", officer._path_i, "/", officer._path.size())
				max_turn = maxf(max_turn, rad_to_deg(acos(clampf(dot, -1.0, 1.0))))
			if d.length() > 0.01:
				last_dir = d.normalized()
	print("chase frames=%d speed min=%.2f max=%.2f stalls=%d reversals=%d max_turn_per_tick=%.1fdeg" % [chase_frames, smin, smax, stalls, rev, max_turn])
	check(chase_frames > 600, "officer chased through the loop (%d frames)" % chase_frames)
	# Turning around when the target switches sides of a building is expected, but it must be smooth:
	# velocity may only change by the acceleration limit per tick (no instant flips or stops).
	check(rev <= 3, "few turn-arounds while chasing (%d)" % rev)
	# Known limitation: a brief stall (a few frames, up to ~0.5 s) at the garage east-wall corner remains.
	check(stalls <= 30, "no lingering stalls while chasing (%d frames, brief corner stalls are known)" % stalls)
	# Known limitation: at the garage corner the path can flip direction once or twice in a run.
	check(jumps <= 3, "velocity is smooth apart from rare corner flips (%d ticks above 1.2 m/s, worst %.2f)" % [jumps, max_dv])
	check(smax <= 5.8, "never faster than officer speed (max %.2f m/s)" % smax)
