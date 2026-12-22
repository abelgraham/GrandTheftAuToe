class_name CarBody
extends RefCounted
## Lofted car bodies: a cross-section ring is swept along the car (-Z is the nose). Wheel arches are cut
## by lifting the ring's lower edge around each axle, the sides have tumblehome and flared arches, and
## nose / tail are rounded. The skin is split into a few panels (Hood, Trunk, Fender*, Door*, Quarter*,
## NoseCap, TailCap), each with its origin at its own centre, so CrashFx can dent them one by one.
## Paint stripes, seams, dirt and police doors are "ribbons" that follow the surface and are extra
## surfaces of the panel they lie on. Meshes are cached per key, so a fleet shares geometry.

static var _cache := {}

const WHEEL_Y := 0.34
## ring half: 0 floor centre, 1-2 wheel well, 3 lower edge ... 7 shoulder edge, 8-10 deck to centre
const SIDE_FROM := 3
const DECK_FROM := 7
const LAST := 10


static func spec(style: String) -> Dictionary:
	var d := {
		"deck": [[-2.29, 0.82], [-2.14, 0.89], [-1.6, 0.93], [-1.0, 0.94], [1.6, 0.94], [2.05, 0.95], [2.29, 0.89]],
		"width": [[-2.29, 0.89], [-2.2, 0.925], [-2.0, 0.94], [-1.4, 0.945], [0.0, 0.95], [1.5, 0.945], [2.1, 0.94], [2.29, 0.9]],
		"floor": 0.27, "wheels": [-1.4, 1.5], "R": 0.40, "flare": [0.03, 0.03], "well": 0.68,
		"fz0": -0.97, "rz0": 1.72, "d0": -0.92, "d1": 1.05, "crown": 0.022, "bed": [],
	}
	match style:
		"buick":
			d.merge({"deck": [[-2.29, 0.9], [-2.16, 0.95], [-1.2, 0.965], [1.7, 0.965], [2.12, 0.955], [2.29, 0.9]],
				"width": [[-2.29, 0.91], [-2.22, 0.935], [-2.05, 0.945], [0.0, 0.955], [2.1, 0.945], [2.29, 0.91]],
				"crown": 0.03, "rz0": 1.64, "fz0": -1.0, "d0": -0.95, "d1": 1.1}, true)
		"cutlass":
			d.merge({"deck": [[-2.29, 0.77], [-2.12, 0.83], [-1.6, 0.9], [-1.0, 0.945], [1.6, 0.95], [2.1, 0.98], [2.29, 0.91]],
				"flare": [0.03, 0.045], "rz0": 2.0, "fz0": -1.05, "d0": -0.95, "d1": 0.95, "crown": 0.05}, true)
		"wagon":
			d.merge({"rz0": 2.2, "d1": 1.2}, true)
		"pickup", "plow":
			d.merge({"deck": [[-2.29, 0.9], [-2.16, 0.98], [-1.7, 1.005], [-1.05, 1.0], [-0.9, 0.93], [2.29, 0.93]],
				"floor": 0.32, "flare": [0.045, 0.045], "rz0": 1.0, "fz0": -1.0, "d0": -0.95, "d1": 0.98, "crown": 0.04,
				"bed": [1.1, 2.24, 1.17]}, true)
		"gt":
			d.merge({"deck": [[-2.3, 0.54], [-2.18, 0.625], [-1.5, 0.69], [-0.6, 0.75], [0.8, 0.76], [1.5, 0.8], [1.95, 0.81], [2.27, 0.76]],
				"width": [[-2.3, 0.8], [-2.2, 0.89], [-1.9, 0.955], [-1.4, 0.97], [-0.4, 0.92], [0.5, 0.93], [1.4, 0.98], [2.1, 0.965], [2.27, 0.9]],
				"floor": 0.26, "wheels": [-1.38, 1.38], "R": 0.42, "flare": [0.035, 0.05], "well": 0.66,
				"fz0": -0.6, "rz0": 1.5, "d0": -0.6, "d1": 0.75, "crown": 0.02}, true)
		"muscle":
			d.merge({"deck": [[-2.29, 0.82], [-2.12, 0.9], [-1.4, 0.945], [-0.6, 0.95], [1.5, 0.95], [2.1, 0.985], [2.29, 0.97]],
				"floor": 0.32, "flare": [0.035, 0.06], "fz0": -0.62, "rz0": 2.0, "d0": -0.6, "d1": 1.0, "crown": 0.04}, true)
	return d


