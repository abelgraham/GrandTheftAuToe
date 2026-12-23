extends SceneTree
## Story-mode police combat: Aaron's fists and equipped guns against on-foot officers.
## Hit reactions (stagger, knockback, knockdown, getting back up), wanted consequences,
## and the rule that incapacitated officers never arrest.
##   ~/.local/bin/gta-virtual-test -s tests/police_combat_test.gd -- OUT_DIR   (OUT_DIR optional)
var fails := 0
var out := ""
var W: Node
var M: Node
var EC: Node
var SM: Node
var g: Node
var crimes: Array = []
var busted := 0
const HERE := Vector3(20, 0.1, 0)


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	if out.is_empty():
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


## Spawns an officer exactly at `pos`, frozen (no AI) unless the caller unfreezes him.
const TEST_HP := 60.0


func _officer(pos: Vector3, frozen := true) -> Node:
	var before := get_nodes_in_group("officers").size()
	g.spawn_officer(pos)
	var os := get_nodes_in_group("officers")
	var o: Node = os[os.size() - 1]
	check(os.size() == before + 1, "officer spawned")
	o.hp = TEST_HP   # the hit-count checks below are written for this much; real officers have more
	o.global_position = pos
	o.reset_physics_interpolation()
	o.set_physics_process(not frozen)
	await physics_frame   # the physics server needs a tick to learn the new position (rays, collisions)
	await physics_frame
	return o


func _until(cond: Callable, timeout: float) -> void:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1


func _place(o: Node, pos: Vector3) -> void:
	o.global_position = pos
	o.velocity = Vector3.ZERO
	o.reset_physics_interpolation()
	await physics_frame
	await physics_frame


func _clear() -> void:
	W.reset()
	for u in get_nodes_in_group("police_units"):
		u.free()
	crimes.clear()


func _arm(p: Node) -> void:
	p._attack_cd = 0.0
	p._punch_t = 0.0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	W = root.get_node("Wanted")
	M = root.get_node("Missions")
	EC = root.get_node("Economy")
	SM = root.get_node("SaveManager")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.6).timeout
	M.abort()
	W.crime_result.connect(func(kind: String, witnessed: bool, who: String) -> void: crimes.append([kind, witnessed, who]))
	W.busted.connect(func() -> void: busted += 1)
	var p: Node = g.player
	p.teleport_to(HERE)
	p.model.rotation.y = 0.0   # facing -Z
	await create_timer(0.5).timeout
	W.enabled = false   # sections A/B drive heat by hand; no spawns or arrests mid-test
	await _gallery(p)
	await _fists(p)
	await _guns(p)
	W.enabled = true
	await _consequences(p)
	await _no_arrest(p)
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


## Clean side-on pictures: one officer, camera beside Aaron's right shoulder, poses held still.
func _gallery(p: Node) -> void:
	if out.is_empty():
		return
	_clear()
	var o: Node = await _officer(HERE + Vector3(0, 0, -1.4))
	g.cam_rig.yaw = PI / 2.0
	await create_timer(1.4).timeout
	_arm(p)
	p.attack()
	o.set_physics_process(true)
	p.set_physics_process(true)
	await physics_frame
	await physics_frame
	o.set_physics_process(false)
	p.set_physics_process(false)
	await _shot("1_stagger")
	p.set_physics_process(true)
	o.take_hit(999.0, "punch", Vector3(0, 0, -1))
	await physics_frame
	await _shot("2_down")
	g.cam_rig.yaw = 0.0
	_clear()


func _fists(p: Node) -> void:
	print("--- A: fists")
	_clear()
	var ahead: Node = await _officer(HERE + Vector3(0, 0, -1.2))
	var behind: Node = await _officer(HERE + Vector3(0, 0, 1.2))
	var side: Node = await _officer(HERE + Vector3(1.2, 0, 0))
	var hp0: float = ahead.hp
	_arm(p)
	var n: int = p.attack()
	check(n == 1, "punch hits one officer (%d)" % n)
	check(ahead.hp == hp0 - 20.0 and behind.hp == hp0 and side.hp == hp0, "only the officer in front took damage (hp %.0f / %.0f / %.0f)" % [ahead.hp, behind.hp, side.hp])
	check(ahead.state == "stagger" and ahead.is_incapacitated(), "hit officer staggers")
	check(ahead.velocity.z < -1.0, "knocked back away from Aaron (vz %.1f)" % ahead.velocity.z)
	ahead.set_physics_process(true)
	await physics_frame
	await physics_frame
	check(ahead.model.rotation.x > 0.05, "officer rocks back in reaction (tilt %.2f)" % ahead.model.rotation.x)
	await _until(func(): return ahead.state == "chase", 8.0)
	check(ahead.state == "chase" and absf(ahead.model.rotation.x) < 0.01, "stagger ends and he straightens up (state %s tilt %.2f hit_t %.2f)" % [ahead.state, ahead.model.rotation.x, ahead._hit_t])
	ahead.set_physics_process(false)
	await _place(ahead, HERE + Vector3(0, 0, -1.2))
	# two more punches put him down
	for i in 2:
		await create_timer(0.2).timeout
		_arm(p)
		p.attack()
	check(ahead.state == "down" and ahead.hp <= 0.0, "third punch knocks him down (hp %.0f)" % ahead.hp)
	check(ahead.model.rotation.x > 1.4 and ahead.knockouts == 1, "he is lying flat")
	await physics_frame
	check(ahead._cs.disabled, "downed officer's collision is switched off")
	await create_timer(0.2).timeout
	_arm(p)
	check(p.attack() == 0, "a downed officer cannot be hit again")
	# he gets up on his own, weaker, and is a normal officer again
	ahead.set_physics_process(true)
	ahead._hit_t = 0.05
	await _until(func(): return ahead.state == "chase", 8.0)
	check(ahead.state == "chase" and ahead.hp > 0.0 and ahead.hp < GameConfig.OFFICER_HP and not ahead._cs.disabled, "officer gets back up (hp %.0f)" % ahead.hp)
	check(absf(ahead.model.rotation.x) < 0.01, "and stands upright")
	_clear()


