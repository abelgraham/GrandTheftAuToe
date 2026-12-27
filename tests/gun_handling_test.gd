extends SceneTree
## Magazines, reloading, and the gun following the hand.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var p: Node3D = g.player
	p.grant_weapon("mitten_popper", 20)
	p.equip("mitten_popper")
	check(p.gun.loaded("mitten_popper") == 8, "a full magazine of 8")
	for i in 8:
		p.attack()
		await create_timer(0.1).timeout
	check(p.gun.loaded("mitten_popper") == 0 and p.ammo_of("mitten_popper") == 12, "eight shots empty it")
	var before: int = p.ammo_of("mitten_popper")
	p.attack()
	check(p.gun.reloading and p.ammo_of("mitten_popper") == before, "an empty pull reloads and fires nothing")
	await create_timer(1.3).timeout
	check(not p.gun.reloading and p.gun.loaded("mitten_popper") == 8, "reloaded")
	await process_frame
	var gun: Node3D = p.held_gun()
	check(gun != null and gun.global_position.distance_to(p.global_position + Vector3(0, 1.0, 0)) < 1.0, "gun is in his hand")
	Input.action_press("aim")
	for i in 4:
		await process_frame
	check(String(p.model.get_meta("gun_pose", "")).begins_with("Pistol_"), "aiming poses the arm with the pistol clips (%s)" % p.model.get_meta("gun_pose", ""))
	Input.action_release("aim")
	p.equip("fists")
	await process_frame
	await process_frame
	check(not p.model.has_meta("gun_pose") and p.held_gun() == null, "put away")
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