## Catmull-Rom style smooth interpolation through [z, value] keys.
static func curve(keys: Array, z: float) -> float:
	var n := keys.size()
	if z <= keys[0][0]:
		return keys[0][1]
	for i in n - 1:
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if z <= b[0]:
			var t: float = (z - a[0]) / (b[0] - a[0])
			return lerpf(a[1], b[1], lerpf(t, t * t * (3.0 - 2.0 * t), 0.5))
	return keys[n - 1][1]


static func _lower(s: Dictionary, z: float) -> float:
	var y: float = s["floor"]
	var r: float = s["R"]
	for wz: float in s["wheels"]:
		var dz := absf(z - wz)
		if dz < r:
			y = maxf(y, WHEEL_Y + sqrt(r * r - dz * dz))
	return y


static func _flare(s: Dictionary, z: float) -> float:
	var out := 0.0
	for i in 2:
		var dz := absf(z - float(s["wheels"][i]))
		var t := clampf((dz - float(s["R"]) - 0.02) / 0.2, 0.0, 1.0)
		out = maxf(out, float(s["flare"][i]) * (1.0 - t * t * (3.0 - 2.0 * t)))
	return out


## The right half (+X) of the cross-section at z, from the floor centre up to the deck centre.
static func half(s: Dictionary, z: float) -> Array:
	var w := curve(s["width"], z)
	var fl := _flare(s, z)
	var floor_y: float = s["floor"]
	var yb := _lower(s, z)
	var yd := curve(s["deck"], z)
	var cr: float = s["crown"]
	if z > float(s["fz0"]) and z < float(s["rz0"]):
		cr = 0.0
	var xin := minf(float(s["well"]), w - 0.14)
	var ym := maxf(lerpf(floor_y, yd, 0.5), yb + 0.06)
	var ys := maxf(yd - 0.085, ym + 0.05)
	var ye := maxf(yd - 0.022, ys + 0.03)
	var y8 := maxf(yd + cr * 0.3, ye + 0.012 if ye > yd - 0.02 else ye)
	var out := [
		Vector2(0, floor_y), Vector2(xin, floor_y), Vector2(xin, yb),
		Vector2(w - 0.035 + fl, yb), Vector2(w - 0.004 + fl, yb + 0.05), Vector2(w + fl, ym),
		Vector2(w + fl * 0.35, ys), Vector2(w - 0.028 + fl * 0.1, ye),
		Vector2(w - 0.095, y8), Vector2(w * 0.5, maxf(yd + cr * 0.8, y8 - 0.05)), Vector2(0, yd + cr),
	]
	var bed: Array = s["bed"]
	if not bed.is_empty() and z > bed[0] - 0.001 and z < bed[1] + 0.001:
		out[7] = Vector2(w - 0.04, bed[2])
		out[8] = Vector2(w - 0.13, bed[2])
		out[9] = Vector2(w - 0.145, yd)
		out[10] = Vector2(0, yd)
	return out


