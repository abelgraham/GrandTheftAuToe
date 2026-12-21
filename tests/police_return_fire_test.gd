extends SceneTree
## Run with a fresh XDG_DATA_HOME. Shoot a real officer on the empty cross street.
## The shooting lane. Must stay clear of buildings for 16 m north of z = 0: x = 20 ran into
## Big Ed's south wall once story buildings became hollow walk-ins.
const X := 12.0
var errors := 0
var arrests := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		errors += 1


## Random walkers and traffic can step into the lane and block a shot, which is correct game
## behaviour but makes the run a coin toss. Cover is tested with explicit stand-in bodies.
func _clear_the_street(g: Node) -> void:
	g.get_node("AmbientCrowd").process_mode = Node.PROCESS_MODE_DISABLED
	for n in get_nodes_in_group("witnesses"):
		n.queue_free()
	for n in g.find_children("*", "", true, false):
		if n is Vehicle and n.traffic:
			n.queue_free()


## Shots follow the camera, so turning Aaron means turning both.
func face(p: Node, yaw: float) -> void:
	p.model.rotation.y = yaw
	p.cam_rig.yaw = yaw
	p.cam_rig._cy = yaw


func _run() -> void:
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(.6).timeout
	root.get_node("Missions").abort()
	_clear_the_street(g)
	var w := root.get_node("Wanted")
	w.reset()
	w.spawner = null
	w.busted.connect(func(): arrests += 1)
	var p: Node = g.player
	p.teleport_to(Vector3(X, .1, 0))
	p.model.rotation.y = 0
	p.set_physics_process(false)
	p.grant_weapon("mitten_popper", 12)
	p.equip("mitten_popper")
	var officer: Node = load("res://scripts/actors/police_officer.gd").new()
	g.add_child(officer)
	officer.global_position = Vector3(X, .1, -8)
	officer.set_physics_process(false)
	await physics_frame
	await physics_frame
	p.model.rotation.y = PI
	p.attack()
	check(not w.return_fire, "shooting away does not trigger return fire")
	p.model.rotation.y = 0
	check(p.attack() == 1 and w.return_fire, "a gun hit escalates")
	w._set_heat(2)
	w.report_sighting(p.global_position)
	check(not officer._engage(p, 1.2), "no shots during stagger")
	officer._tick_incapacitated(.7)
	officer._engage(p, .5)
	check(officer.aim_time > 0 and officer.shots_fired == 0, "visible wind-up")
	var wall := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 3, .4)
	var collider := CollisionShape3D.new()
	collider.shape = box
	wall.add_child(collider)
	g.add_child(wall)
	wall.global_position = Vector3(X, 1, -4)
	await physics_frame
	await physics_frame
	check(not officer._engage(p, 1.1) and officer.shots_fired == 0 and officer.aim_time == 0, "solid cover cancels shot")
	wall.queue_free()
	await physics_frame
	await physics_frame
	w.report_sighting(p.global_position)
	officer._engage(p, .38)
	officer.distract(g.dog, Vector3(X + 5.0, 0, -9), 4.0)
	check(not officer._engage(p, 1.2) and officer.aim_time == 0, "Oz interrupts aim")
	officer.state = "chase"
	officer._engage(p, .8)
	p.global_position.x += 1.2
	officer._engage(p, .3)
	check(officer.shots_fired == 1 and w.cork_hits == 0, "a late dodge evades a shot")
	p.global_position.x -= 1.2
	for i in 3:
		officer._shot_delay = 0.0
		w._shot_grace = 0.0
		officer._engage(p, .55)
		officer._engage(p, .55)
		if i == 0:
			w.police_hit()
			check(w.cork_hits == 1, "one hit and shared damage grace")
	check(arrests == 1 and not w.return_fire, "three hits trigger one arrest")
	await create_timer(2.5).timeout
	check(w.cork_hits == 0 and w.heat == 0 and p.input_enabled, "arrest clears danger and restores controls")
	await _timed_scenarios(g, w, p)
	quit(1 if errors else 0)


# ------------------------------------------------------------------ real-time scenarios
## These let the officer's own _physics_process, Wanted's timers and the physics ray casts run in
## real time. Nothing below calls _engage or sets a timer by hand.
var _g: Node
var _w: Node
var _p: Node
var _extras: Array[Node] = []


