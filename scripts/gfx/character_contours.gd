extends RefCounted
## Shared meshes in joint-local space. Each ring is height, half-width, half-depth,
## and fore/aft offset. Front is -Z. The seam runs down the back, away from the face.

const SHAPES := {
	"vest": [
		Vector4(-.251, .221, .225, .011), Vector4(-.205, .23, .221, .009),
		Vector4(-.137, .257, .242, 0), Vector4(-.025, .291, .274, 0),
		Vector4(.053, .299, .276, 0), Vector4(.158, .284, .262, 0),
		Vector4(.23, .268, .245, 0), Vector4(.245, .265, .241, 0)],
	"shirt": [
		Vector4(-.006, .226, .134, .003), Vector4(.013, .244, .15, .002),
		Vector4(.056, .242, .149, .002), Vector4(.145, .221, .141, 0),
		Vector4(.23, .213, .137, -.002), Vector4(.335, .226, .145, .002),
		Vector4(.45, .249, .153, .004), Vector4(.516, .272, .144, .006),
		Vector4(.555, .281, .125, .006), Vector4(.588, .24, .116, .004),
		Vector4(.626, .147, .1, .002), Vector4(.642, .088, .085, 0)],
	"hip": [
		Vector4(-.126, .105, .072, .01), Vector4(-.097, .19, .116, .012),
		Vector4(-.045, .221, .142, .009), Vector4(.01, .225, .14, .006),
		Vector4(.085, .193, .113, 0)],
	"arm": [
		Vector4(-.343, .032, .032, .003), Vector4(-.307, .063, .065, .006),
		Vector4(-.238, .069, .073, .003), Vector4(-.154, .079, .089, -.002),
		Vector4(-.073, .085, .093, 0), Vector4(-.01, .095, .099, .004),
		Vector4(.035, .078, .078, .004), Vector4(.061, .045, .048, .003),
		Vector4(.069, .015, .018, .003)],
	"forearm": [
		Vector4(-.297, .046, .049, 0), Vector4(-.226, .052, .058, 0),
		Vector4(-.124, .071, .073, -.002), Vector4(-.071, .073, .076, .001),
		Vector4(-.018, .066, .068, .006), Vector4(.028, .054, .052, .005),
		Vector4(.049, .023, .027, .002)],
	"palm": [
		Vector4(-.43, .021, .035, -.009), Vector4(-.412, .04, .051, -.005),
		Vector4(-.36, .046, .064, 0), Vector4(-.329, .042, .058, 0),
		Vector4(-.291, .04, .045, 0), Vector4(-.267, .038, .04, 0)],
	"thigh": [
		Vector4(-.503, .045, .051, -.004), Vector4(-.475, .079, .084, -.008),
		Vector4(-.424, .083, .092, -.011), Vector4(-.359, .085, .096, -.008),
		Vector4(-.227, .099, .109, -.009), Vector4(-.095, .112, .133, .001),
		Vector4(-.012, .114, .14, .006), Vector4(.057, .098, .113, .012)],
	"calf": [
		Vector4(-.407, .073, .077, .003), Vector4(-.352, .079, .082, .003),
		Vector4(-.31, .073, .076, .002), Vector4(-.224, .08, .089, .013),
		Vector4(-.15, .087, .097, .014), Vector4(-.073, .08, .085, .005),
		Vector4(-.019, .082, .091, -.008), Vector4(.02, .073, .081, -.01),
		Vector4(.048, .045, .046, -.009)],
	"shoe": [
		Vector4(-.473, .085, .155, -.053), Vector4(-.443, .088, .158, -.055),
		Vector4(-.417, .086, .15, -.05), Vector4(-.394, .083, .122, -.026),
		Vector4(-.361, .081, .092, -.005), Vector4(-.329, .08, .085, .003)],
	"sole": [
		Vector4(-.494, .082, .15, -.051), Vector4(-.488, .09, .161, -.055),
		Vector4(-.469, .091, .162, -.055), Vector4(-.461, .087, .157, -.053)],
	"face": [
		Vector4(-.214, .047, .058, -.066), Vector4(-.2, .085, .102, -.049),
		Vector4(-.168, .118, .137, -.028), Vector4(-.118, .145, .158, -.016),
		Vector4(-.048, .17, .176, -.004), Vector4(-.005, .178, .183, .002),
		Vector4(.03, .179, .183, .005), Vector4(.063, .181, .191, .004),
		Vector4(.117, .168, .173, .011), Vector4(.165, .135, .139, .016),
		Vector4(.202, .081, .09, .014), Vector4(.216, .027, .037, .01)],
	"nose": [
		Vector4(-.059, .013, .012, -.185), Vector4(-.046, .032, .026, -.197),
		Vector4(-.025, .029, .031, -.2), Vector4(-.009, .021, .024, -.195),
		Vector4(.048, .016, .012, -.178)],
	"beard": [
		Vector4(-.238, .044, .066, -.068), Vector4(-.228, .092, .109, -.055),
		Vector4(-.185, .134, .148, -.034), Vector4(-.144, .151, .158, -.023),
		Vector4(-.117, .157, .155, -.016), Vector4(-.083, .162, .143, -.01),
		Vector4(-.035, .173, .105, -.01)],
	"coat": [
		Vector4(-.209, .258, .159, 0), Vector4(-.193, .278, .181, 0),
		Vector4(-.092, .266, .173, 0), Vector4(.008, .263, .168, 0),
		Vector4(.154, .229, .143, 0)],
}

