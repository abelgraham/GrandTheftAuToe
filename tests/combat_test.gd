extends SceneTree
## Pedestrian collisions, unarmed/armed attacks, the weapon wheel and their consequences.
##   godot --headless --fixed-fps 60 --path . -s tests/combat_test.gd

var fails := 0
var g
var p
var reports := 0   # witnessed crimes reported during the current scenario


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	GameConfig.start_mode = "new"
	GameConfig.radio_force = 0
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	p = g.player
	var wanted = root.get_node("Wanted")
	wanted.crime_result.connect(func(_k: String, witnessed: bool, _w: String) -> void:
		if witnessed:
			reports += 1)
	_isolate()
	_wheel_layout()
	await _wheel_selection()
	await _punches(wanted)
	await _guns(wanted)
	await _vehicle(wanted)
	await _consequences(wanted)
	_save_roundtrip()
	print("RESULT: %d failure(s)" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	quit(1 if fails > 0 else 0)


## Park every pre-existing pedestrian and car so only the test actors matter.
func _isolate() -> void:
	for n in g.get_tree().get_nodes_in_group("witnesses"):
		n.remove_from_group("witnesses")
		n.remove_from_group("pedestrians")
		n.global_position = Vector3(400, 0, 400)
		n.process_mode = Node.PROCESS_MODE_DISABLED
	for n in g.get_tree().get_nodes_in_group("vehicles"):
		if n != g.mission_car:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			n.position = Vector3(500, 0, 500)
	g.mission_car.position = Vector3(300, 0.1, 300)


func _ped(id: String, pos: Vector3):
	var n = g._make_ped(id, id, "ped", pos, Color(0.4, 0.4, 0.6))
	return n


func _reset_scene() -> void:
	var w = root.get_node("Wanted")
	w.reset()
	reports = 0
	for n in g.get_tree().get_nodes_in_group("pedestrians"):
		n.queue_free()


func _wheel_layout() -> void:
	for s in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440)]:
		var lay: Dictionary = g.hud.overlay.wheel_layout(s)
		var r: Rect2 = lay["bounds"]
		check(Rect2(Vector2.ZERO, s).encloses(r), "weapon wheel fits %dx%d (16:9)" % [s.x, s.y])
		check(float(lay["outer"]) > s.y * 0.2 and int(lay["font"]) >= 13, "wheel is large and legible at %dx%d" % [s.x, s.y])
	var n := Weapons.ORDER.size()
	var clockwise := true
	for k in n:
		clockwise = clockwise and p.sector_at(Vector2.UP.rotated(TAU * k / n) * 100.0) == k
	check(clockwise, "mouse direction maps to sectors clockwise from the top")


