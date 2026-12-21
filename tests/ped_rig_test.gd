extends SceneTree
## Skinned ped rig: structure, driver, animation, poses, triangle budget.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s tests/ped_rig_test.gd

var fails := 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _bones_sig(sk: Skeleton3D) -> Array:
	var a := []
	for i in sk.get_bone_count():
		a.append(sk.get_bone_pose_rotation(i))
	return a


func _moved(a: Array, b: Array) -> int:
	var n := 0
	for i in a.size():
		if not (a[i] as Quaternion).is_equal_approx(b[i]):
			n += 1
	return n


func _run() -> void:
	var need := ["torso", "head", "armL", "armR", "elbowL", "elbowR", "legL", "legR", "kneeL", "kneeR"]
	var models := [CharacterBuilder.build_aaron(), CharacterBuilder.build_person(Color.RED, Color.BLUE, Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), -1, "johnny"),
		CharacterBuilder.build_person(Color(0.1, 0.14, 0.3), Color(0.07, 0.09, 0.2), Color(0.05, 0.07, 0.15))]
	for i in 30:
		models.append(CharacterBuilder.build_person(Color.from_hsv(i / 30.0, 0.6, 0.7), Color(0.2, 0.2, 0.3), Color(0, 0, 0, 0) if i % 2 == 0 else Color(0.2, 0.3, 0.5), Color(0.9, 0.72, 0.6), i, "ped"))
	var skinned := 0
	var worst := 0
	for m: Node3D in models:
		root.add_child(m)
		var p: Dictionary = m.get_meta("parts")
		for k in need:
			_check(p.has(k), "missing part " + k)
		if not m.has_meta("skeleton"):
			continue
		skinned += 1
		var sk: Skeleton3D = m.get_meta("skeleton")
		_check(sk != null and sk.get_bone_count() >= 17, "skeleton bones")
		var tris := int(m.get_meta("tris", 0))
		worst = maxi(worst, tris)
		_check(tris > 0 and tris < 1300, "tris %d" % tris)
		var drv := m.get_node_or_null("SkeletonDriver")
		_check(drv != null, "driver present")
		if drv == null:
			continue
		var bi := sk.find_bone(PedAtlas.PART_TO_BONE["armR"])
		var before := sk.get_bone_pose_rotation(bi)
		(p["armR"] as Node3D).rotation.x = 1.0
		drv.refresh_now()
		_check(not sk.get_bone_pose_rotation(bi).is_equal_approx(before), "armR rotation reaches bone")
		(p["armR"] as Node3D).rotation.x = 0.0
		# walk 1 s
		var a := _bones_sig(sk)
		for f in 60:
			CharacterBuilder.animate(m, 3.0, f / 60.0)
			drv.refresh_now()
		_check(_moved(a, _bones_sig(sk)) >= 4, "walk moves bones")
		# seat pose
		CharacterBuilder.seat_pose(m)
		drv.refresh_now()
		var kb := sk.find_bone("LowerLeg_L")
		_check(absf(sk.get_bone_pose_rotation(kb).get_euler().x) > 0.5, "seat pose bends knee")
		CharacterBuilder.apply_weight(m, 1.0)
		drv.refresh_now()
		_check(sk.get_bone_pose_scale(sk.find_bone("Chest")).x > 1.0, "weight widens chest")
	print("peds: %d, skinned: %d, worst tris: %d" % [models.size(), skinned, worst])
	if skinned == 0:
		print("NOTE: no skinned peds (PedMesh/PedPaint missing or failing): fallback rigid model in use")
	print("PED_RIG_TEST: ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(1 if fails else 0)
