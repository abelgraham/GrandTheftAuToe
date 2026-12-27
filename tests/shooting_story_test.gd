extends SceneTree
## Story-mode gun refinement: camera-accurate aim, pitch, assist, pellets, recoil, hit marker, cover.
##   godot --headless --fixed-fps 60 --path . -s tests/shooting_story_test.gd

var fails := 0
var g
var p
var rig
var shots: Array = []


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame   # the camera turns here; a busy machine runs several physics ticks per frame


func _ped(id: String, pos: Vector3):
	var n = g._make_ped(id, id, "ped", pos, Color(0.4, 0.4, 0.6))
	n.set_physics_process(false)   # stands exactly where put, still shootable
	n.set_process(false)
	n.global_position = pos
	return n


func _look(yaw: float, pitch: float) -> void:
	rig.yaw = yaw
	rig.pitch = pitch
	rig._cy = yaw
	rig._cp = pitch
	rig._pivot_smooth = p.global_position


func _clear_peds() -> void:
	for n in g.get_tree().get_nodes_in_group("pedestrians"):
		n.remove_from_group("pedestrians")
		n.remove_from_group("witnesses")
		n.global_position = Vector3(400, 0, 400)
		n.set_physics_process(false)
		n.set_process(false)
	root.get_node("Wanted").reset()


func _fire() -> int:
	p._attack_cd = 0.0
	return p.attack()


func _run() -> void:
	GameConfig.start_mode = "new"
	GameConfig.radio_force = 0
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	p = g.player
	rig = p.cam_rig
	p.shot_result.connect(func(r: Dictionary) -> void: shots.append(r))
	for n in g.get_tree().get_nodes_in_group("vehicles"):
		n.process_mode = Node.PROCESS_MODE_DISABLED
	_clear_peds()
	p.teleport_to(Vector3(0, 0.1, 20))
	p.grant_weapon("mitten_popper", 200)
	p.grant_weapon("walleye_scattergun", 40)
	p.equip("mitten_popper")
	await _frames(3)

	# --- defs
	for id in ["mitten_popper", "walleye_scattergun", "hotdish_hose"]:
		var d: Dictionary = Weapons.DEFS[id]
		check(d.has("spread") and d.has("recoil") and d.has("pellets"), "%s has spread/recoil/pellets" % id)
	check(int(Weapons.DEFS["walleye_scattergun"]["pellets"]) > 1, "scattergun fires several pellets")

	# --- aim comes from the camera, not body facing
	p.model.rotation.y = -PI / 2.0   # body faces +X
	p.aiming = true
	var target = _ped("t_cam", Vector3(0, 0, 10))     # straight down the camera ray (-Z)
	var decoy = _ped("t_body", Vector3(10, 0, 20))     # straight down body facing (+X)
	_look(0.0, -0.05)
	await _frames(3)
	check(p.aim_over_target, "reticle reports a valid target under the crosshair")
	var n0 := shots.size()
	check(_fire() == 1, "shot follows the camera onto the target")
	check(target.hp < target.MAX_HP and decoy.hp == decoy.MAX_HP, "body-facing decoy untouched")
	check(shots.size() == n0 + 1 and shots[-1]["hit"], "shot_result emitted with a hit")
	check(p.hit_marker_t > 0.0 and not p.hit_marker_down, "hit marker on a plain hit (white)")
	p.model.rotation.y = 0.0

	# --- miss: camera looks away from every ped
	_clear_peds()
	var far = _ped("t_far", Vector3(0, 0, 10))
	_look(PI / 2.0, 0.0)   # looking -X
	await _frames(3)
	check(not p.aim_over_target, "reticle not red when nothing is under it")
	check(_fire() == 0 and far.hp == far.MAX_HP, "miss: camera away from the ped hits nothing")
	check(not shots[-1]["hit"], "shot_result reports a miss")

	# --- pitch: ped on a ledge above
	_clear_peds()
	var high = _ped("t_high", Vector3(0, 3.5, 10))
	var chest: Vector3 = high.global_position + Vector3(0, 1.0, 0)
	var cp: Vector3 = rig.cam.global_position
	var pitch := atan2(chest.y - (p.global_position.y + 1.7), 20.0 - chest.z)
	_look(0.0, pitch)
	await _frames(3)
	check(_fire() == 1 and high.hp < high.MAX_HP, "pitch: a ped above the muzzle can be hit")
	check(float(shots[-1]["point"].y) > 2.5, "shot travels upward (y=%.2f)" % shots[-1]["point"].y)

	# --- cover blocks
	_clear_peds()
	var behind = _ped("t_cover", Vector3(0, 0, 10))
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 4, 0.5)
	cs.shape = box
	wall.add_child(cs)
	g.add_child(wall)
	wall.global_position = Vector3(0, 2, 14)
	_look(0.0, -0.05)
	await _frames(3)
	check(not p.aim_over_target, "ped behind a wall is not a reticle target")
	check(_fire() == 0 and behind.hp == behind.MAX_HP, "cover blocks the shot (and aim assist)")
	wall.queue_free()
	await _frames(2)

	# --- pellets: scattergun, one victim, damage dealt
	_clear_peds()
	var near = _ped("t_pellet", Vector3(0, 0, 16))
	p.equip("walleye_scattergun")
	_look(0.0, -0.05)
	await _frames(3)
	var tracer_nodes := 0
	var before: int = p.get_parent().get_child_count()
	check(_fire() == 1, "scattergun hits a close ped once (pellets summed)")
	check(near.hp < near.MAX_HP, "scattergun damages (hp %.0f)" % near.hp)
	check(p.get_parent().get_child_count() > before, "flash/tracer/impact nodes spawned")

	# --- spread model
	p.equip("mitten_popper")
	p._bloom = 0.0
	p.aiming = false
	var hip: float = p.spread_deg()
	p.aiming = true
	var aimed: float = p.spread_deg()
	check(aimed < hip, "aimed spread %.2f < hip spread %.2f" % [aimed, hip])
	p.aiming = false
	p._bloom = 0.0
	for i in 3:
		_fire()
	check(p.spread_deg() > hip, "rapid hip fire grows bloom (%.2f > %.2f)" % [p.spread_deg(), hip])

	# --- recoil kick settles
	_clear_peds()
	rig.kick = 0.0
	rig.shake = 0.0
	_fire()
	check(rig.kick > 0.0 and rig.shake > 0.0, "recoil kick and shake applied (%.3f, %.3f)" % [rig.kick, rig.shake])
	await create_timer(0.4).timeout
	check(rig.kick == 0.0 and rig.shake == 0.0, "recoil settles to zero")
	check(p.hit_marker_t == 0.0, "hit marker expires")

	# --- gold marker when a ped goes down
	_clear_peds()
	var vic = _ped("t_down", Vector3(0, 0, 14))
	p.equip("walleye_scattergun")
	p.aiming = true
	_look(0.0, -0.05)
	await _frames(3)
	var downed := false
	for i in 8:
		vic._last_hit_msec = -100000
		_fire()
		if vic.state == "down":
			downed = true
			break
	check(downed and p.hit_marker_down and p.hit_marker_t > 0.0, "gold hit marker when the ped goes down")

	print("RESULT: %d failure(s)" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	quit(1 if fails > 0 else 0)