func _mouse(v: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = v
	p._unhandled_input(ev)


func _wheel_selection() -> void:
	p.teleport_to(Vector3(0, 0.1, 20))
	await _frames(5)
	check(p.owns("fists") and p.weapon_id == "fists", "Fists owned and equipped by default")
	check(not p.owns("mitten_popper"), "guns are not owned until bought")
	# open, pick a locked weapon, release: nothing changes
	Input.action_press("weapon_wheel")
	await _frames(3)
	check(p.wheel_open and not p.cam_rig.look_enabled, "holding Tab opens the wheel and freezes the camera")
	_mouse(Vector2(120, 0))
	check(p.wheel_hover == p.sector_at(Vector2(120, 0)), "mouse right highlights the sector on the right")
	Input.action_release("weapon_wheel")
	await _frames(3)
	check(not p.wheel_open and p.cam_rig.look_enabled and p.weapon_id == "fists", "releasing on a locked weapon keeps Fists")
	# owned weapon equips on release
	p.grant_weapon("mitten_popper", 6)
	Input.action_press("weapon_wheel")
	await _frames(3)
	_mouse(Vector2(0, 0))
	_mouse(Vector2(120, 0))
	Input.action_release("weapon_wheel")
	await _frames(3)
	check(p.weapon_id == "mitten_popper" and p._held != null, "owned gun equips from the wheel and shows in hand")
	# cancel with right mouse and with Esc
	Input.action_press("weapon_wheel")
	await _frames(3)
	_mouse(Vector2(0, -130))
	check(p.wheel_hover == 0, "Fists sector is at the top")
	Input.action_press("wheel_cancel")
	await _frames(2)
	Input.action_release("wheel_cancel")
	Input.action_release("weapon_wheel")
	await _frames(3)
	check(not p.wheel_open and p.weapon_id == "mitten_popper", "right mouse cancels without changing weapon")
	Input.action_press("weapon_wheel")
	await _frames(3)
	_mouse(Vector2(0, -130))
	check(p.cancel_wheel() and not p.wheel_open and p.cam_rig.look_enabled, "Esc cancel path closes the wheel")
	Input.action_release("weapon_wheel")
	await _frames(3)
	check(p.weapon_id == "mitten_popper", "cancelled wheel does not equip on key release")
	# Fists are always selectable
	Input.action_press("weapon_wheel")
	await _frames(3)
	var k := InputEventKey.new()
	k.keycode = KEY_1
	k.pressed = true
	p._unhandled_input(k)
	Input.action_release("weapon_wheel")
	await _frames(3)
	check(p.weapon_id == "fists" and p._held == null, "key 1 + release always returns to Fists")
	root.get_node("SaveManager").arsenal.clear()


func _punches(wanted) -> void:
	_reset_scene()
	await _frames(2)
	p.teleport_to(Vector3(0, 0.1, 20))
	p.model.rotation.y = 0.0
	var victim = _ped("victim", Vector3(0, 0, 18.8))
	var watcher = _ped("watcher", Vector3(-6, 0, 24))
	await _frames(3)
	check(victim.is_in_group("pedestrians"), "street peds are attackable")
	var hit: int = p.attack()
	check(hit == 1 and victim.state == "stagger" and victim.hp < victim.MAX_HP, "punch staggers the pedestrian (hp %.0f)" % victim.hp)
	check(p.attack() == 0, "attack cooldown blocks instant repeats")
	check(wanted.pending_reports.size() == 1, "witnessed assault queues exactly one report")
	# keep punching: more hits, still a single incident
	for i in 3:
		await _frames(30)
		victim._last_hit_msec = -100000
		p._attack_cd = 0.0
		p.attack()
	check(victim.state == "down" and victim.knockouts == 1, "third punch knocks the pedestrian down (non-graphic, dazed)")
	check(wanted.pending_reports.size() + (1 if wanted.heat > 0 else 0) <= 1 and reports == 1, "repeated punches on one victim are one incident (reports=%d)" % reports)
	check(not victim.can_witness(), "a downed pedestrian cannot witness")
	await create_timer(2.5).timeout
	check(wanted.heat == 1, "witness report raises wanted level to 1")
	await create_timer(7.0).timeout
	check(victim.state in ["flee", "walk", "idle"] and victim.rotation.x == 0.0 and absf(victim.model.rotation.x) < 0.01, "victim gets up and flees afterwards (%s)" % victim.state)
	# police respond
	await create_timer(4.0).timeout
	check(get_nodes_in_group_count("police_cars") >= 1, "police are dispatched after the report")
	# no witness -> no heat
	_reset_scene()
	await _frames(2)
	p.teleport_to(Vector3(0, 0.1, 20))
	var lone = _ped("lone", Vector3(0, 0, 18.8))
	await _frames(3)
	p.attack()
	await create_timer(3.0).timeout
	check(wanted.heat == 0 and wanted.pending_reports.is_empty() and reports == 0, "unwitnessed attack causes no heat")
	# story NPCs are not valid targets
	var lookout = g._make_ped("rick2", "Rick2", "lookout", Vector3(0, 0, 18.9), Color.RED)
	await _frames(2)
	check(not lookout.take_hit(50.0, "punch", Vector3.FORWARD), "story NPCs ignore hits")
	lookout.queue_free()


func get_nodes_in_group_count(grp: String) -> int:
	return g.get_tree().get_nodes_in_group(grp).size()


func _guns(wanted) -> void:
	_reset_scene()
	await _frames(2)
	p.teleport_to(Vector3(0, 0.1, 20))
	p.model.rotation.y = 0.0
	var target = _ped("target", Vector3(0, 0, 10))
	var watcher = _ped("watcher2", Vector3(-6, 0, 24))
	await _frames(3)
	p.grant_weapon("mitten_popper", 2)
	check(p.equip("mitten_popper"), "equip owned gun")
	p._attack_cd = 0.0
	check(p.attack() == 1 and p.ammo_of("mitten_popper") == 1, "gun hits at range and spends ammo")
	check(target.state in ["stagger", "down"], "target reacts (%s)" % target.state)
	check(wanted.pending_reports.size() == 1 and reports == 1, "gunfire is reported once")
	p._attack_cd = 0.0
	target._last_hit_msec = -100000
	p.attack()
	p._attack_cd = 0.0
	check(p.attack() == 0 and p.ammo_of("mitten_popper") == 0, "empty gun does nothing")
	p.equip("fists")
	root.get_node("SaveManager").arsenal.clear()


func _vehicle(wanted) -> void:
	_reset_scene()
	await _frames(2)
	var car = g.mission_car
	car.process_mode = Node.PROCESS_MODE_INHERIT
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(2.5, 0.1, 55))  # northbound
	car.speed = 0.0
	p.teleport_to(car.global_position + Vector3(0, 0, 5))
	p.enter_vehicle(car)
	var a = _ped("walker_a", Vector3(2.5, 0, 38))
	var b = _ped("walker_b", Vector3(2.0, 0, 36))
	var watcher = _ped("watcher3", Vector3(-6, 0, 44))
	await _frames(3)
	# slow bump does nothing
	car.speed = 1.0
	var calm = _ped("calm", Vector3(2.5, 0, 53.5))
	await _frames(2)
	check(calm.state != "stagger" and calm.state != "down", "walking-pace contact is not a collision")
	calm.queue_free()
	Input.action_press("move_forward")
	car.speed = 13.0
	var hit_signals := [0]
	car.pedestrian_hit.connect(func() -> void: hit_signals[0] += 1)
	for i in 240:
		await physics_frame
		if a.is_incapacitated() and b.is_incapacitated():
			break
	Input.action_release("move_forward")
	check(a.state == "down" and a.knockouts == 1, "car at speed knocks a pedestrian down")
	check(b.is_incapacitated(), "second pedestrian in the path is also hit")
	check(a.hp < a.MAX_HP, "collision damage applied once per pedestrian (hp %.0f)" % a.hp)
	check(reports == 1, "two victims in one collision = one reported incident (reports=%d)" % reports)
	var before = wanted.pending_reports.size()
	car.speed = -3.0
	await _frames(10)
	check(wanted.pending_reports.size() <= before and reports == 1, "driving over the victims again adds no report")
	await create_timer(2.8).timeout
	check(wanted.heat == 1, "hit-and-run raises wanted level to 1 (heat %d)" % wanted.heat)
	check(a.model.rotation.x != 0.0 or a.state == "flee" or a._rag != null, "victim is visibly laid out (no gore)")


func _consequences(wanted) -> void:
	var eco = root.get_node("Economy")
	eco.cash = 500
	wanted.busted.emit()
	await create_timer(2.0).timeout
	check(eco.cash < 500, "existing arrest penalty still applies after a violent crime (cash %d)" % eco.cash)
	check(wanted.heat == 0 and g.player.in_vehicle == null, "arrest resets heat and player")


func _save_roundtrip() -> void:
	var sm = root.get_node("SaveManager")
	sm.arsenal = {"hotdish_hose": 40}
	sm.save_game()
	sm.arsenal = {}
	check(sm.load_game() and sm.arsenal.get("hotdish_hose", 0) == 40, "owned weapons and ammo persist in the save")
	sm.arsenal = {}
