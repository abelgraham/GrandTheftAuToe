extends SceneTree
## Graded pedestrian impact reactions. Headless: godot --headless --path . -s tests/ped_impact_test.gd
## 1 m/s bump -> bump,idle; 4 m/s -> stagger,flee; 9 m/s -> down (ragdoll),rising,flee with snap-to-torso.

var fails = 0
var root3: Node3D


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _ped(pos: Vector3, seed_i := 3):
	var p = load("res://scripts/actors/ped_npc.gd").new()
	p.role = "ped"
	p.npc_id = "t%d" % randi()
	p.display_name = "Test"
	p.look_seed = seed_i
	root3.add_child(p)
	p.global_position = pos
	return p


func _hit(p, v: float) -> bool:
	p.set_meta("hit_vel", Vector3(0, 0, -v))
	return p.take_hit(v * 6.0, "vehicle", Vector3(0, 0, -1))


## Runs until `until` returns true (or timeout), returns the de-duplicated state sequence.
func _track(p, secs: float, until: Callable) -> Array:
	var seq = [p.state]
	for i in int(secs * 60.0):
		await physics_frame
		if seq[-1] != p.state:
			seq.append(p.state)
		if until.call():
			break
	return seq


func _run() -> void:
	root3 = Node3D.new()
	get_root().add_child(root3)
	current_scene = root3
	var fb = StaticBody3D.new()
	fb.collision_layer = 1
	var cs = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	cs.position.y = -0.5
	fb.add_child(cs)
	root3.add_child(fb)
	await _frames(3)

	# --- 1 m/s: flinch + step aside, no damage, no flee
	var a = _ped(Vector3(0, 0, 0))
	await _frames(3)
	var a0 = a.global_position
	check(_hit(a, 1.0), "1 m/s contact registers")
	var seq: Array = await _track(a, 3.0, func() -> bool: return a.state == "idle")
	check(seq == ["bump", "idle"], "1 m/s: bump -> idle (%s)" % str(seq))
	check(a.hp == a.MAX_HP, "1 m/s does no damage")
	var d = a.global_position - a0
	check(absf(d.x) > 0.3 and absf(d.z) < 0.3, "stepped aside, not along the car's path (%.2f, %.2f)" % [d.x, d.z])
	check(a.get_node_or_null("Bark") != null and (a.get_node("Bark") as Label3D).text != "", "says an 'ope' line")

	# --- 4 m/s: stagger with a catch step, then flee; no ragdoll
	var b = _ped(Vector3(10, 0, 0), 4)
	await _frames(3)
	var b0 = b.global_position
	check(_hit(b, 4.0), "4 m/s registers")
	seq = await _track(b, 4.0, func() -> bool: return b.state == "flee")
	check(seq == ["stagger", "flee"], "4 m/s: stagger -> flee (%s)" % str(seq))
	check(Ragdoll.live_count(self) == 0, "4 m/s uses no ragdoll")
	check((b.global_position - b0).z < -0.4, "stumbled along the push (%.2f)" % (b.global_position - b0).z)
	check(b.hp < b.MAX_HP and b.hp > 0.0, "4 m/s hurts a little (hp %.0f)" % b.hp)
	await _frames(2)

	# --- 9 m/s: ragdoll with momentum, then clear get-up
	var c = _ped(Vector3(20, 0, 0), 5)
	await _frames(3)
	var c0 = c.global_position
	var parts: Dictionary = c.model.get_meta("parts")
	var kept = {}
	for k in parts:
		kept[k] = [(parts[k] as Node3D).get_parent(), (parts[k] as Node3D).transform]
	check(_hit(c, 9.0), "9 m/s registers")
	check(c.state == "down" and c.knockouts == 1, "9 m/s knocks down")
	check(Ragdoll.live_count(self) == 1, "an articulated ragdoll is active")
	seq = [c.state]
	var peak = 0.0
	var low = 9.0
	var settled_pos = Vector3.ZERO
	for i in 600:
		await physics_frame
		if seq[-1] != c.state:
			seq.append(c.state)
		var rg = root3.get_tree().get_nodes_in_group("ragdolls")
		if rg.size() > 0:
			var r: Ragdoll = rg[0]
			peak = maxf(peak, r.speed())
			low = minf(low, r.torso_position().y)
			settled_pos = r.torso_position()
		if c.state == "rising":
			break
	check(peak <= Ragdoll.MAX_SPEED + 0.5 and peak > 2.0, "momentum transferred but capped (peak %.1f m/s)" % peak)
	check(low > -0.1, "never sinks (torso low %.2f)" % low)
	var moved = settled_pos - c0
	check(moved.z < -1.5 and moved.length() < 14.0, "thrown along the car's heading, not launched (%.1f m)" % moved.length())
	check(seq == ["down", "rising"], "9 m/s: down -> rising (%s)" % str(seq))
	check(Vector2(c.global_position.x - settled_pos.x, c.global_position.z - settled_pos.z).length() < 0.6, "body snapped to the torso xz")
	check(absf(c.global_position.y) < 0.15, "clamped to the ground (y %.2f)" % c.global_position.y)
	var ok = true
	for k in kept:
		if (parts[k] as Node3D).get_parent() != kept[k][0]:
			ok = false
	check(ok, "pivots handed back to the model")
	seq = await _track(c, 3.0, func() -> bool: return c.state == "flee")
	check(seq == ["rising", "flee"], "then rises and flees (%s)" % str(seq))
	await _frames(2)
	check(Ragdoll.live_count(self) == 0, "ragdoll freed after the get-up")

	# --- blocked get-up: a low roof over the body makes the ped wait
	var e = _ped(Vector3(40, 0, 0), 6)
	await _frames(3)
	_hit(e, 9.0)
	await _frames(240)
	var roof = StaticBody3D.new()
	roof.collision_layer = 1
	var rs = CollisionShape3D.new()
	var rb = BoxShape3D.new()
	rb.size = Vector3(40, 0.2, 40)
	rs.shape = rb
	roof.add_child(rs)
	roof.position = Vector3(40, 1.2, -6)
	root3.add_child(roof)
	await _frames(400)  # DOWN_TIME has passed
	check(e.state == "down", "waits while something blocks standing (%s)" % e.state)
	roof.queue_free()
	await _frames(120)
	check(e.state in ["rising", "flee"], "stands once clear (%s)" % e.state)

	# --- ragdoll cap: extras use the plain fall
	var crowd = []
	for i in 9:
		var q = _ped(Vector3(60 + i * 2, 0, 0), 10 + i)
		crowd.append(q)
	await _frames(3)
	for q in crowd:
		_hit(q, 9.0)
	await _frames(2)
	var plain = 0
	for q in crowd:
		if q.model.rotation.x < -1.0:
			plain += 1
	check(Ragdoll.live_count(self) <= 6, "at most %d ragdolls (%d)" % [6, Ragdoll.live_count(self)])
	check(plain == 9 - Ragdoll.live_count(self), "the rest use the old fall animation (%d)" % plain)

	# --- repeated hits escalate
	var f = _ped(Vector3(-20, 0, 0), 7)
	await _frames(3)
	f.take_hit(8.0, "punch", Vector3(0, 0, -1))
	await _frames(70)
	f.take_hit(8.0, "punch", Vector3(0, 0, -1))
	await _frames(70)
	check(f._hit_log.size() == 2 and f._after_flee > 7.0, "second hit lengthens the flee (%.0f s)" % f._after_flee)
	f.take_hit(8.0, "punch", Vector3(0, 0, -1))
	check(f._after_flee >= 14.0, "third hit: long flight (%.0f s)" % f._after_flee)

	print("RESULT: %d failure(s)" % fails)
	quit(fails)
