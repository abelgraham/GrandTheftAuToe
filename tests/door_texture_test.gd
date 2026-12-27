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
	for i in 10:
		await physics_frame
	var doors := 0
	var patterned := 0
	for d in root.find_children("*", "", true, false):
		var s: Script = d.get_script()
		if s == null or not s.resource_path.ends_with("swing_door.gd"):
			continue
		doors += 1
		for m in d.find_children("*", "MeshInstance3D", true, false):
			if m.material_override is ShaderMaterial or m.get_surface_override_material(0) is ShaderMaterial:
				patterned += 1
	check(doors > 3, "there are swing doors to look at (%d)" % doors)
	check(patterned == 0, "no door part has a surface pattern (%d)" % patterned)
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