static func stations(s: Dictionary) -> Array:
	var z0: float = s["deck"][0][0]
	var z1: float = s["deck"][-1][0]
	var zs := [z0, z0 + 0.04, z0 + 0.1, z1 - 0.1, z1 - 0.04, z1, s["fz0"], s["rz0"], s["d0"], s["d1"]]
	var r: float = s["R"]
	for wz: float in s["wheels"]:
		for a in 7:
			zs.append(wz + cos(PI * a / 6.0) * (r - 0.001))
		zs.append_array([wz - r - 0.03, wz + r + 0.03, wz - r - 0.21, wz + r + 0.21])
	if not (s["bed"] as Array).is_empty():
		var b: Array = s["bed"]
		zs.append_array([b[0] - 0.02, b[0], b[1], b[1] + 0.02])
	var z := z0 + 0.22
	while z < z1 - 0.18:
		zs.append(z)
		z += 0.34
	zs.sort()
	var out := []
	for v: float in zs:
		if v >= z0 and v <= z1 and (out.is_empty() or v - out[-1] > 0.012):
			out.append(v)
	return out


## Outer side of the body at height y.
static func side_x(s: Dictionary, z: float, y: float) -> float:
	var h := half(s, z)
	for i in range(SIDE_FROM, DECK_FROM):
		if y <= h[i + 1].y:
			var t := clampf((y - h[i].y) / maxf(h[i + 1].y - h[i].y, 0.001), 0.0, 1.0)
			return lerpf(h[i].x, h[i + 1].x, t)
	return h[DECK_FROM].x


static func top_y(s: Dictionary, z: float, x: float) -> float:
	var h := half(s, z)
	x = absf(x)
	for i in range(LAST, DECK_FROM, -1):
		if x <= h[i - 1].x:
			var t := clampf((x - h[i].x) / maxf(h[i - 1].x - h[i].x, 0.001), 0.0, 1.0)
			return lerpf(h[i].y, h[i - 1].y, t)
	return h[DECK_FROM].y


# ------------------------------------------------------------------ mesh building
## Collects triangles per material in car space, then emits one MeshInstance3D centred on its own bounds.
class Loft:
	var mats: Array = []
	var tris: Array = []   # per material: [PackedVector3Array verts, PackedVector3Array normals]

	func _slot(mat: Material) -> int:
		var i := mats.find(mat)
		if i < 0:
			mats.append(mat)
			tris.append([PackedVector3Array(), PackedVector3Array()])
			i = mats.size() - 1
		return i

	## Winding is chosen from the intended normals, so callers never care about vertex order.
	func tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		var g := (b - a).cross(c - a)
		if g.length_squared() < 1e-10:
			return
		if g.dot(na + nb + nc) > 0.0:
			var t := b
			b = c
			c = t
			var tn := nb
			nb = nc
			nc = tn
		var i := _slot(mat)
		tris[i][0].append_array([a, b, c])
		tris[i][1].append_array([na, nb, nc])

	func quad(mat: Material, p: Array, n: Array) -> void:
		tri(mat, p[0], p[1], p[2], n[0], n[1], n[2])
		tri(mat, p[0], p[2], p[3], n[0], n[2], n[3])

	func is_empty() -> bool:
		return mats.is_empty()

	## -> [ArrayMesh, origin]
	func commit(min_y := -INF) -> Array:
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for t: Array in tris:
			for v: Vector3 in t[0]:
				lo = lo.min(v)
				hi = hi.max(v)
		var c := (lo + hi) * 0.5
		c.y = maxf(c.y, min_y)
		var mesh := ArrayMesh.new()
		for i in mats.size():
			var verts := PackedVector3Array()
			var uvs := PackedVector2Array()
			for v: Vector3 in tris[i][0]:
				verts.append(v - c)
				uvs.append(Vector2(v.z + v.x * 0.5, v.y + v.x * 0.5))
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = verts
			a[Mesh.ARRAY_NORMAL] = tris[i][1]
			a[Mesh.ARRAY_TEX_UV] = uvs
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			mesh.surface_set_material(i, mats[i])
		return [mesh, c]


