class_name PugMesh
extends RefCounted
## Smooth lofted meshes with baked vertex-colour fur shading, used by
## CharacterBuilder.build_oz(). Everything is built in the mesh's local space.

const FAWN := Color(.95, .73, .46)
const FAWN_DK := Color(.66, .5, .33)
const BELLY := Color(.94, .83, .67)
const MASK := Color(.09, .075, .07)
const EAR := Color(.17, .12, .09)


# ---------------------------------------------------------------- builders
## rings: Array of [t, c1, c2, r1, r2]. axis "z": x=c1+r1*cos, y=c2+r2*sin along z=t.
## axis "y": x=c1+r1*cos, z=c2+r2*sin along y=t.
static func loft(rings: Array, sides: int, col: Callable, axis := "z", uv_scale := 1.6) -> ArrayMesh:
	var rv: Array = []
	var cs: Array = []
	for r in rings:
		var ring := PackedVector3Array()
		for j in sides:
			var a := TAU * float(j) / float(sides)
			var u: float = float(r[1]) + float(r[3]) * cos(a)
			var w: float = float(r[2]) + float(r[4]) * sin(a)
			ring.append(Vector3(u, r[0], w) if axis == "y" else Vector3(u, w, r[0]))
		rv.append(ring)
		cs.append(Vector3(r[1], r[0], r[2]) if axis == "y" else Vector3(r[1], r[2], r[0]))
	return _skin(rv, cs, col, uv_scale)


