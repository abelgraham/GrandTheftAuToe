extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _count() -> int:
	var f: Node = current_scene.get_node_or_null("FootprintField")
	return f.multimesh.visible_instance_count if f else 0


func _run() -> void:
	var builder: GDScript = load("res://scripts/gfx/character_builder.gd")
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	world.add_child(floor_body)
	var car := Node3D.new()
	car.add_to_group("vehicles")
	world.add_child(car)
	var person: Node3D = builder.build_person(Color.RED, Color.BLUE, Color(0, 0, 0, 0))
	car.add_child(person)
	for i in 120:
		car.position.z -= 0.15
		await physics_frame
	check(_count() == 0, "a seated driver leaves no footprints (%d)" % _count())
	car.remove_child(person)
	world.add_child(person)
	for i in 120:
		person.position.z -= 0.05
		await physics_frame
	check(_count() > 3, "the same person walking does (%d)" % _count())
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