func until(cond: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await physics_frame
	return cond.call()


func wait(secs: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		await physics_frame


func settle_arrest() -> void:
	await until(func(): return not _g._busted_lock, 8.0)
	await wait(.3)


func fresh(dist: float, weapon := "mitten_popper") -> Node:
	_w.reset()
	_w.spawner = null
	for e in _extras:
		if is_instance_valid(e):
			e.queue_free()
	_extras.clear()
	await physics_frame
	await physics_frame
	_p.input_enabled = true
	_p.combat_locked = false
	_p.teleport_to(Vector3(X, .1, 0))
	face(_p, 0.0)
	_p.grant_weapon("mitten_popper", 12)
	_p.equip(weapon)
	return await spawn_officer(dist)


func spawn_officer(dist: float) -> Node:
	var o: Node = load("res://scripts/actors/police_officer.gd").new()
	_g.add_child(o)
	o.global_position = Vector3(X, .1, -dist)
	await physics_frame
	await physics_frame
	return o


## A stand-in body on a physics layer: 1 world, 4 vehicle, 8 pedestrian/officer.
func block(layer: int, z: float, width := 4.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 3, .6)
	shape.shape = box
	b.add_child(shape)
	_g.add_child(b)
	b.global_position = Vector3(X, 1.4, z)
	_extras.append(b)
	return b


func pursue(heat := 2) -> void:
	_w.return_fire = true
	_w._set_heat(heat)
	_w.report_sighting(_p.global_position)


func _timed_scenarios(g: Node, w: Node, p: Node) -> void:
	_g = g
	_w = w
	_p = p
	await settle_arrest()
	var base := arrests

	# 1. gun hit: real wind-up, real hit, 8 s recovery, holstering, heat clearing.
	var o: Node = await fresh(8.0)
	check(p.attack() == 1 and w.return_fire, "timed: gun hit starts return fire")
	var t_aim := -1
	var t_shot := -1
	var t_hit := -1
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 9000 and t_hit < 0 and is_instance_valid(o):
		if t_aim < 0 and o.aim_time > 0:
			t_aim = Time.get_ticks_msec()
		if t_shot < 0 and o.shots_fired > 0:
			t_shot = Time.get_ticks_msec()
		if w.cork_hits > 0:
			t_hit = Time.get_ticks_msec()
		await physics_frame
	check(w.heat > 0 and w.state == w.State.PURSUIT and t_hit > 0, "timed: report, pursuit and a real hit")
	check(t_aim > 0 and t_shot - t_aim >= 950, "timed: about one second of warning before the shot (%d ms)" % (t_shot - t_aim))
	check(w.cork_hits == 1 and arrests == base, "timed: first hit is 1 of 3, no arrest")
	w.police_hit()
	check(w.cork_hits == 1, "timed: shared grace ignores a second hit in the same instant")
	block(1, -4.0, 200.0)   # cover: sight and shots are cut
	p.equip("fists")   # holstering alone does not end return fire or the chase
	await wait(.2)
	check(w.return_fire and w.heat > 0, "timed: holstering does not clear heat or return fire")
	await wait(5.0)
	check(w.cork_hits == 1, "timed: still hurt before eight seconds pass")
	check(await until(func(): return w.cork_hits == 0, 4.0) and (Time.get_ticks_msec() - t_hit) >= 7500,
		"timed: recovery after eight seconds behind cover")
	check(is_instance_valid(o) == false or o.shots_fired == 1, "timed: no further shots through cover")
	check(await until(func(): return w.heat == 0, 40.0) and not w.return_fire, "timed: hiding clears heat and return fire")

	# 2. near miss: bullet passes beside the officer, no damage to him.
	o = await fresh(8.0)
	o.set_physics_process(false)   # he must not wander into the line while the camera turns
	face(p, .0625)
	await wait(.2)
	check(p.attack() == 0 and w.return_fire and o.state == "chase" and o.hp == GameConfig.OFFICER_HP,
		"timed: a near miss escalates without hurting the officer")
	o.set_physics_process(true)
	check(await until(func(): return w.cork_hits >= 1, 7.0), "timed: near miss leads to a real return shot")

	# 3. unrelated gunfire and melee never start return fire.
	o = await fresh(12.0)
	face(p, PI)
	await wait(.2)   # the camera moves on the next frame
	p.attack()
	check(await until(func(): return w.heat > 0, 4.0), "timed: unrelated gunfire is still reported")
	await wait(1.2)
	check(not w.return_fire and o.shots_fired == 0 and o.aim_time == 0 and w.cork_hits == 0,
		"timed: unrelated gunfire draws no return fire")
	o = await fresh(1.0, "fists")
	check(p.attack() >= 1 and not w.return_fire, "timed: punching an officer is not gunfire")
	await wait(1.0)
	check(o.shots_fired == 0 and w.cork_hits == 0 and arrests == base, "timed: melee draws no return fire")

	# 4. sight blocked.
	o = await fresh(8.0)
	block(1, -4.0, 200.0)
	pursue()
	await wait(3.5)
	check(o.shots_fired == 0 and w.cork_hits == 0 and w.state != w.State.PURSUIT, "timed: wall blocks sight and shots")
	for layer in [4, 8]:
		o = await fresh(12.0)
		pursue()
		check(await until(func(): return is_instance_valid(o) and o.aim_time > .4, 1.0), "timed: officer winds up with a clear line (layer %d)" % layer)
		var cover := block(layer, -6.0, 8.0)
		check(await until(func(): return is_instance_valid(o) and o.aim_time == 0, .3), "timed: %s steps into the line, aim cancelled" % ("vehicle" if layer == 4 else "NPC"))
		await wait(.8)
		check(o.shots_fired == 0 and w.cork_hits == 0, "timed: no shot through a %s" % ("vehicle" if layer == 4 else "pedestrian"))
		cover.queue_free()
		check(await until(func(): return is_instance_valid(o) and o.aim_time > 0, 1.0), "timed: officer resumes once the line clears")

	# 5. distracted and downed officers.
	o = await fresh(12.0)
	pursue()
	await until(func(): return is_instance_valid(o) and o.aim_time > .3, 1.0)
	o.distract(g.dog, Vector3(X - 4.0, 0, -20), 3.0)   # open ground, not round a building
	check(o.aim_time == 0 and o.state == "distracted", "timed: Oz distraction lowers the gun")
	await wait(2.4)
	check(o.shots_fired == 0 and w.cork_hits == 0, "timed: distracted officer does not fire")
	check(await until(func(): return is_instance_valid(o) and o.shots_fired >= 1, 9.0), "timed: officer fires again after the distraction ends")
	o = await fresh(12.0)
	pursue()
	o.take_hit(999.0, "gun", Vector3.FORWARD)
	await wait(3.0)
	check(o.state == "down" and o.shots_fired == 0 and w.cork_hits == 0, "timed: downed officer does not fire")
	check(await until(func(): return is_instance_valid(o) and o.shots_fired >= 1, 14.0), "timed: officer fires again after getting up")
	o = await fresh(1.0)
	pursue()
	o.distract(g.dog, Vector3(X, 0, -3), 4.0)
	await wait(2.2)
	check(arrests == base and w.arrest_progress == 0.0, "timed: distracted officer arrests nobody")
	o = await fresh(1.0)
	pursue()
	o.take_hit(999.0, "gun", Vector3.FORWARD)
	await wait(2.2)
	check(arrests == base and w.arrest_progress == 0.0, "timed: downed officer arrests nobody")

	# 6. combat-locked interiors (Stoney's): officers hold fire by design; heat is untouched.
	o = await fresh(16.0)
	pursue()
	p.combat_locked = true
	await wait(1.5)
	check(o.shots_fired == 0 and o.aim_time == 0 and w.cork_hits == 0 and w.heat > 0,
		"timed: combat-locked interior is safe from police fire, heat stays")
	p.combat_locked = false
	check(await until(func(): return is_instance_valid(o) and o.aim_time > 0, 1.0), "timed: fire resumes outside the interior")

	# 7. arrests: melee arrest wipes damage, stale state never leaks, repeated arrests are single.
	o = await fresh(1.0)
	pursue()
	w.cork_hits = 2
	var before := arrests
	check(await until(func(): return arrests > before, 5.0), "timed: close officer arrests")
	check(w.cork_hits == 0 and not w.return_fire, "timed: melee arrest clears hits and return fire")
	w.return_fire = true   # a late shot while the arrest sequence runs must do nothing
	w.police_hit()
	check(w.cork_hits == 0, "timed: no damage while the arrest sequence holds controls")
	await settle_arrest()
	check(arrests == before + 1 and w.heat == 0 and not w.return_fire and w.cork_hits == 0, "timed: exactly one arrest and a clean slate after respawn")
	w.police_hit()
	check(w.cork_hits == 0, "timed: no damage after respawn without a new provocation")
	w.return_fire = true
	w.cork_hits = 2
	w.reset()
	check(not w.return_fire and w.cork_hits == 0 and w._hit_recovery == 0.0 and w._shot_grace == 0.0, "timed: reset leaves no stale escalation")
	# Second incident on the same session: heat alone must not shoot.
	o = await fresh(12.0)
	w._set_heat(1)
	w.report_sighting(p.global_position)
	await wait(1.8)
	check(o.shots_fired == 0 and w.cork_hits == 0, "timed: a new incident starts without return fire")
	# Then a full real three-hit style arrest, twice in a row.
	for round in 2:
		var b := arrests
		o = await fresh(12.0)
		p.attack()
		check(await until(func(): return arrests > b, 40.0), "timed: round %d pursuit ends in an arrest" % (round + 1))
		await settle_arrest()
		await wait(1.0)
		check(arrests == b + 1 and w.heat == 0 and w.cork_hits == 0 and not w.return_fire, "timed: round %d exactly one arrest" % (round + 1))
	w.reset()

