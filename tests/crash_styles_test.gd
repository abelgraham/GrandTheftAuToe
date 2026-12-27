extends SceneTree
## Every body style: front, side and rear wrecks leave all four wheels mounted and turning, the hood opens,
## something comes off, and reset() puts back every mesh, transform, material and the far proxy.
##   godot --headless --path . -s tests/crash_styles_test.gd
var fails := 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
		print("FAIL  ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _snapshot(v: Vehicle) -> Array:
	var a := []
	for n in v.model.find_children("*", "Node3D", true, false):
		var mi := n as MeshInstance3D
		a.append([n.name, (n as Node3D).transform, (n as Node3D).visible, mi.mesh if mi else null, mi.material_override if mi else null])
	return a


func _run() -> void:
	for style: String in VehicleBuilder.STYLES:
		var v := Vehicle.new()
		v.style = style
		root.add_child(v)
		v.set_physics_process(false)
		await process_frame
		var base := _snapshot(v)
		var hood := v.model.get_node_or_null("Hood") as Node3D
		var hood_at := hood.transform if hood else Transform3D.IDENTITY
		for hit: Vector3 in [Vector3(0.4, 0.7, -2.35), Vector3(-0.97, 0.7, 0.1), Vector3(0.2, 0.7, 2.35), Vector3(-0.3, 0.7, -2.35)]:
			CrashFx.apply_hit(v, hit, 22.0)
		_check(hood != null and hood.transform != hood_at, style + ": hood opens")
		_check(v.model.get_node_or_null("FarProxy") == null, style + ": wreck is drawn from its parts")
		var hidden := 0
		for n: MeshInstance3D in v.model.find_children("*", "MeshInstance3D", true, false):
			if not n.visible:
				hidden += 1
		_check(hidden > 0, style + ": parts fall off")
		_check(v._wheels.size() == 4, style + ": four wheels")
		for w: Node3D in v._wheels:
			var at: Vector3 = v.model.to_local(w.global_position)
			_check(absf(absf(at.x) - 0.92) < 0.15 and at.y > 0.25 and at.y < 0.4, "%s: wheel stays on its axle %s" % [style, at])
		var before: float = v._wheels[0].rotation.x
		v.speed = 10.0
		v._update_visuals(0.05, 0.0)
		_check(absf(angle_difference(before, v._wheels[0].rotation.x)) > 0.5, style + ": bent wheel still spins")
		CrashFx.tick(v, 0.016)
		for w: Node3D in v._wheels:
			w.rotation.x = 0.0
		for sp: Node3D in v._steer_pivots:
			sp.rotation.y = 0.0
		v.speed = 0.0
		v.reset_home()
		v.model.rotation = Vector3.ZERO
		v.model.position = Vector3.ZERO
		var after := _snapshot(v)
		_check(CrashFx.damage_of(v) == 0.0, style + ": reset clears damage")
		_check(v.model.get_node_or_null("FarProxy") != null, style + ": reset restores the far proxy")
		base = base.filter(func(e: Array) -> bool: return e[0] != &"FarProxy")
		after = after.filter(func(e: Array) -> bool: return e[0] != &"FarProxy")
		var same := base.size() == after.size()
		for i in mini(base.size(), after.size()):
			var a: Array = base[i]
			var b: Array = after[i]
			if not ((a[1] as Transform3D).is_equal_approx(b[1]) and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]):
				same = false
				print("  differs: ", style, " ", a[0])
				break
		_check(same, style + ": reset restores every part")
		v.free()
	print("crash_styles_test: ", "FAIL (%d)" % fails if fails > 0 else "OK")
	quit(1 if fails > 0 else 0)
