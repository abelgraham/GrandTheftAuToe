extends SceneTree
## Headless analytic z-fight audit: world-space oriented faces of Box/Plane/Quad/Cylinder-cap meshes; flags pairs of
## same-facing parallel faces within 3 mm of one plane that overlap in area. Exit 1 if real offenders exceed MAX_ALLOWED.
const TOL := 0.003
const MAX_ALLOWED := 60   # regression gate (27 after ZFix)
var faces: Array = []   # [c, n, u(axis*half), v(axis*half), node, matkey, visible_color_key]


func _initialize() -> void:
	_run.call_deferred()


func _matkey(mi: MeshInstance3D) -> Variant:
	var m: Material = mi.material_override
	if m == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		m = mi.mesh.surface_get_material(0)
	if m == null:
		return "none"
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.albedo_color.a < 0.99:
			return null   # transparent overlay: excluded
		return "%s|%s|%s" % [b.albedo_color.to_html(true), b.albedo_texture != null, b.emission_enabled]
	return str(m.get_instance_id())


func _add_face(c: Vector3, n: Vector3, u: Vector3, v: Vector3, node: Node, key: String) -> void:
	if n.y < -0.99 and c.y < 0.03:
		return   # buried bottom faces are never visible
	faces.append([c, n.normalized(), u, v, node, key])


func _collect(mi: MeshInstance3D) -> void:
	if not mi.is_visible_in_tree() or mi.mesh == null:
		return
	if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return
	var key = _matkey(mi)
	if key == null:
		return
	var t := mi.global_transform
	var b := t.basis
	if mi.mesh is BoxMesh:
		var s: Vector3 = (mi.mesh as BoxMesh).size * 0.5
		var ax := [b.x, b.y, b.z]
		var hs := [s.x, s.y, s.z]
		for i in 3:
			var j := (i + 1) % 3
			var k := (i + 2) % 3
			for sg in [-1.0, 1.0]:
				var n: Vector3 = (ax[i] as Vector3).normalized() * sg
				_add_face(t.origin + (ax[i] as Vector3) * hs[i] * sg, n, (ax[j] as Vector3) * hs[j], (ax[k] as Vector3) * hs[k], mi, key)
	elif mi.mesh is PlaneMesh:
		var pm := mi.mesh as PlaneMesh
		if pm.orientation == PlaneMesh.FACE_Y:
			_add_face(t * pm.center_offset, b.y, b.x * pm.size.x * 0.5, b.z * pm.size.y * 0.5, mi, key)
	elif mi.mesh is QuadMesh:
		var q := mi.mesh as QuadMesh
		_add_face(t * q.center_offset, b.z, b.x * q.size.x * 0.5, b.y * q.size.y * 0.5, mi, key)
	elif mi.mesh is CylinderMesh:
		var cy := mi.mesh as CylinderMesh
		for sg in [-1.0, 1.0]:
			var r: float = (cy.top_radius if sg > 0 else cy.bottom_radius) * 0.7
			if r > 0.0:
				_add_face(t.origin + b.y * cy.height * 0.5 * sg, b.y * sg, b.x * r, b.z * r, mi, key)


func _overlap(a: Array, c: Array) -> bool:
	# SAT of two coplanar rectangles in plane; shrink 1 mm
	var d: Vector3 = c[0] - a[0]
	var axes := [(a[2] as Vector3).normalized(), (a[3] as Vector3).normalized(), (c[2] as Vector3).normalized(), (c[3] as Vector3).normalized()]
	for ax: Vector3 in axes:
		var ra := absf(ax.dot(a[2])) + absf(ax.dot(a[3]))
		var rc := absf(ax.dot(c[2])) + absf(ax.dot(c[3]))
		if absf(ax.dot(d)) >= ra + rc - 0.002:
			return false
	return true


func _d(f: Array) -> String:
	var nd: Node = f[4]
	return "%s/%s[%s %s]" % [nd.get_parent().name, nd.name, (f[2] as Vector3).length() * 2.0, (f[3] as Vector3).length() * 2.0]


