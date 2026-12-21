extends SceneTree
## Every boarded sign's text fits the room SignFit allotted it. Also lists signs with no board found.

func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var wb: Node3D = load("res://scripts/world/world_builder.gd").new()
	root.add_child(wb)
	StaticMerge.enabled = false
	wb.build(false)
	var fitted := 0
	var bad := 0
	for l: Label3D in wb.find_children("*", "Label3D", true, false):
		if l.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			continue
		if not l.has_meta("sign_room"):
			print("  no board: %s @ %s %s" % [l.text.replace("\n", "/"), l.global_position, SignFit.text_size(l)])
			continue
		fitted += 1
		var room: Vector2 = l.get_meta("sign_room")
		if l.get_meta("sign_k", 1.0) < 0.6:
			print("  shrunk %.2f: %s @ %s room %s" % [l.get_meta("sign_k"), l.text.replace("\n", "/"), l.global_position, room])
		var s := SignFit.text_size(l)
		if s.x > room.x + 0.001 or s.y > room.y + 0.001 or s.y < 0.06:
			bad += 1
			print("FAIL %s: text %s room %s" % [l.text.replace("\n", "/"), s, room])
	print("sign_fit: %d fitted, %d bad" % [fitted, bad])
	quit(1 if bad > 0 or fitted < 30 else 0)