static func put(root: Node3D, nm: String, built: Array, override: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = built[0]
	mi.position = built[1]
	mi.material_override = override
	root.add_child(mi)
	return mi


## Smooth normal of a station grid at (i, j) for the segment j0..j0+1; sharp corners (> ~55 deg) stay sharp.
static func grid_normal(g: Array, i: int, j: int, j0: int, lo: int, hi: int) -> Vector3:
	var n: int = g.size()
	var own: Vector3 = (g[i][j0 + 1] - g[i][j0]).normalized()
	var other_j := j0 - 1 if j == j0 else j0 + 1
	var tr := own
	if other_j >= lo and other_j < hi:
		var o: Vector3 = (g[i][other_j + 1] - g[i][other_j]).normalized()
		if own == Vector3.ZERO:
			tr = o
		elif o != Vector3.ZERO and own.dot(o) > 0.84:
			tr = (own + o).normalized()
	var tz: Vector3 = g[mini(i + 1, n - 1)][j] - g[maxi(i - 1, 0)][j]
	var nn := tr.cross(tz)
	if nn.length_squared() < 1e-10:
		nn = Vector3(g[i][j].x, 0.3, 0)
	return nn.normalized()


## Closed ring of 2*LAST points at z (0 = floor centre, LAST = deck centre, then mirrored back down).
static func _ring(s: Dictionary, z: float) -> Array:
	var h := half(s, z)
	var out := []
	for p: Vector2 in h:
		out.append(Vector3(p.x, p.y, z))
	for i in range(LAST - 1, 0, -1):
		out.append(Vector3(-h[i].x, h[i].y, z))
	out.append(out[0])
	return out


## Builds the panels. ribbons: {t:"side", z0,z1,y0,y1, off, mat, s:[-1,1]}, {t:"top", z0,z1,x0,x1, off, mat},
## {t:"arch", w, off, mat}.
static func body(root: Node3D, s: Dictionary, paint: Material, dark: Material, ribbons: Array, key: String) -> void:
	if not _cache.has(key):
		_cache[key] = _build(s, paint, dark, ribbons)
	for p: Array in _cache[key]:
		put(root, p[0], p[1])
	# dark engine bay, so a crumpled hood or a shoved wing never shows daylight through the car
	var top := curve(s["deck"], -1.5) - 0.17
	var bay := ShapeKit.rbox(1.22, top - 0.34, 1.0, 0.08, 1)
	var mi := put(root, "EngineBay", [bay, Vector3(0, (top + 0.34) * 0.5, -1.55)], dark)
	mi.set_meta("lofted", true)


static func _panel_at(s: Dictionary, z: float, x: float, top: bool) -> String:
	if top:
		return "Hood" if z < s["fz0"] else ("Trunk" if z > s["rz0"] else "Deck")
	var side := "L" if x < 0.0 else "R"
	return ("Fender" if z < s["d0"] else ("Quarter" if z > s["d1"] else "Door")) + side


static func _skin(panels: Dictionary, nm: String) -> Loft:
	if not panels.has(nm):
		panels[nm] = Loft.new()
	return panels[nm]


static func _build(s: Dictionary, paint: Material, dark: Material, ribbons: Array) -> Array:
	var panels := {}
	var zs := stations(s)
	var g := []
	for z: float in zs:
		g.append(_ring(s, z))
	var segs := LAST * 2
	for i in zs.size() - 1:
		var zm: float = (zs[i] + zs[i + 1]) * 0.5
		for j in segs:
			var hj := j if j < LAST else segs - 1 - j   # segment index on the half ring
			var p := [g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]]
			if hj < SIDE_FROM:
				var n: Vector3 = (g[i][j + 1] - g[i][j]).cross(g[i + 1][j] - g[i][j])
				if n.length_squared() < 1e-10:
					n = (g[i + 1][j + 1] - g[i + 1][j]).cross(g[i + 1][j + 1] - g[i][j + 1])
				n = n.normalized()
				_skin(panels, "Underside").quad(dark, p, [n, n, n, n])
				continue
			var lo := SIDE_FROM
			var hi := segs - SIDE_FROM
			var nn := [grid_normal(g, i, j, j, lo, hi), grid_normal(g, i + 1, j, j, lo, hi),
				grid_normal(g, i + 1, j + 1, j, lo, hi), grid_normal(g, i, j + 1, j, lo, hi)]
			var nm := _panel_at(s, zm, -1.0 if j >= LAST else 1.0, hj >= DECK_FROM)
			_skin(panels, nm).quad(paint, p, nn)
	# rounded nose and tail: two shrinking rings and a centre fan
	for end in [0, zs.size() - 1]:
		var dir := -1.0 if end == 0 else 1.0
		var ring: Array = g[end]
		var c := Vector3(0, (curve(s["deck"], zs[end]) + float(s["floor"])) * 0.5, zs[end])
		var rings := [ring]
		for f in [[0.975, 0.02], [0.93, 0.027]]:
			var r := []
			for p: Vector3 in ring:
				var q := c + (p - c) * float(f[0])
				q.z = zs[end] + dir * float(f[1])
				r.append(q)
			rings.append(r)
		var lean := [0.25, 0.75, 1.0]
		var skin := _skin(panels, "NoseCap" if end == 0 else "TailCap")
		var nor := func(p: Vector3, k: int) -> Vector3:
			var out := Vector3(p.x - c.x, (p.y - c.y) * 1.6, 0).normalized()
			return (out * (1.0 - lean[k]) + Vector3(0, 0, dir) * lean[k]).normalized()
		var fwd := Vector3(0, 0, dir)
		var tip := c + Vector3(0, 0, dir * 0.029)
		for j in segs:
			for k in 2:
				var a: Vector3 = rings[k][j]
				var b: Vector3 = rings[k][j + 1]
				var d: Vector3 = rings[k + 1][j]
				var e: Vector3 = rings[k + 1][j + 1]
				skin.quad(paint, [a, b, e, d], [nor.call(a, k), nor.call(b, k), nor.call(e, k + 1), nor.call(d, k + 1)])
			skin.tri(paint, rings[2][j], rings[2][j + 1], tip, fwd, fwd, fwd)
	for r: Dictionary in ribbons:
		_ribbon(panels, s, zs, r)
	var out := []
	for nm: String in panels:
		if not (panels[nm] as Loft).is_empty():
			# CrashFx treats low parts at the car ends as bumpers (they fall off): keep the skin caps above that
			out.append([nm, (panels[nm] as Loft).commit(0.66 if nm.ends_with("Cap") else -INF)])
	return out


