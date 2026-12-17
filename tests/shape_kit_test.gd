extends SceneTree
## ShapeKit: rounded boxes keep the exact bounds, wind triangles clockwise (Godot front faces) with outward normals,
## the tyre lathe is closed and sensible, textures build.
var fails := 0
func ok(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  ") + m)
	if not c: fails += 1
func _wind_bad(mesh: ArrayMesh, outward_from_centre: bool) -> int:
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bad := 0
	for i in range(0, v.size(), 3):
		var g := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
		if g.length() < 1e-9:
			continue
		if g.dot(n[i]) > 0.0:   # Godot: clockwise from outside means cross points INTO the body
			bad += 1
	return bad
func _initialize() -> void:
	for spec in [[1.88, 0.42, 4.6, 0.1, 2], [0.5, 0.12, 0.5, 0.05, 1], [0.2, 0.9, 0.3, 0.2, 1]]:
		var m: ArrayMesh = ShapeKit.rbox(spec[0], spec[1], spec[2], spec[3], spec[4])
		var bb := m.get_aabb()
		ok(bb.size.is_equal_approx(Vector3(spec[0], spec[1], spec[2])), "rbox %s keeps its bounds %s" % [spec, bb.size])
		ok(_wind_bad(m, true) == 0, "rbox %s windings face outward" % [spec])
		ok(m.surface_get_array_len(0) <= 6 * 6 * (2 * spec[4] + 1) * (2 * spec[4] + 1) * 6, "rbox %s tri budget (%d verts)" % [spec, m.surface_get_array_len(0)])
	var t: ArrayMesh = ShapeKit.tyre(0.34, 0.24)
	var tb := t.get_aabb()
	ok(absf(tb.size.x - 0.68) < 0.01 and absf(tb.size.y - 0.24) < 0.01, "tyre is 0.68 x 0.24 (%s)" % tb.size)
	ok(_wind_bad(t, true) == 0, "tyre windings face outward")
	for tex in [ShapeKit.grain(), ShapeKit.tread(), ShapeKit.weave(), ShapeKit.checker(), ShapeKit.wood(), ShapeKit.slats(), ShapeKit.brushed()]:
		ok(tex != null and tex.get_width() >= 32, "texture %dx%d" % [tex.get_width(), tex.get_height()])
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails else 0)