func _area(f: Array) -> float:
	return 4.0 * (f[2] as Vector3).length() * (f[3] as Vector3).length()


func _check_pair(a: Array, c: Array, out: Array) -> void:
	if a[4] == c[4]:
		return
	if (a[1] as Vector3).dot(c[1]) < 0.9999:
		return
	if absf((a[1] as Vector3).dot((c[0] as Vector3) - (a[0] as Vector3))) > TOL:
		return
	if minf(_area(a), _area(c)) < 0.02:
		return   # sub-2dm2 slivers (edges of thin slabs) are not visible flicker
	if not _overlap(a, c):
		return
	out.append([a, c])


func _audit(label: String) -> int:
	var grid := {}
	for i in faces.size():
		var f: Array = faces[i]
		var n: Vector3 = f[1]
		var dq := floori((n.dot(f[0]) as float) / TOL)
		var nk := Vector3i(roundi(n.x * 100.0), roundi(n.y * 100.0), roundi(n.z * 100.0))
		var key := [nk, dq]
		if not grid.has(key):
			grid[key] = []
		grid[key].append(i)
	var hits: Array = []
	for key: Array in grid:
		var lists: Array = [grid[key]]
		var nb := [key[0], int(key[1]) + 1]
		if grid.has(nb):
			lists.append(grid[nb])
		var la: Array = lists[0]
		for ai in la.size():
			for bi in range(ai + 1, la.size()):
				_check_pair(faces[la[ai]], faces[la[bi]], hits)
			if lists.size() > 1:
				for bj: int in lists[1]:
					_check_pair(faces[la[ai]], faces[bj], hits)
	var real: Array = []
	var benign := 0
	for h in hits:
		if h[0][5] == h[1][5]:
			benign += 1
		else:
			real.append(h)
	print("[%s] faces=%d coplanar-overlap pairs=%d  (same-material benign=%d)  REAL=%d" % [label, faces.size(), hits.size(), benign, real.size()])
	real.sort_custom(func(x, y): return str((x[0][4] as Node).get_path()) < str((y[0][4] as Node).get_path()))
	var shown := 0
	var kinds := {}
	for h in real:
		var pa: Node = h[0][4]
		var pb: Node = h[1][4]
		var kk := "%s <> %s y=%.2f n=%s" % [pa.get_parent().name.rstrip("0123456789@"), pb.get_parent().name.rstrip("0123456789@"), snappedf((h[0][0] as Vector3).y, 0.05), (h[0][1] as Vector3).snapped(Vector3.ONE * 0.5)]
		kinds[kk] = int(kinds.get(kk, 0)) + 1
		if shown < 400 and absf((h[0][1] as Vector3).y) > 0.9:
			shown += 1
			print("  Z ", _d(h[0]), " | ", _d(h[1]), " @ ", (h[0][0] as Vector3).snapped(Vector3.ONE * 0.01), " n=", (h[0][1] as Vector3).snapped(Vector3.ONE * 0.1))
	var ks := kinds.keys()
	ks.sort_custom(func(x, y): return kinds[x] > kinds[y])
	for k in ks.slice(0, 15):
		print("   kind ", k, " x", kinds[k])
	return real.size()


func _run() -> void:
	var w := WorldBuilder.new()
	root.add_child(w)
	w.build(false)
	var total := 0
	for mi: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
		_collect(mi)
	total += _audit("world")
	faces.clear()
	var holder := Node3D.new()
	root.add_child(holder)
	var x := 0.0
	for style in VehicleBuilder.STYLES:
		var car: Node3D = VehicleBuilder.build(style, Color(0.3, 0.3, 0.5))
		car.name = "car_" + style
		holder.add_child(car)
		car.position = Vector3(x, 0, 0)
		x += 12.0
	for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		_collect(mi)
	total += _audit("vehicles")
	print("zfight_audit_test: REAL total=", total, " ", "OK" if total <= MAX_ALLOWED else "FAILED")
	quit(0 if total <= MAX_ALLOWED else 1)