## z samples of a ribbon: the body's own stations inside [z0, z1] so it lies flat on the skin.
static func _span(zs: Array, z0: float, z1: float) -> Array:
	var out := [z0]
	for z: float in zs:
		if z > z0 + 0.004 and z < z1 - 0.004:
			out.append(z)
	out.append(z1)
	return out


static func _ribbon(panels: Dictionary, s: Dictionary, zs: Array, r: Dictionary) -> void:
	var off: float = r["off"]
	var mat: Material = r["mat"]
	if r["t"] == "arch":
		var rad: float = s["R"]
		for wz: float in s["wheels"]:
			for sx in [-1.0, 1.0]:
				var pts := []
				for a in 9:
					var ang := PI * a / 8.0
					var row := []
					for rr in [rad - 0.004, rad + float(r["w"])]:
						var z: float = wz + cos(ang) * rr
						var y: float = WHEEL_Y + sin(ang) * rr
						var zi: float = wz + cos(ang) * (rad - 0.001)
						y = maxf(y, _lower(s, z))
						var x := side_x(s, z, y) if rr > rad else side_x(s, zi, maxf(y, _lower(s, zi)))
						row.append(Vector3(sx * (x + off), y, z))
					pts.append(row)
				for a in 8:
					var nm := _panel_at(s, (pts[a][0].z + pts[a + 1][0].z) * 0.5, sx, false)
					var n := Vector3(sx, 0.2, 0).normalized()
					_skin(panels, nm).quad(mat, [pts[a][0], pts[a + 1][0], pts[a + 1][1], pts[a][1]], [n, n, n, n])
		return
	var z := _span(zs, r["z0"], r["z1"])
	for i in z.size() - 1:
		var za: float = z[i]
		var zb: float = z[i + 1]
		var zm := (za + zb) * 0.5
		if r["t"] == "side":
			for sx in r.get("s", [-1, 1]):
				var nm := _panel_at(s, zm, sx, false)
				var rows := 1 if float(r["y1"]) - float(r["y0"]) < 0.1 else 3
				for k in rows:
					var p := []
					var n := []
					for c in [[za, k], [zb, k], [zb, k + 1], [za, k + 1]]:
						var lowest := _lower(s, c[0]) + 0.004
						var y0 := maxf(r["y0"], lowest)
						var y1 := maxf(r["y1"], y0)
						var y := lerpf(y0, y1, float(c[1]) / rows)
						p.append(Vector3(sx * (side_x(s, c[0], y) + off), y, c[0]))
						var slope := (side_x(s, c[0], y + 0.03) - side_x(s, c[0], y - 0.03)) / 0.06
						n.append(Vector3(sx, -slope, 0).normalized())
					_skin(panels, nm).quad(mat, p, n)
		else:
			var nm := _panel_at(s, zm, 1.0, true)
			var cols := 2 if absf(float(r["x1"]) - float(r["x0"])) < 0.3 else 4
			for k in cols:
				var p := []
				for c in [[za, k], [zb, k], [zb, k + 1], [za, k + 1]]:
					var x := lerpf(r["x0"], r["x1"], float(c[1]) / cols)
					p.append(Vector3(x, top_y(s, c[0], x) + off, c[0]))
				var n: Vector3 = (p[1] - p[0]).cross(p[3] - p[0]).normalized()
				if n.y < 0.0:
					n = -n
				_skin(panels, nm).quad(mat, p, [n, n, n, n])


