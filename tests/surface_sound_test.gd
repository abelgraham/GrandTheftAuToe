extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var feel: Node = g.player.feel
	var bend: Vector2 = load("res://scripts/world/south_metro.gd").highway()[13]   # mid-curve
	check(feel.ground_at(Vector3(bend.x, 0, bend.y)) == "road", "Highway 10 is plowed road")
	check(feel.ground_at(Vector3(-30, 0, 0)) == "road", "downtown streets are road")
	check(feel.ground_at(Vector3(330, 0, -10)) == "hard", "the airport apron is cleared concrete")
	check(feel.ground_at(Vector3(-240, 0, -60)) == "snow", "open country is snow")
	var gen: GDScript = load("res://scripts/core/audio_gen.gd")
	var steps := {}
	var tyres := {}
	for s in ["snow", "road", "hard"]:
		steps[gen.step(s, 0).data] = true
		tyres[gen.tyres(s).data] = true
	check(steps.size() == 3 and tyres.size() == 3, "each surface has its own footstep and tyre noise")
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
