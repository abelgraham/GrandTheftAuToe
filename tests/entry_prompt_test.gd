extends SceneTree
## Exercise the actual interaction input, including the HUD signal in the entry frame.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1


func _run() -> void:
	GameConfig.start_mode = "new"
	var g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	root.get_node("Missions").abort()
	var car = g.mission_car
	var p = g.player
	car.set_physics_process(false)
	car.speed = 0.0
	for verb in ["Enter", "Steal", "Carjack"]:
		car.owned = verb == "Enter"
		car.stolen = false
		if verb == "Carjack":
			for v in get_nodes_in_group("vehicles"):
				if v.traffic and v.occupant != null:
					car = v
					break
			car.set_physics_process(false)
			car.speed = 0.0
			car.global_position = Vector3(-26, 0.05, -2.5)
		p.teleport_to(car.to_global(Vector3(-1.85, 0.1, 0)))
		await create_timer(0.2).timeout
		check(g.hud._prompt.text.begins_with("[E] " + verb), verb + " prompt near door")
		Input.action_press("interact")
		await physics_frame
		await physics_frame
		Input.action_release("interact")
		check(p.in_vehicle == car and p.prompt == "" and g.hud._prompt.text == "", verb + " clears HUD immediately")
		await create_timer(0.2).timeout
		check(g.hud._prompt.text == "" and p.target == null, verb + " stays clear while seated")
		if p.in_vehicle != null:
			p.exit_vehicle()
		root.get_node("Wanted").reset()
	print("RESULT: %d failure(s)" % failures)
	quit(1 if failures else 0)