## A rounded bumper bar that wraps back around the corners. dir: -1 front, +1 rear.
static func bumper(root: Node3D, z: float, dir: float, y: float, h: float, depth: float, half_w: float, mat: Material, nm: String) -> void:
	var key := "bmp%.2f,%.0f,%.2f,%.2f,%.2f,%.2f,%d" % [z, dir, y, h, depth, half_w, mat.get_instance_id()]
	if not _cache.has(key):
		var sk := Loft.new()
		var rings := []
		var norms := []
		for i in 11:
			var u := -1.0 + 2.0 * i / 10.0
			u = signf(u) * pow(absf(u), 0.6)
			var x := u * half_w
			var back := pow(absf(u), 5.0) * 0.14
			var k := 1.0 - pow(absf(u), 10.0) * 0.35
			var ring := []
			var nr := []
			for a in 9:
				var ang := TAU * a / 8.0
				var cy := signf(sin(ang)) * pow(absf(sin(ang)), 0.6)
				var cz := signf(cos(ang)) * pow(absf(cos(ang)), 0.6)
				ring.append(Vector3(x, y + cy * h * 0.5 * k, z - dir * back + dir * cz * depth * 0.5 * k))
				nr.append(Vector3(pow(absf(u), 4.0) * signf(u) * 0.7, sin(ang), dir * cos(ang)).normalized())
			rings.append(ring)
			norms.append(nr)
		for i in 10:
			for a in 8:
				sk.quad(mat, [rings[i][a], rings[i + 1][a], rings[i + 1][a + 1], rings[i][a + 1]],
					[norms[i][a], norms[i + 1][a], norms[i + 1][a + 1], norms[i][a + 1]])
		for i in [0, 10]:
			var n := Vector3(-1.0 if i == 0 else 1.0, 0, 0)
			var c := Vector3(rings[i][0].x, y, z - dir * 0.14)
			for a in 8:
				sk.tri(mat, rings[i][a], rings[i][a + 1], c, n, n, n)
		_cache[key] = sk.commit()
	put(root, nm, _cache[key])
