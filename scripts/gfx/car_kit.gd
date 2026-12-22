class_name CarKit
extends RefCounted
## Vehicle shaping helpers: lofted glass/pillar greenhouse, hub meshes with lugs, arch liners.
## Everything is cached (meshes by key) so every parked/traffic car shares geometry.

static var _cache := {}


## Flat polygon (convex, fan-triangulated, double-sided via cull-disabled materials).
static func poly(pts: Array, key: String) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
	st.set_normal(n)
	for i in range(1, pts.size() - 1):
		st.add_vertex(pts[0])
		st.add_vertex(pts[i])
		st.add_vertex(pts[i + 1])
	_cache[key] = st.commit()
	return _cache[key]


static func _inst(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(basis, pos)
	parent.add_child(mi)
	return mi


## Square-section bar between two points (pillars, rails).
static func strut(parent: Node3D, a: Vector3, b: Vector3, th: float, mat: Material) -> void:
	var d := b - a
	var len := d.length()
	var k := "s%.3f,%.3f" % [th, len]
	if not _cache.has(k):
		var bm := BoxMesh.new()
		bm.size = Vector3(th, th, len)
		_cache[k] = bm
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	_inst(parent, _cache[k], mat, (a + b) * 0.5, Basis.looking_at(d.normalized(), up))


## Lofted cabin: curved windscreen, side and rear glass, tumblehome, A/B/C pillars and a crowned roof.
## d keys: belt, roof (y), hb, hr (half widths at belt / roof), fz0, fz1 (screen base / top z),
## rz1, rz0 (rear glass top / base z), bz (B pillar z, or a second one in bz2), cwide (extra C pillar),
## snow [z0, z1] (patch on the roof). Each window is its own mesh so CrashFx can crack it.
static func greenhouse(root: Node3D, m: Dictionary, d: Dictionary) -> void:
	var glass: Material = m["glass2"]
	var pil: Material = m.get("pillar", m["body"])
	var roofm: Material = m.get("roofmat", m["body"])
	var key := "gh%s|%d|%d|%d" % [str(d), pil.get_instance_id(), roofm.get_instance_id(), m["body"].get_instance_id()]
	if not _cache.has(key):
		_cache[key] = _greenhouse(d, pil, roofm, m["dark"], m.get("snow"))
	for part: Array in _cache[key]:
		CarBody.put(root, part[0], part[1], glass if String(part[0]).begins_with("Glass") else null)
	# two wiper blades lying on the windscreen
	for x: float in [-0.62, 0.08]:
		strut(root, _screen(d, x, 0.05), _screen(d, x + 0.46, 0.2), 0.016, m["dark"])


## A point just above the windscreen, t = 0 at its base and 1 at the roof.
static func _screen(d: Dictionary, x: float, t: float) -> Vector3:
	var side := 1.0 - pow(x / float(d["hb"]), 2.0)
	var y := float(d["belt"]) + (float(d["roof"]) - float(d["belt"])) * (1.0 - pow(1.0 - t, 1.35)) + 0.05 * side + 0.012
	return Vector3(x, y, lerpf(d["fz0"], d["fz1"], t) - 0.09 * (1.0 - t * 0.6) * side)


static func _greenhouse(d: Dictionary, pil: Material, roofm: Material, liner: Material, snow: Material) -> Array:
	var belt: float = d["belt"]
	var ry: float = d["roof"]
	var hb: float = d["hb"]
	var hr: float = d["hr"]
	var fz0: float = d["fz0"]
	var fz1: float = d["fz1"]
	var rz1: float = d["rz1"]
	var rz0: float = d["rz0"]
	var zs := []
	for i in 6:
		zs.append(lerpf(fz0, fz1, i / 5.0))
		zs.append(lerpf(rz1, rz0, i / 5.0))
	for i in range(1, 4):
		zs.append(lerpf(fz1, rz1, i / 4.0))
	var pillars := []
	for k in ["bz", "bz2"]:
		var bz: float = d.get(k, INF)
		if bz < 100.0:
			pillars.append(bz)
			zs.append_array([bz - 0.062, bz + 0.062])
	var cfrom: float = rz1 - 0.17 - float(d.get("cwide", 0.0)) * 8.0
	cfrom = minf(cfrom, lerpf(rz1, rz0, 0.2))
	zs.append(cfrom)
	zs.sort()
	var z := []
	for v: float in zs:
		if z.is_empty() or v - z[-1] > 0.008:
			z.append(v)
	var g := []
	for zz: float in z:
		var h := 1.0
		var bow := 0.0
		if zz < fz1:
			var t := clampf((zz - fz0) / (fz1 - fz0), 0.0, 1.0)
			h = 1.0 - pow(1.0 - t, 1.35)
			bow = -0.09 * (1.0 - t * 0.6)
		elif zz > rz1:
			var t := clampf((rz0 - zz) / maxf(rz0 - rz1, 0.001), 0.0, 1.0)
			h = 1.0 - pow(1.0 - t, 1.35)
			bow = 0.07 * (1.0 - t * 0.6) * clampf((rz0 - rz1) * 3.0, 0.2, 1.0)
		var rise := (ry - belt) * h
		var xr := lerpf(hb, hr, h)
		var mid := lerpf(hb, (hb + hr) * 0.5 + 0.03, h)
		var half := [
			Vector2(hb, belt), Vector2(mid, belt + rise * 0.55), Vector2(xr, belt + maxf(rise - 0.075, 0.0)),
			Vector2(xr - 0.095, belt + rise), Vector2(xr * 0.55, belt + rise + 0.036), Vector2(0, belt + rise + 0.05),
		]
		var ring := []
		for i in 6:
			var p: Vector2 = half[i]
			ring.append(Vector3(p.x, p.y, zz + bow * (1.0 - pow(p.x / hb, 2.0))))
		for i in range(4, -1, -1):
			var q: Vector3 = ring[i]
			ring.append(Vector3(-q.x, q.y, q.z))
		g.append(ring)
	var parts := {"Cabin": CarBody.Loft.new(), "GlassFront": CarBody.Loft.new(), "GlassRear": CarBody.Loft.new(),
		"GlassL": CarBody.Loft.new(), "GlassR": CarBody.Loft.new()}
	var cab: CarBody.Loft = parts["Cabin"]
	for i in z.size() - 1:
		var zm: float = (z[i] + z[i + 1]) * 0.5
		for j in 10:
			var hj := j if j < 5 else 9 - j
			var p := [g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]]
			var n := [CarBody.grid_normal(g, i, j, j, 0, 10), CarBody.grid_normal(g, i + 1, j, j, 0, 10),
				CarBody.grid_normal(g, i + 1, j + 1, j, 0, 10), CarBody.grid_normal(g, i, j + 1, j, 0, 10)]
			var glassy := ""
			if hj < 2:
				var post := zm > cfrom
				for bz: float in pillars:
					post = post or absf(zm - bz) < 0.062
				if not post:
					glassy = "GlassR" if j < 5 else "GlassL"
			elif hj >= 3:
				if zm < fz1:
					glassy = "GlassFront"
				elif zm > rz1:
					glassy = "GlassRear"
			if glassy != "":
				(parts[glassy] as CarBody.Loft).quad(null, p, n)
				continue
			var mat := roofm if hj >= 3 else pil
			cab.quad(mat, p, n)
			# headliner: the same patch facing inwards
			var q := []
			var qn := []
			for k in 4:
				q.append(p[k] - n[k] * 0.012)
				qn.append(-n[k])
			cab.quad(liner, q, qn)
			if snow != null and hj >= 4 and d.has("snow") and zm > d["snow"][0] and zm < d["snow"][1]:
				var u := []
				for k in 4:
					u.append(p[k] + Vector3(0, 0.014, 0))
				cab.quad(snow, u, n)
	var out := []
	for nm: String in parts:
		var sk: CarBody.Loft = parts[nm]
		if not sk.is_empty():
			out.append([nm, sk.commit()])
	return out


