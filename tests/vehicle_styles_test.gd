extends SceneTree
## Every body style keeps the shared footprint, seat/roof clearance and node contract, stays cheap,
## and has its own silhouette. Also checks that story and multiplayer pick the same styles.
##   godot --headless --path . -s tests/vehicle_styles_test.gd
var fails := 0


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _meshes(n: Node) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false)


func _aabb(m: MeshInstance3D, root: Node3D) -> AABB:
	return (root.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()


## Roof-line height sampled along the length, from the actual triangles (raked glass included).
func _profile(root: Node3D) -> Array:
	var top := []
	top.resize(12)
	top.fill(0.0)
	for m in _meshes(root):
		var mesh: Mesh = (m as MeshInstance3D).mesh
		if mesh is TorusMesh or mesh == null:
			continue
		var xf: Transform3D = root.global_transform.affine_inverse() * m.global_transform
		var f: PackedVector3Array = mesh.get_faces()
		for t in range(0, f.size() - 2, 3):
			for u in 7:
				for v in 7 - u:
					var pt: Vector3 = xf * (f[t] * (1.0 - (u + v) / 6.0) + f[t + 1] * (u / 6.0) + f[t + 2] * (v / 6.0))
					if pt.y > 1.65:
						continue  # antenna, light bar, rack bars are not the body line
					var bin := int((pt.z + 2.4) / 0.4)
					if bin >= 0 and bin < 12:
						top[bin] = maxf(top[bin], pt.y)
	return top


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var profiles := {}
	for style in VehicleBuilder.STYLES:
		var car: Node3D = VehicleBuilder.build(style, Color(0.3, 0.3, 0.5))
		holder.add_child(car)
		var meshes := _meshes(car)
		var bounds := AABB()
		var first := true
		for m in meshes:
			var b := _aabb(m, car)
			if m is MeshInstance3D and b.size.length() > 0.0:
				bounds = b if first else bounds.merge(b)
				first = false
		check(bounds.size.x <= 2.25 and bounds.size.z <= (5.4 if style == "plow" else 5.0) and bounds.end.y <= 1.85 and bounds.position.y >= -0.02,
			"%s fits the shared footprint %s" % [style, bounds.size.snapped(Vector3.ONE * 0.01)])
		var budget := 120 if SupercarKit.is_super(style) else 150
		check(meshes.size() <= budget, "%s mesh count %d (web budget %d)" % [style, meshes.size(), budget])
		if SupercarKit.is_super(style):
			var lod: Node3D = VehicleBuilder.build(style, Color(0.3, 0.3, 0.5), false, false)
			var lod_n := _meshes(lod).size()
			check(lod_n <= meshes.size() - 12, "%s ambient LOD is lighter: %d vs %d meshes" % [style, lod_n, meshes.size()])
			lod.free()
			for nm in ["HeadLamp", "TailLamp", "ReverseLamp", "Spoiler", "SteerPivot", "Wheel"]:
				check(car.find_child(nm + "*", true, false) != null, "%s has %s" % [style, nm])
			check(car.find_children("SteerPivot*", "Node3D", true, false).size() == 2 and car.find_children("Wheel", "Node3D", true, false).size() == 4, "%s: 2 steering pivots, 4 wheels (%d/%d)" % [style, car.find_children("SteerPivot*", "Node3D", true, false).size(), car.find_children("Wheel", "Node3D", true, false).size()])
			var lamp: MeshInstance3D = car.find_child("HeadLamp*", true, false)
			var other: Node3D = VehicleBuilder.build(style, Color(0.3, 0.3, 0.5))
			check(lamp != null and lamp.material_override is StandardMaterial3D and lamp.material_override.emission_enabled and lamp.material_override != (other.find_child("HeadLamp*", true, false) as MeshInstance3D).material_override, "%s lamp materials are per car (switchable)" % style)
			other.free()
		var tyres := 0
		for m in meshes:
			if (m as MeshInstance3D).mesh is CylinderMesh and absf(((m as MeshInstance3D).mesh as CylinderMesh).top_radius - 0.34) < 0.001:
				tyres += 1
		check(tyres == 4, "%s has four tyres" % style)
		for n in ["SteeringWheel", "RadioDisplay", "RadioLabel"]:
			check(car.find_child(n, true, false) != null, "%s keeps %s" % [style, n])
		# nothing solid hangs lower than 1.43 over either seat above the head line
		var low := 9.0
		for m in meshes:
			var b := _aabb(m, car)
			for seat in [Vector2(-0.45, 0.25), Vector2(0.45, 0.2)]:
				if b.position.x <= seat.x and seat.x <= b.end.x and b.position.z <= seat.y and seat.y <= b.end.z and b.position.y > 1.2:
					low = minf(low, b.position.y)
		var sit := float(Vehicle.STYLE_PARAMS.get(style, {}).get("seat_y", 0.52))   # a lower seat lowers the head line too
		check(low >= 1.43 - (0.52 - sit), "%s roof underside over the seats is %.2f (heads reach %.2f)" % [style, low, 1.37 - (0.52 - sit)])
		profiles[style] = _profile(car)
		print("  profile ", style, " ", profiles[style].map(func(v): return snappedf(v, 0.01)))
		holder.remove_child(car)
		car.free()
	var names: Array = profiles.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var diff := 0.0
			for k in 12:
				diff += absf(float(profiles[names[i]][k]) - float(profiles[names[j]][k]))
			check(diff > 0.35, "%s and %s have different side silhouettes (%.2f)" % [names[i], names[j], diff])
	var police: Node3D = VehicleBuilder.build_sedan(Color(0.08, 0.08, 0.1), true)
	check(police.find_child("LightRed", true, false) != null and police.find_child("LightBlue", true, false) != null, "police kit keeps LightRed/LightBlue")
	police.free()
	# story and multiplayer agree: same slot -> same style, deterministic
	check(VehicleBuilder.style_for_slot(1) == VehicleBuilder.style_for_slot(1 + VehicleBuilder.FREE_ROAM_STYLES.size()), "free-roam slot styles repeat deterministically")
	var seen := {}
	for slot in 8:
		seen[VehicleBuilder.style_for_slot(slot)] = true
	check(seen.size() == 4, "free roam cars use all four body styles (supercars stay out of the shared online area)")
	check(not SupercarKit.is_super(VehicleBuilder.style_for_slot(0)) and VehicleBuilder.STYLES.has("gt") and VehicleBuilder.STYLES.has("muscle"), "gt and muscle are registered styles")
	var game_src := FileAccess.get_file_as_string("res://scripts/game.gd")
	check("\"Corey's Buick\", true, false, \"buick\"" in game_src and "\"cutlass\"" in game_src and "\"wagon\"" in game_src, "story fleet maps Buick, Cutlass and Wagon to their own styles")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