func _guns(p: Node) -> void:
	print("--- B: equipped weapons")
	_clear()
	SM.arsenal.clear()
	p.grant_weapon("mitten_popper", 10)
	p.grant_weapon("walleye_scattergun", 4)
	var o: Node = await _officer(HERE + Vector3(0, 0, -7.0))
	check(p.equip("mitten_popper"), "equipped the Mitten Popper")
	_arm(p)
	check(p.attack() == 1 and o.state == "stagger" and o.hp == 25.0, "popper shot hits at range (hp %.0f)" % o.hp)
	check(SM.arsenal["mitten_popper"] == 9, "shot spent a round")
	await create_timer(0.2).timeout
	_arm(p)
	p.attack()
	check(o.state == "down", "second popper shot puts him down")
	o.set_physics_process(true)
	o._hit_t = 0.01
	await create_timer(0.3).timeout
	o.set_physics_process(false)
	check(o.state == "chase", "back on his feet for the next test")
	check(p.equip("walleye_scattergun"), "equipped the Scattergun")
	await _place(o, HERE + Vector3(0, 0, -7.0))
	o.hp = 30.0   # at 7 m the spread drops pellets; half a blast is enough to prove it floors him
	_arm(p)
	await create_timer(0.15).timeout
	check(p.attack() == 1 and o.state == "down", "one scattergun blast knocks him down")
	# shooting the other way hits nothing
	var o2: Node = await _officer(HERE + Vector3(0, 0, 7.0))
	_arm(p)
	var misses: int = p.attack()
	check(misses == 0 and o2.hp == TEST_HP, "shots go where Aaron faces: the officer behind him is untouched")
	p.equip("fists")
	_clear()


func _consequences(p: Node) -> void:
	print("--- C: wanted consequences")
	_clear()
	check(W.heat == 0, "starts with no heat")
	var o: Node = await _officer(HERE + Vector3(0, 0, -1.2))
	_arm(p)
	p.attack()
	for i in 2:
		await create_timer(0.2).timeout
		_arm(p)
		p.attack()
	await _until(func(): return W.heat >= 1, 10.0)
	var assaults := crimes.filter(func(c): return c[0] == "assault_officer")
	check(assaults.size() == 1 and assaults[0][1] == true and assaults[0][2] == "the police", "punching an officer is reported by the police, no civilian witness needed")
	check(W.heat == 1, "heat rises to 1 (%d)" % W.heat)
	check(o.state == "down", "officer is down")
	check(crimes.filter(func(c): return c[0] == "assault_officer").size() == 1, "one fight is one assault report, not one per punch")
	check(crimes.filter(func(c): return c[0] == "officer_down").size() == 1, "putting an officer down is reported once")
	check(W.heat >= 1 and W.heat <= 2, "heat stays in range (%d)" % W.heat)
	_clear()


func _no_arrest(p: Node) -> void:
	print("--- D: incapacitated officers do not arrest")
	_clear()
	W._set_heat(1)
	W.report_sighting(HERE)
	var down: Node = await _officer(HERE + Vector3(0, 0, -1.0))
	down.take_hit(999.0, "punch", Vector3(0, 0, -1))
	check(down.state == "down", "officer adjacent to Aaron is knocked down")
	busted = 0
	await create_timer(GameConfig.ARREST_TIME_FOOT + 1.2).timeout
	check(busted == 0 and W.arrest_progress == 0.0, "no arrest by an officer lying at his feet (progress %.2f)" % W.arrest_progress)
	# control: a healthy officer in the same spot does arrest, so this test can fail
	down.free()
	var healthy: Node = await _officer(HERE + Vector3(0, 0, -1.0))
	var t := 0.0
	while busted == 0 and t < 4.0:
		await create_timer(0.1).timeout
		t += 0.1
	check(busted >= 1 and healthy != null, "control: a healthy officer arrests within %.1fs" % t)