## Hub mesh (axle along +X, outward face at x=0): disc + dome + lug nuts, one cached mesh.
static func hub(radius: float, lugs: int, key: String) -> ArrayMesh:
	var k := "hub%s%.2f%d" % [key, radius, lugs]
	if _cache.has(k):
		return _cache[k]
	var st := SurfaceTool.new()
	var rot := Basis(Vector3(0, 0, 1), PI / 2.0)
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.03
	disc.radial_segments = 14
	disc.rings = 1
	st.append_from(disc, 0, Transform3D(rot, Vector3.ZERO))
	var dome := CylinderMesh.new()
	dome.top_radius = radius * 0.32
	dome.bottom_radius = radius * 0.5
	dome.height = 0.035
	dome.radial_segments = 10
	dome.rings = 1
	st.append_from(dome, 0, Transform3D(rot, Vector3(0.025, 0, 0)))
	var nut := CylinderMesh.new()
	nut.top_radius = 0.022
	nut.bottom_radius = 0.022
	nut.height = 0.03
	nut.radial_segments = 5
	nut.rings = 1
	for i in lugs:
		var a := TAU * i / lugs
		st.append_from(nut, 0, Transform3D(rot, Vector3(0.03, cos(a) * radius * 0.72, sin(a) * radius * 0.72)))
	_cache[k] = st.commit()
	return _cache[k]