static var _cache := {}


## Cut a front panel against the shirt's curved surface. Each corner's depth
## follows the superellipse so even a wide apron stays flush while turning.
static func panel(id: String) -> ArrayMesh:
	if _cache.has(id):
		return _cache[id]
	# Each entry is height, half width and center X. Keep rows in bottom-up order.
	var cuts: Array = {
		"tee": [Vector3(.11, .068, 0), Vector3(.23, .07, 0), Vector3(.335, .073, 0),
			Vector3(.45, .076, 0), Vector3(.516, .078, 0), Vector3(.588, .081, 0), Vector3(.626, .081, 0)],
		"vneck": [Vector3(.477, .003, 0), Vector3(.516, .029, 0),
			Vector3(.555, .053, 0), Vector3(.588, .077, 0), Vector3(.626, .098, 0)],
		"apron": [Vector3(.002, .204, 0), Vector3(.013, .205, 0), Vector3(.056, .203, 0),
			Vector3(.145, .19, 0), Vector3(.23, .171, 0), Vector3(.335, .162, 0),
			Vector3(.45, .148, 0), Vector3(.516, .143, 0), Vector3(.555, .14, 0)],
		"pocket": [Vector3(.338, .03, .137), Vector3(.353, .052, .137),
			Vector3(.435, .052, .137), Vector3(.453, .052, .137)],
		"zip": [Vector3(.094, .012, 0), Vector3(.145, .012, 0), Vector3(.23, .012, 0),
			Vector3(.335, .012, 0), Vector3(.45, .012, 0), Vector3(.516, .012, 0),
			Vector3(.555, .012, 0), Vector3(.588, .012, 0), Vector3(.626, .012, 0)],
	}[id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 8 if id == "apron" else 4
	for j in cuts.size():
		var cut: Vector3 = cuts[j]
		var below: Vector4 = SHAPES.shirt[0]
		for above: Vector4 in SHAPES.shirt:
			if above.x < cut.x:
				below = above
				continue
			var row := below.lerp(above, inverse_lerp(below.x, above.x, cut.x))
			for i in columns + 1:
				var u := float(i) / columns
				var x := cut.z + cut.y * (u * 2 - 1)
				var z := row.w - row.z * pow(1.0 - pow(absf(x) / row.y, 2.0 / .65), .65 / 2.0)
				st.set_uv(Vector2(u, inverse_lerp(cuts.back().x, cuts.front().x, cut.x)))
				st.add_vertex(Vector3(x, cut.x, z - .004))
				if j > 0 and i > 0:
					var k := j * (columns + 1) + i
					for index in [k - columns - 2, k - columns - 1, k, k, k - 1, k - columns - 2]:
						st.add_index(index)
			break
	st.generate_normals()
	_cache[id] = st.commit()
	return _cache[id]


## A thin layer cut from the shirt profile, e.g. a knit stripe or vest.
static func layer(bottom: float, top: float, padding := .006) -> ArrayMesh:
	var key := Vector3(bottom, top, padding)
	if not _cache.has(key):
		var rows := []
		var previous: Vector4 = SHAPES.shirt[0]
		for row: Vector4 in SHAPES.shirt:
			if row.x <= bottom:
				previous = row
				continue
			if rows.is_empty():
				rows.append(previous.lerp(row, inverse_lerp(previous.x, row.x, bottom)))
			if row.x >= top:
				rows.append(previous.lerp(row, inverse_lerp(previous.x, row.x, top)))
				break
			rows.append(row)
			previous = row
		for j in rows.size():
			rows[j] += Vector4(0, padding, padding, 0)
		_cache[key] = _build(rows, 16, .65)
	return _cache[key]


static func shape(id: String) -> ArrayMesh:
	if not _cache.has(id):
		var segments := 16 if id in ["shirt", "hip", "shoe", "sole", "coat", "beard", "vest"] else 10
		var exponent := .65 if id in ["shirt", "hip", "shoe", "sole", "coat"] else .91
		if id == "face":
			segments = 20
			exponent = .84
		_cache[id] = _build(SHAPES[id], segments, exponent)
	return _cache[id]


## Baked PS2-style shading: top-lit, darker underneath and toward both ends of a loft (armpits, waist, knees, soles).
static func _bake(n: Vector3, along: float) -> Color:
	var k := .8 + .2 * clampf(n.y * .5 + .5, 0, 1)
	k *= .8 + .2 * clampf(n.z * -.5 + .55, 0, 1) if n.z > 0 else 1.0  # back sides a touch darker
	var edge := minf(along, 1.0 - along)
	k *= .86 + .14 * smoothstep(0.0, .2, edge)
	return Color(k, k, k * 1.02)


static func _point(row: Vector4, theta: float, exponent: float) -> Vector3:
	var x := sin(theta)
	var z := cos(theta)
	return Vector3(row.y * signf(x) * pow(absf(x), exponent), row.x,
		row.w + row.z * signf(z) * pow(absf(z), exponent))


static func _build(rows: Array, sides: int, exponent: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var colors := PackedColorArray()
	var low: float = rows.front().x
	var high: float = rows.back().x
	for j in rows.size():
		var row: Vector4 = rows[j]
		for i in sides + 1:
			var a := TAU * float(i % sides) / sides
			var pos := _point(row, a, exponent)
			var around := _point(row, a + .01, exponent) - _point(row, a - .01, exponent)
			var up := _point(rows[mini(j + 1, rows.size() - 1)], a, exponent) - _point(rows[maxi(j - 1, 0)], a, exponent)
			var v := verts.size()
			verts.append(pos)
			normals.append(around.cross(up).normalized())
			uvs.append(Vector2(float(i) / sides, (high - row.x) / (high - low)))
			colors.append(_bake(normals[normals.size() - 1], float(j) / maxf(rows.size() - 1, 1)))
			if i < sides and j + 1 < rows.size():
				var u := v + sides + 1
				indices.append_array([v, u, v + 1, v + 1, u, u + 1])
	# Separate cap normals keep hems and soles crisp.
	for end in [0, rows.size() - 1]:
		var row: Vector4 = rows[end]
		var first := verts.size()
		for i in sides:
			var a := TAU * i / sides
			verts.append(_point(row, a, exponent))
			normals.append(Vector3.DOWN if end == 0 else Vector3.UP)
			colors.append(Color(.62, .62, .66) if end == 0 else Color(.9, .9, .9))
			uvs.append(Vector2(.5 + .5 * sin(a), .5 + .5 * cos(a)))
			if i > 1:
				if end == 0:
					indices.append_array([first, first + i - 1, first + i])
				else:
					indices.append_array([first, first + i, first + i - 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
