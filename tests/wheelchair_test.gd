extends SceneTree
## Chair and rider turn and roll together, wheels spin, arms push, then settle.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	current_scene = holder
	var chair := CharacterBuilder.build_wheelchair()
	holder.add_child(chair)
	var body := CharacterBuilder.build_person(Color(0.2, 0.3, 0.5), Color(0.1, 0.1, 0.12), Color(0.15, 0.25, 0.6))
	CharacterBuilder.sit_in_wheelchair(body)
	holder.add_child(body)
	var r = load("res://scripts/actors/wheelchair_rider.gd").attach(holder, body, chair)
	for i in 10:
		await process_frame
	var wheel: Node3D = chair.get_node("WheelL")
	var start := wheel.rotation
	body.rotation.y = 1.5
	var pushed := false
	for i in 2000:
		await process_frame
		pushed = pushed or body.has_meta("rolling")
		if absf(chair.rotation.y - 1.5) < 0.01 and i > 5:
			break
	check(absf(chair.rotation.y - body.rotation.y) < 0.001 and absf(chair.rotation.y - 1.5) < 0.05, "chair turns with the rider all the way")
	check(pushed, "arms push while turning")
	check(not wheel.rotation.is_equal_approx(start), "wheels spin")
	for i in 120:
		await process_frame
	check(not body.has_meta("rolling"), "hands rest when still")
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