## Tube along a path of points with per-point radii (parallel-transport frames).
static func tube(path: Array, radii: Array, sides: int, col: Callable, uv_scale := 1.6) -> ArrayMesh:
	var rv: Array = []
	var n := path.size()
	var nrm := Vector3.RIGHT
	for i in n:
		var tan: Vector3 = (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		nrm = (nrm - tan * nrm.dot(tan))
		if nrm.length() < 0.01:
			nrm = tan.cross(Vector3.UP)
		nrm = nrm.normalized()
		var bin := tan.cross(nrm)
		var ring := PackedVector3Array()
		for j in sides:
			var a := TAU * float(j) / float(sides)
			ring.append(path[i] + (nrm * cos(a) + bin * sin(a)) * float(radii[i]))
		rv.append(ring)
	return _skin(rv, path, col, uv_scale)


static func _skin(rv: Array, cs: Array, col: Callable, uv_scale: float) -> ArrayMesh:
	var sides: int = (rv[0] as PackedVector3Array).size()
	var verts := PackedVector3Array()
	for ring in rv:
		verts.append_array(ring)
	var base_end := verts.size()
	verts.append(cs[0])  # start cap centre
	verts.append(cs[cs.size() - 1])  # end cap centre
	var idx := PackedInt32Array()
	var nr := rv.size()
	var tris: Array = []
	for i in nr - 1:
		for j in sides:
			var j2 := (j + 1) % sides
			var a := i * sides + j
			var b := i * sides + j2
			var c := (i + 1) * sides + j
			var d := (i + 1) * sides + j2
			tris.append([a, b, c, cs[i]])
			tris.append([b, d, c, cs[i]])
	for j in sides:
		var j2 := (j + 1) % sides
		tris.append([base_end, j2, j, cs[0] + (cs[0] - cs[1])])  # outward = away from body
		var l := (nr - 1) * sides
		tris.append([base_end + 1, l + j, l + j2, cs[nr - 1] + (cs[nr - 1] - cs[nr - 2])])
	var nrms := PackedVector3Array()
	nrms.resize(verts.size())
	for t in tris:
		var pa: Vector3 = verts[t[0]]
		var pb: Vector3 = verts[t[1]]
		var pc: Vector3 = verts[t[2]]
		var cr := (pb - pa).cross(pc - pa)
		var ref: Vector3 = t[3]
		var out := (pa + pb + pc) / 3.0 - ref
		if t[0] >= base_end:
					out = (ref - verts[t[0]]).normalized()
		if cr.dot(out) > 0.0:  # CCW from outside -> flip to Godot's CW front
			var tmp: int = t[1]
			t[1] = t[2]
			t[2] = tmp
			cr = -cr
		for k in 3:
			nrms[t[k]] -= cr
		idx.append_array(PackedInt32Array([t[0], t[1], t[2]]))
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for i in verts.size():
		var nn := nrms[i].normalized()
		nrms[i] = nn
		var p := verts[i]
		cols.append(col.call(p, nn))
		uvs.append(Vector2(p.x * 1.0 + p.z * 0.7, p.y * 1.0 + p.z * 0.3) * uv_scale)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ---------------------------------------------------------------- colours
static func _ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


static func body_col(p: Vector3, n: Vector3) -> Color:
	var c := FAWN
	c = c.lerp(FAWN_DK, _ss(0.0, 0.7, n.y) * 0.45)  # darker saddle along the back
	c = c.lerp(BELLY, _ss(-0.1, -0.85, n.y))  # light underbelly
	c = c.lerp(BELLY, _ss(-.3, -.42, p.z) * 0.7 * _ss(0.2, -0.6, n.y))  # pale chest
	c = c.lerp(FAWN_DK, _ss(.3, .46, p.z) * 0.3)  # rump
	return c


static func head_col(p: Vector3, n: Vector3) -> Color:
	var c := FAWN.lerp(FAWN_DK, _ss(-.05, .2, p.y) * 0.35)
	# black mask fades in over the muzzle and around the eyes' lower edge
	var m := _ss(-.1, -.2, p.z) * _ss(.06, -.04, p.y)
	m = maxf(m, _ss(-.17, -.24, p.z) * 0.9)
	c = c.lerp(MASK, clampf(m, 0.0, 1.0))
	# forehead crease lines
	var crease := maxf(_ss(.006, .0, absf(p.z + .115)), _ss(.006, .0, absf(p.z + .155))) * _ss(.02, .1, p.y)
	c = c.lerp(FAWN_DK.darkened(.4), crease * 0.9)
	c = c.lerp(BELLY, _ss(-.06, -.2, p.y) * _ss(.15, .0, p.z) * 0.5)  # pale throat
	return c


static func muzzle_col(p: Vector3, _n: Vector3) -> Color:
	var c := MASK.lerp(FAWN_DK.darkened(.35), _ss(-.14, -.08, p.z) * 0.9)
	# nose-roll wrinkle lines
	var w := pow(maxf(0.0, sin(p.z * 190.0)), 8.0) * _ss(.0, .04, p.y)
	return c.lerp(Color(.02, .02, .02), w * 0.8)


static func ear_col(p: Vector3, n: Vector3) -> Color:
	return EAR.lerp(FAWN_DK.darkened(.5), _ss(.02, -.1, p.y) * .4).lerp(Color(.35, .22, .2), _ss(.2, 1.0, absf(n.x)) * 0.25 * _ss(-.11, 0.0, p.y))


static func leg_col(p: Vector3, n: Vector3) -> Color:
	var c := FAWN.lerp(BELLY, _ss(-.02, -.12, p.y) * 0.35)
	return c.lerp(FAWN_DK, _ss(0.2, 1.0, n.y) * 0.25)


static func paw_col(p: Vector3, _n: Vector3) -> Color:
	var c := BELLY.lerp(FAWN, 0.45)
	# toe splits
	var line := 0.0
	for x in [-.018, .018]:
		line = maxf(line, _ss(.006, .0, absf(p.x - x)) * _ss(-.02, -.045, p.z))
	return c.lerp(Color(.25, .17, .1), line)


static func tail_col(_p: Vector3, n: Vector3) -> Color:
	return FAWN.lerp(FAWN_DK, _ss(-.2, .8, n.y) * 0.5)


# ------------------------------------------------------------------ shapes
static func body() -> ArrayMesh:
	# z, cy, rx, ry: barrel chest at the front, belly slung low, tapered rump.
	return loft([
		[-.43, -.02, 0.0, .04, .04], [-.4, -.02, 0.0, .13, .14], [-.34, -.03, 0.0, .19, .21],
		[-.26, -.03, 0.0, .205, .23], [-.14, -.035, 0.0, .205, .22], [-.02, -.05, 0.0, .19, .2],
		[.1, -.04, 0.0, .19, .2], [.22, -.02, 0.0, .2, .21], [.33, .0, 0.0, .18, .19],
		[.42, .02, 0.0, .12, .13], [.47, .03, 0.0, .05, .06]], 18, body_col)


static func head() -> ArrayMesh:
	return loft([
		[.2, 0.0, .01, .05, .05], [.17, 0.0, .01, .15, .14], [.08, 0.0, .005, .235, .215],
		[-.02, 0.0, 0.0, .25, .225], [-.075, 0.0, -.003, .248, .22], [-.095, 0.0, -.005, .244, .212], [-.115, 0.0, -.01, .238, .192],
		[-.135, 0.0, -.012, .234, .206], [-.155, 0.0, -.016, .216, .178], [-.175, 0.0, -.02, .2, .17],
		[-.2, 0.0, -.035, .16, .13], [-.23, 0.0, -.05, .1, .08], [-.245, 0.0, -.055, .04, .03]], 18, head_col)


static func muzzle() -> ArrayMesh:
	# short flat pug snout, wider than tall, with a heavy lip roll
	return loft([
		[-.09, 0.0, -.05, .08, .06], [-.13, 0.0, -.055, .11, .075], [-.2, 0.0, -.065, .125, .08],
		[-.26, 0.0, -.07, .115, .075], [-.29, 0.0, -.075, .08, .055], [-.3, 0.0, -.075, .03, .02]], 16, muzzle_col)


static func ear() -> ArrayMesh:
	# rose ear: axis y (t=y), c1 = x offset, c2 = z offset (folds forward at the tip)
	return loft([
		[.045, 0.0, 0.0, .012, .035], [.02, .004, -.004, .022, .07], [-.02, .01, -.012, .025, .085],
		[-.06, .02, -.03, .02, .07], [-.095, .025, -.055, .014, .045], [-.115, .025, -.07, .006, .02]],
		12, ear_col, "y")


static func leg_upper(hind: bool) -> ArrayMesh:
	var r := 1.25 if hind else 1.0
	return loft([
		[.06, 0.0, 0.0, .075 * r, .085 * r], [.02, 0.0, 0.0, .08 * r, .09 * r], [-.05, 0.0, .0, .062 * r, .066 * r],
		[-.12, 0.0, 0.0, .048, .05], [-.17, 0.0, 0.0, .042, .044]], 12, leg_col, "y")


static func leg_lower() -> ArrayMesh:
	return loft([
		[.04, 0.0, 0.0, .044, .046], [-.03, 0.0, .0, .04, .042], [-.085, 0.0, -.005, .044, .046]], 10, leg_col, "y")


static func paw() -> ArrayMesh:
	# flat splayed foot, toe end toward -Z
	return loft([
		[.05, 0.0, 0.01, .04, .03], [.0, 0.0, 0.0, .052, .036], [-.04, 0.0, -.003, .056, .032],
		[-.07, 0.0, -.008, .05, .024], [-.085, 0.0, -.012, .03, .014]], 12, paw_col)


static func tail() -> ArrayMesh:
	var path: Array = []
	var radii: Array = []
	var n := 14
	for i in n + 1:
		var a := 1.7 * PI * float(i) / float(n)
		var k := 1.0 - 0.12 * a
		path.append(Vector3(0.012 * a, 0.05 * (1.0 - cos(a)) * k + 0.01 * a * 0.3, 0.05 * sin(a) * k))
		radii.append(lerpf(.032, .014, float(i) / n))
	return tube(path, radii, 8, tail_col)
