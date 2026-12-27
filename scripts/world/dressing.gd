class_name Dressing
extends RefCounted
## Outdoor set dressing: rounded pines and birches, curb snowbanks, utility poles with wires, street furniture,
## yard and lot vignettes, facade and rooftop detail, ice fishing shacks.
##
## Everything is merged into a few ArrayMeshes per CHUNK (vertex colours, shared materials): a "big" layer (trees,
## sheds, poles) seen far away, a "small" layer (clutter) culled close, and an unshaded "glow" layer (lit glass).
## No nodes per prop. Colliders (large items only) exist only in story mode (WorldBuilder.story_interiors), so the
## online world and server/map.json are unchanged. Placement is checked against existing colliders, roads, doorways,
## water and mission spots, and is seeded, so the town is the same every run.

const CHUNK := 48.0
const FAR_BIG := 260.0
const FAR_SMALL := 95.0

const SNOW := Color(0.91, 0.94, 0.99)
const SNOW_D := Color(0.78, 0.83, 0.9)
const WOOD := Color(0.45, 0.3, 0.19)
const WOOD_D := Color(0.28, 0.19, 0.13)
const STEEL := Color(0.34, 0.36, 0.42)
const DARK := Color(0.09, 0.09, 0.11)
const WHITE := Color(0.88, 0.88, 0.86)
const RED := Color(0.66, 0.15, 0.12)
const BLUE := Color(0.18, 0.3, 0.55)
const GREEN := Color(0.14, 0.32, 0.23)
const YELLOW := Color(0.9, 0.72, 0.14)
const ORANGE := Color(0.9, 0.42, 0.08)
const PINE := [Color(0.08, 0.22, 0.16), Color(0.11, 0.27, 0.19), Color(0.1, 0.24, 0.22), Color(0.15, 0.29, 0.18)]
const PAINT := [Color(0.55, 0.18, 0.14), Color(0.32, 0.42, 0.52), Color(0.42, 0.5, 0.36), Color(0.62, 0.52, 0.34), Color(0.5, 0.5, 0.54)]

class Bin:   # members append in place (packed arrays held in an Array would be copied on every access)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()


static var _units := {}
static var _mats := []

var wb: Node3D
var solid := false
var _rng := RandomNumberGenerator.new()
var _bins := {}                 # Vector3i(cx, cz, layer) -> [verts, normals, colors, indices]
var _block: Array[Rect2] = []   # keep-out: colliders, roads, doors, paved areas, mission spots


static func build(wb_: Node3D) -> void:
	var d := Dressing.new()
	d.wb = wb_
	d.solid = WorldBuilder.story_interiors
	d._rng.seed = 20261221
	d._run()


func _run() -> void:
	_keep_out()
	_curb_snow()
	_poles()
	_facades()
	_street_furniture()
	_yards()
	_vignettes()
	_forests()
	_river_ice()
	_fine_detail()
	_flush()


# ================================================================ placement
func _rect(x0: float, x1: float, z0: float, z1: float) -> void:
	_block.append(Rect2(x0, z0, x1 - x0, z1 - z0))


func _keep_out() -> void:
	# every existing solid (buildings, lamps, trees, parked cars, fences...)
	for n in wb.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		if not cs.shape is BoxShape3D:
			continue
		var xf := Transform3D.IDENTITY
		var p: Node = cs
		while p != wb and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var box: AABB = xf * AABB(-(cs.shape as BoxShape3D).size * 0.5, (cs.shape as BoxShape3D).size)
		if box.size.x > 120.0 or box.size.z > 120.0 and box.size.x > 5.0 or box.position.y > 3.0:
			continue   # ground slab and boundary walls
		_block.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(0.4))
	# roads with their sidewalks
	for x: float in WorldBuilder.X_LINES:
		_rect(x - 9.2, x + 9.2, -92.0, 66.0)
	for z: float in WorldBuilder.Z_LINES:
		_rect(-92.0, 92.0, z - 9.2, z + 9.2)
	for z: float in TownLayout.EAST_ROAD_Z:
		_rect(90.0, TownLayout.EAST_END_X + 2.0, z - 9.2, z + 9.2)
	_rect(TownLayout.BENTON_X - 9.5, TownLayout.BENTON_X + 9.5, TownLayout.BENTON_Z0 - 2.0, TownLayout.BENTON_Z1 + 2.0)
	_rect(TownLayout.ROCKVILLE_CROSS_X - 9.4, TownLayout.ROCKVILLE_CROSS_X + 9.4, -55.0, 63.0)
	_rect(-524.0, -312.0, TownLayout.ROCKVILLE_Z - 9.4, TownLayout.ROCKVILLE_Z + 9.4)
	_rect(TownLayout.HWY_JOG_X - 9.4, TownLayout.HWY_JOG_X + 9.4, -9.0, 33.0)
	_rect(TownLayout.HWY_JOG_X, -88.0, -11.0, 11.0)
	# paved lots, lanes, yards and paths that have no collider
	for r in [[-56.0, -20.0, 20.0, 34.0], [-20.0, -7.0, 6.0, 18.0], [-16.0, -5.0, -28.0, -12.0], [-92.0, 92.0, 63.0, 70.0],
			[92.0, 105.0, 4.0, 45.0], [103.0, 110.0, -98.0, 70.0], [112.0, 156.0, -98.0, 98.0], [155.0, 180.0, -50.0, -10.0],
			[170.0, 186.0, -24.0, -4.0], [176.0, 200.0, -58.0, -44.0], [92.0, 118.0, -51.0, -13.0]]:
		_rect(r[0], r[1], r[2], r[3])
	for v: Vector3 in [TownLayout.ST_AUGUSTA_STOP, TownLayout.FARM_STAND]:
		_rect(v.x - 14.0, v.x + 14.0, v.z - 8.0, v.z + 8.0)
	for c: Vector3 in [TownLayout.ROCKVILLE_SQUARE, TownLayout.ROCKVILLE_PARKING_LOT]:
		_rect(c.x - 11.0, c.x + 11.0, c.z - 10.0, c.z + 10.0)
	_block.append(TownLayout.STONEYS_PARKING.grow(1.5))
	for key: String in GameConfig.LOC:
		var p: Vector3 = GameConfig.LOC[key]
		_rect(p.x - 3.0, p.x + 3.0, p.z - 3.0, p.z + 3.0)
	# footprints: in story mode buildings are hollow (thin walls only), so nothing may land inside them
	for bb: Array in wb.env_buildings:
		_claim(bb[0].x, bb[0].z, bb[1].x + 0.6, bb[1].z + 0.6)
	for h: Array in wb.env_houses:
		var turn := Basis(Vector3.UP, h[1])
		var c: Vector3 = h[0] + turn * Vector3(h[2] * 2.25, 0, -0.25)
		var e: Vector3 = (turn * Vector3(13.0, 0, 8.0)).abs()
		_claim(c.x, c.z, e.x, e.z)
	if wb.interiors:
		for site: Dictionary in wb.interiors.sites:
			var turn: Basis = (site["xf"] as Transform3D).basis
			var e: Vector3 = (turn * Vector3(float(site["lat"]), 0, float(site["depth"]))).abs()
			var e2: Vector3 = (turn * Vector3(float(site["lat"]), 0, -float(site["depth"]))).abs()
			_claim((site["pos"] as Vector3).x, (site["pos"] as Vector3).z, maxf(e.x, e2.x) + 0.6, maxf(e.z, e2.z) + 0.6)
	var st := TownLayout.STONEYS_BUILDING
	_claim(st.x, st.z, 14.0, 12.0)
	_claim(TownLayout.ROCKVILLE_COOP.x, TownLayout.ROCKVILLE_COOP.z, 13.4, 10.4)
	_claim(-45.0, -41.0, 21.0, 23.0)   # bank / credit union
	if solid:
		_rect(-56.5, -43.5, -24.0, -9.0)   # Aaron's walk-in house (AaronHome.CENTER) and its front walk
	# front doors: keep the walk up to them open
	for b: Array in wb.env_buildings:
		var c: Vector3 = b[0]
		var s: Vector3 = b[1]
		var n: Vector3 = b[2]
		var half := (s.z if n.z != 0.0 else s.x) * 0.5
		var q := c + n * (half + 3.5)
		var e := Vector2(5.0, 7.5) if n.z != 0.0 else Vector2(7.5, 5.0)
		_block.append(Rect2(q.x - e.x * 0.5, q.z - e.y * 0.5, e.x, e.y))
	for h: Array in wb.env_houses:
		var rot := Basis(Vector3.UP, h[1])
		var a: Vector3 = h[0] + rot * Vector3(-1.6, 0, 3.0)
		var z: Vector3 = h[0] + rot * Vector3(1.6, 0, 12.0)
		_block.append(Rect2(minf(a.x, z.x), minf(a.z, z.z), absf(z.x - a.x), absf(z.z - a.z)))
		var g0: Vector3 = h[0] + rot * Vector3(h[2] * 4.2, 0, 2.5)
		var g1: Vector3 = h[0] + rot * Vector3(h[2] * 8.4, 0, 11.0)
		_block.append(Rect2(minf(g0.x, g1.x), minf(g0.z, g1.z), absf(g1.x - g0.x), absf(g1.z - g0.z)))


func _free(x: float, z: float, w: float, d: float) -> bool:
	var r := Rect2(x - w * 0.5, z - d * 0.5, w, d)
	for o in _block:
		if o.intersects(r):
			return false
	return true


func _claim(x: float, z: float, w: float, d: float) -> void:
	_block.append(Rect2(x - w * 0.5, z - d * 0.5, w, d))


func _col(center: Vector3, size: Vector3) -> void:
	if solid:
		wb._collider(center, size)


# ================================================================ mesh kit
static func _unit(kind: String) -> Array:
	if _units.has(kind):
		return _units[kind]
	var m: PrimitiveMesh
	match kind:
		"box":
			m = BoxMesh.new()
		"prism":
			m = PrismMesh.new()
		"ball":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 7
			s.rings = 2
			m = s
		_:   # "cyl", "cone", "taper"
			var c := CylinderMesh.new()
			c.bottom_radius = 0.5
			c.top_radius = 0.5 if kind == "cyl" else (0.0 if kind == "cone" else 0.3)
			c.height = 1.0
			c.radial_segments = 6
			c.rings = 0
			if kind == "cone":
				c.cap_top = false
			m = c
	var a := m.get_mesh_arrays()
	_units[kind] = [a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX]]
	return _units[kind]


## layer: 0 big, 1 small, 2 glow
func _add(kind: String, col: Color, xf: Transform3D, layer := 1) -> void:
	var key := Vector3i(floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK), layer)
	if not _bins.has(key):
		_bins[key] = Bin.new()
	var bin: Bin = _bins[key]
	var u := _unit(kind)
	var base := bin.verts.size()
	var verts: PackedVector3Array = xf * (u[0] as PackedVector3Array)
	var nb := xf.basis.inverse().transposed()
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	var cols := PackedColorArray()
	cols.resize(verts.size())
	cols.fill(col)
	var un: PackedVector3Array = u[1]
	for i in norms.size():
		norms[i] = (nb * un[i]).normalized()
	var idx: PackedInt32Array = (u[2] as PackedInt32Array).duplicate()
	for i in idx.size():
		idx[i] += base
	bin.verts.append_array(verts)
	bin.norms.append_array(norms)
	bin.cols.append_array(cols)
	bin.idx.append_array(idx)


func box(c: Color, p: Vector3, s: Vector3, yaw := 0.0, layer := 1) -> void:
	_add("box", c, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(s), p), layer)


func ball(c: Color, p: Vector3, s: Vector3, layer := 1) -> void:
	_add("ball", c, Transform3D(Basis.from_scale(s), p), layer)


## Upright cylinder / cone / tapered trunk from its base centre.
func up(kind: String, c: Color, base: Vector3, dia: float, h: float, layer := 1) -> void:
	_add(kind, c, Transform3D(Basis.from_scale(Vector3(dia, h, dia)), base + Vector3(0, h * 0.5, 0)), layer)


## Round bar between two points.
func rod(c: Color, a: Vector3, b: Vector3, dia: float, layer := 1, kind := "cyl") -> void:
	var v := b - a
	var len := v.length()
	if len < 0.01:
		return
	var y := v / len
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	_add(kind, c, Transform3D(Basis(x * dia, y * len, x.cross(y) * dia), (a + b) * 0.5), layer)


static func _materials() -> Array:
	if _mats.is_empty():
		for i in 2:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = 0.95
			if i == 1:
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_mats.append(m)
	return _mats


func _flush() -> void:
	var root := Node3D.new()
	root.name = "Dressing"
	wb.add_child(root)
	for key: Vector3i in _bins:
		var bin: Bin = _bins[key]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = bin.verts
		arr[Mesh.ARRAY_NORMAL] = bin.norms
		arr[Mesh.ARRAY_COLOR] = bin.cols
		arr[Mesh.ARRAY_INDEX] = bin.idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "Chunk_%d_%d_%d" % [key.x, key.y, key.z]
		mi.mesh = mesh
		mi.material_override = _materials()[1 if key.z == 2 else 0]
		mi.visibility_range_end = FAR_BIG if key.z == 0 else FAR_SMALL
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key.z == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_bins.clear()


# ================================================================ nature
## Trees planted by the old edge scatter must not stand in US 10, which now leaves town going south.
func _off_highway(p: Vector3) -> Vector3:
	if p.z > TownLayout.SOUTH_RIVER_Z - 8.0 and absf(p.x - SouthMetro.HWY_X) < 8.0:
		p.x = SouthMetro.HWY_X + (11.0 if p.x >= SouthMetro.HWY_X else -11.0)
	return p


func pine(p: Vector3, s: float, collide := true) -> void:
	p = _off_highway(p)
	var needle: Color = PINE[_rng.randi() % PINE.size()]
	up("cyl", WOOD_D, p, 0.34 * s, 1.0 * s, 0)
	for i in 4:
		var dia := (3.1 - i * 0.62) * s
		var y := (0.7 + i * 0.93) * s
		var h := (1.75 - i * 0.12) * s
		up("cone", needle.lightened(i * 0.035), p + Vector3(0, y, 0), dia, h, 0)
		# snow lies on the upper part of each tier, floating just proud of the needles
		up("cone", SNOW, p + Vector3(0, y + h * 0.46, 0), dia * 0.58, h * 0.56, 0)
		ball(needle.darkened(0.15), p + Vector3(0, y + 0.04, 0), Vector3(dia * 0.8, 0.22 * s, dia * 0.8), 0)
	if collide:
		_col(p + Vector3(0, 1.0, 0), Vector3(0.45, 2.0, 0.45))


func birch(p: Vector3, s: float, collide := true) -> void:
	p = _off_highway(p)
	var bark := Color(0.82, 0.8, 0.76)
	for t in _rng.randi_range(1, 2):
		var lean := Vector3(_rng.randf_range(-0.5, 0.5), 0, _rng.randf_range(-0.5, 0.5)) * float(t + 1) * 0.6
		var foot := p + Vector3(t * 0.28, 0, t * 0.16)
		var top := foot + Vector3(0, 4.6 * s, 0) + lean
		rod(bark, foot, top, 0.24 * s, 0, "taper")
		for i in 5:
			var at := foot.lerp(top, 0.12 + i * 0.13)
			box(DARK, at, Vector3(0.25 * s, 0.045, 0.25 * s), _rng.randf() * 3.0, 1)
		for i in 6:
			var h := 0.42 + i * 0.1
			var from := foot.lerp(top, h)
			var a := i * 2.4 + _rng.randf()
			var to := from + Vector3(cos(a), 1.0, sin(a)) * (1.5 - h) * s
			rod(Color(0.4, 0.34, 0.3), from, to, 0.09 * s, 0, "taper")
			rod(Color(0.4, 0.34, 0.3), from.lerp(to, 0.55), to + Vector3(sin(a) * 0.5, 0.25, -cos(a) * 0.5) * s, 0.045, 1)
			if i % 2 == 0:
				ball(SNOW, from.lerp(to, 0.5) + Vector3(0, 0.07, 0), Vector3(0.34, 0.12, 0.34) * s, 1)
	if collide:
		_col(p + Vector3(0, 1.0, 0), Vector3(0.4, 2.0, 0.4))


func bush(p: Vector3, s := 1.0) -> void:
	var c: Color = [Color(0.3, 0.2, 0.16), Color(0.12, 0.26, 0.18), Color(0.36, 0.14, 0.12)][_rng.randi() % 3]
	for i in 3:
		var o := Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4)) * s
		ball(c, p + o + Vector3(0, 0.3 * s, 0), Vector3(0.8, 0.7, 0.8) * s)
		ball(SNOW, p + o + Vector3(0, 0.58 * s, 0), Vector3(0.62, 0.3, 0.62) * s)


func drift(p: Vector3, w: float, h: float, d: float, yaw := 0.0) -> void:
	var piles := SnowPiles.of(wb)
	piles.add(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(w, h * 2.0, d)), p), SNOW)
	piles.add(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(w * 0.55, h * 1.5, d * 0.8)),
		p + Basis(Vector3.UP, yaw) * Vector3(w * 0.33, 0, d * 0.16)), SNOW_D)


# ================================================================ curbs and utilities
## Plough ridge along a kerb, broken wherever `gaps` (rects) covers it.
func _bank(a: Vector3, b: Vector3, gaps: Array[Rect2]) -> void:
	var v := b - a
	var len := v.length()
	var yaw := atan2(-v.z, v.x)
	var t := 0.0
	while t < len:
		var p := a + v * (t / len)
		var clear := true
		for g in gaps:
			if g.has_point(Vector2(p.x, p.z)):
				clear = false
				break
		if clear:
			var at := p + Vector3(_rng.randf_range(-0.08, 0.08), 0.04, _rng.randf_range(-0.08, 0.08))
			var wide := _rng.randf_range(2.0, 3.0)
			var high := _rng.randf_range(0.16, 0.34)
			var deep := _rng.randf_range(0.6, 0.95)
			var k := fposmod(sin(p.x * 12.99 + p.z * 78.23) * 43758.5, 1.0)
			# some stretches are tall heaps, some barely a skin; lumps face either way along the kerb
			drift(at, wide * lerpf(0.85, 1.3, fposmod(k * 7.0, 1.0)), high * lerpf(0.35, 1.45, k * k),
				deep * lerpf(0.75, 1.1, fposmod(k * 13.0, 1.0)), yaw + (PI if k > 0.5 else 0.0) + (fposmod(k * 31.0, 1.0) - 0.5) * 0.3)
			if _rng.randf() < 0.16:   # road grit
				ball(Color(0.40, 0.44, 0.55), p + Vector3(0.3, 0.1, 0.0), Vector3(0.55, 0.08, 0.28))
		t += _rng.randf_range(1.7, 2.3)


func _curb_snow() -> void:
	var gaps: Array[Rect2] = []
	# intersections, crossings and driveways
	for x: float in WorldBuilder.X_LINES:
		for z: float in WorldBuilder.Z_LINES:
			gaps.append(Rect2(x - 9.5, z - 9.5, 19.0, 19.0))
	for key: String in GameConfig.LOC:
		var p: Vector3 = GameConfig.LOC[key]
		gaps.append(Rect2(p.x - 3.0, p.z - 3.0, 6.0, 6.0))
	for r in [[-56.0, -20.0, 18.0, 30.0], [-22.0, -4.0, 4.0, 10.0], [-18.0, -4.0, -16.0, -4.0], [90.0, 108.0, -12.0, 12.0],
			[90.0, 108.0, -72.0, -48.0],
			[-56.0, -44.0, -23.5, -12.5], [-52.0, -48.0, -13.0, -3.0]]:   # Aaron's house and the walk up to his door
		gaps.append(Rect2(r[0], r[2], r[1] - r[0], r[3] - r[2]))
	for b: Array in wb.env_buildings:   # a break at every front door
		var n: Vector3 = b[2]
		var half: float = (b[1].z if n.z != 0.0 else b[1].x) * 0.5
		var q: Vector3 = b[0] + n * (half + 5.0)
		gaps.append(Rect2(q.x - (2.0 if n.z != 0.0 else 7.0), q.z - (7.0 if n.z != 0.0 else 2.0), 4.0 if n.z != 0.0 else 14.0, 14.0 if n.z != 0.0 else 4.0))
	for x: float in WorldBuilder.X_LINES:
		for s in [-5.45, 5.45]:
			_bank(Vector3(x + s, 0.06, WorldBuilder.Z_NORTH + 4.0), Vector3(x + s, 0.06, WorldBuilder.Z_SOUTH - 3.0), gaps)
	for z: float in WorldBuilder.Z_LINES:
		for s in [-5.45, 5.45]:
			_bank(Vector3(-86.0, 0.06, z + s), Vector3(86.0, 0.06, z + s), gaps)
	# Sauk Rapids: Benton Drive
	var east: Array[Rect2] = [Rect2(176, -68, 20, 16), Rect2(176, -8, 20, 16), Rect2(176, -56, 10, 9), Rect2(172, -20, 12, 12)]
	for b: Array in wb.env_buildings:
		if b[0].x > 190.0:
			east.append(Rect2(190.0, b[0].z - 2.0, 10.0, 4.0))
	for s in [-5.45, 5.45]:
		_bank(Vector3(TownLayout.BENTON_X + s, 0.06, TownLayout.BENTON_Z0 + 2.0), Vector3(TownLayout.BENTON_X + s, 0.06, TownLayout.BENTON_Z1 - 2.0), east)
	# Rockville: Main and Cross
	var rock: Array[Rect2] = [Rect2(TownLayout.ROCKVILLE_CROSS_X - 9.0, TownLayout.ROCKVILLE_Z - 9.0, 18.0, 18.0),
		Rect2(-468.0, 26.0, 12.0, 8.0), Rect2(-424.0, 1.0, 10.0, 11.0), TownLayout.STONEYS_PARKING.grow(2.0),
		Rect2(-461.0, -5.0, 16.0, 19.0), Rect2(-509.0, 26.0, 20.0, 8.0)]
	for h: Array in wb.env_houses:
		var rot := Basis(Vector3.UP, h[1])
		for k in [0.0, h[2] * 6.25]:
			var q: Vector3 = h[0] + rot * Vector3(k, 0, 9.0)
			rock.append(Rect2(q.x - 3.2, q.z - 3.2, 6.4, 6.4))
	var zr := TownLayout.ROCKVILLE_Z
	var cx := TownLayout.ROCKVILLE_CROSS_X
	for s in [-5.45, 5.45]:
		_bank(Vector3(-516.0, 0.04, zr + s), Vector3(-328.0, 0.04, zr + s), rock)
		_bank(Vector3(cx + s, 0.04, -48.0), Vector3(cx + s, 0.04, 56.0), rock)


## Poles with cross arms, transformers and sagging wires along a straight run.
func _line(a: Vector3, b: Vector3, step := 26.0) -> void:
	var v := (b - a).normalized()
	var side := Vector3(-v.z, 0, v.x)
	var n := int(a.distance_to(b) / step)
	var last := Vector3.INF
	for i in n + 1:
		var p := a + v * (i * step)
		if not _free(p.x, p.z, 0.2, 0.2) and not _on_road_edge(p):
			last = Vector3.INF
			continue
		up("taper", WOOD_D, p, 0.34, 8.2, 0)
		box(WOOD, p + Vector3(0, 7.7, 0), Vector3(1.9, 0.12, 0.12) if absf(side.x) > 0.5 else Vector3(0.12, 0.12, 1.9), 0.0, 0)
		ball(SNOW, p + Vector3(0, 8.24, 0), Vector3(0.3, 0.14, 0.3))
		for k in [-0.8, 0.8]:
			up("cyl", Color(0.3, 0.5, 0.45), p + side * k + Vector3(0, 7.76, 0), 0.09, 0.16)
		if i % 3 == 1:
			up("cyl", STEEL, p + side * 0.34 + Vector3(0, 6.2, 0), 0.55, 0.85, 0)
		if i % 4 == 2:
			box(Color(0.95, 0.94, 0.86), p + side * 0.2 + Vector3(0, 1.7, 0), Vector3(0.04, 0.45, 0.35), atan2(-side.z, side.x))
		if last != Vector3.INF:
			for k in [-0.8, 0.8]:
				var w0: Vector3 = last + side * k + Vector3(0, 7.9, 0)
				var w1: Vector3 = p + side * k + Vector3(0, 7.9, 0)
				var prev := w0
				for j in range(1, 5):
					var t := j / 4.0
					var q := w0.lerp(w1, t) - Vector3(0, 0.55 * 4.0 * t * (1.0 - t), 0)
					rod(DARK, prev, q, 0.035, 0, "box")
					prev = q
		_col(p + Vector3(0, 1.5, 0), Vector3(0.35, 3.0, 0.35))
		last = p


## Poles stand at the back edge of the sidewalk, inside the road keep-out but clear of anything solid.
func _on_road_edge(p: Vector3) -> bool:
	var hits := 0
	for o in _block:
		if o.has_point(Vector2(p.x, p.z)):
			if o.size.x < 18.0 and o.size.y < 18.0:
				return false
			hits += 1
	return hits <= 1


func _poles() -> void:
	_line(Vector3(-68.6, 0, -86.0), Vector3(-68.6, 0, 62.0))
	_line(Vector3(68.6, 0, -86.0), Vector3(68.6, 0, 62.0))
	_line(Vector3(-84.0, 0, -68.6), Vector3(86.0, 0, -68.6))
	_line(Vector3(177.4, 0, -86.0), Vector3(177.4, 0, 56.0))
	_line(Vector3(-512.0, 0, TownLayout.ROCKVILLE_Z - 8.7), Vector3(-330.0, 0, TownLayout.ROCKVILLE_Z - 8.7))
	_line(Vector3(TownLayout.ROCKVILLE_CROSS_X - 8.7, 0, -46.0), Vector3(TownLayout.ROCKVILLE_CROSS_X - 8.7, 0, 54.0))


# ================================================================ buildings
## Drainpipes, AC units, window boxes, hanging signs, rooftop plant, chimneys and icicles on every building.
func _facades() -> void:
	for b: Array in wb.env_buildings:
		var c: Vector3 = b[0]
		var s: Vector3 = b[1]
		var front: Vector3 = b[2]
		var sign_text: String = b[3]
		var h := s.y
		var faces := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
		for n: Vector3 in faces:
			var t := Vector3(absf(n.z), 0, absf(n.x))
			var half := (s.z if n.z != 0.0 else s.x) * 0.5
			var span := s.x if n.z != 0.0 else s.z
			var wall := c + n * half
			var yaw := atan2(n.x, n.z)
			var is_front := n.is_equal_approx(front)
			# drainpipe down one corner with an elbow and an ice lump
			var pipe: Vector3 = wall + t * (span * 0.5 - 0.35) + n * 0.12
			up("cyl", STEEL.lightened(0.15), pipe + Vector3(0, 0.25, 0), 0.13, h - 0.35)
			rod(STEEL.lightened(0.15), pipe + Vector3(0, 0.3, 0), pipe + n * 0.35 + Vector3(0, 0.08, 0), 0.13)
			ball(Color(0.72, 0.85, 0.95), pipe + n * 0.45 + Vector3(0, 0.1, 0), Vector3(0.45, 0.16, 0.45))
			# icicles under the eave
			var x := -span * 0.5 + 1.0
			while x < span * 0.5 - 0.8:
				if _rng.randf() < 0.55:
					var len := _rng.randf_range(0.15, 0.55)
					_add("cone", Color(0.8, 0.9, 1.0), Transform3D(Basis.from_scale(Vector3(0.09, -len, 0.09)).rotated(n, 0.0), wall + t * x + n * 0.43 + Vector3(0, h - 0.22 - len * 0.5, 0)))
				x += _rng.randf_range(0.35, 1.1)
			if not is_front:
				# blank walls: a utility cluster, AC units, a vent and a service door
				var k := _rng.randf_range(-0.3, 0.3) * span
				var a: Vector3 = wall + t * k + n * 0.07
				box(Color(0.45, 0.47, 0.5), a + Vector3(0, 1.45, 0), Vector3(0.55, 0.7, 0.12), yaw)
				up("cyl", STEEL, a + t * 0.45 + Vector3(0, 0.0, 0), 0.07, 3.2)
				ball(STEEL, a + t * 0.45 + Vector3(0, 1.5, 0), Vector3(0.3, 0.3, 0.14))
				if span > 9.0:
					var d: Vector3 = wall - t * (span * 0.24) + n * 0.05
					box(Color(0.3, 0.33, 0.36), d + Vector3(0, 1.1, 0), Vector3(1.05, 2.2, 0.08), yaw)
					box(YELLOW, d + n * 0.07 + t * 0.3 + Vector3(0, 1.1, 0), Vector3(0.08, 0.14, 0.06), yaw)
					box(STEEL, d + n * 0.3 + Vector3(0, 2.42, 0), Vector3(1.4, 0.07, 0.65), yaw)
					ball(SNOW, d + n * 0.3 + Vector3(0, 2.52, 0), Vector3(1.0, 0.2, 0.55))
					box(Color(1.0, 0.84, 0.5), d + n * 0.1 + Vector3(0, 2.62, 0), Vector3(0.22, 0.14, 0.1), yaw, 2)
				var y := 3.9
				var q := 0
				while y < h - 1.0 and q < 3:
					var u: Vector3 = wall + t * (span * _rng.randf_range(-0.32, 0.32)) + n * 0.28
					box(Color(0.66, 0.68, 0.7), u + Vector3(0, y - 1.25, 0), Vector3(0.82, 0.5, 0.44), yaw)
					_add("cyl", DARK, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.38, 0.04, 0.38)), u + n * 0.24 + Vector3(0, y - 1.25, 0)))
					ball(SNOW, u + Vector3(0, y - 0.98, 0), Vector3(0.7, 0.12, 0.4))
					y += 3.3
					q += 1
			elif sign_text != "":
				# blade sign on a bracket and window boxes with winter greenery by the door
				var e: Vector3 = wall - t * (span * 0.5 - 1.1)
				rod(DARK, e + Vector3(0, 3.35, 0), e + n * 1.15 + Vector3(0, 3.35, 0), 0.07)
				box(PAINT[_rng.randi() % PAINT.size()], e + n * 0.72 + Vector3(0, 2.92, 0), Vector3(0.09, 0.66, 0.8), yaw)
				box(WHITE, e + n * 0.72 + Vector3(0, 2.92, 0), Vector3(0.11, 0.2, 0.56), yaw)
				for sx in [-1.0, 1.0]:
					var wx: Vector3 = wall + t * (sx * span * 0.31) + n * 0.42
					box(WOOD, wx + Vector3(0, 0.34, 0), Vector3(1.5, 0.36, 0.4), yaw)
					for i in 5:
						var at := wx + t * (-0.56 + i * 0.28)
						up("cone", PINE[i % 4], at + Vector3(0, 0.5, 0), 0.3, 0.55 + 0.15 * (i % 2))
						ball(RED, at + n * 0.1 + Vector3(0, 0.62, 0), Vector3.ONE * 0.09)
					ball(SNOW, wx + Vector3(0, 0.55, 0), Vector3(1.3, 0.12, 0.34))
			else:
				for sx in [-1.0, 1.0]:
					var wx: Vector3 = wall + t * (sx * span * 0.34) + n * 0.6
					if _free(wx.x, wx.z, 0.1, 0.1) or true:
						bush(wx, 0.75)
		# rooftop plant: HVAC units with fans, ducts, vents, chimney and an antenna or dish
		var roof := h + 0.4
		for i in _rng.randi_range(2, 4):
			var at: Vector3 = c + Vector3(_rng.randf_range(-0.34, 0.34) * s.x, roof, _rng.randf_range(-0.34, 0.34) * s.z)
			box(Color(0.6, 0.63, 0.67), at + Vector3(0, 0.45, 0), Vector3(1.7, 0.9, 1.2), 0.0, 0)
			up("cyl", DARK, at + Vector3(-0.35, 0.9, 0), 0.6, 0.08)
			box(SNOW, at + Vector3(0.45, 0.93, 0), Vector3(0.7, 0.08, 1.1), 0.0, 1)
			rod(Color(0.55, 0.57, 0.6), at + Vector3(0.85, 0.35, 0), at + Vector3(1.7, 0.1, 0), 0.34, 0)
		for i in 3:
			var at: Vector3 = c + Vector3(_rng.randf_range(-0.42, 0.42) * s.x, roof, _rng.randf_range(-0.42, 0.42) * s.z)
			up("cyl", STEEL, at, 0.22, 0.6)
			up("cone", STEEL.darkened(0.2), at + Vector3(0, 0.6, 0), 0.42, 0.2)
		var ch: Vector3 = c + Vector3(s.x * 0.5 - 1.0, roof, -s.z * 0.5 + 1.0)
		box(Color(0.42, 0.2, 0.15), ch + Vector3(0, 0.8, 0), Vector3(0.8, 1.6, 0.8), 0.0, 0)
		box(SNOW, ch + Vector3(0, 1.66, 0), Vector3(0.9, 0.14, 0.9), 0.0, 0)
		for i in 3:   # still smoke puffs
			ball(Color(0.8, 0.82, 0.86), ch + Vector3(i * 0.35, 2.2 + i * 0.55, i * 0.15), Vector3.ONE * (0.45 + i * 0.22))
		var ant: Vector3 = c + Vector3(-s.x * 0.3, roof, s.z * 0.25)
		up("cyl", STEEL, ant, 0.07, 2.2, 0)
		for i in 3:
			box(STEEL, ant + Vector3(0, 1.3 + i * 0.35, 0), Vector3(0.9 - i * 0.2, 0.04, 0.04))


# ================================================================ street furniture
func hydrant(p: Vector3) -> void:
	up("cyl", RED, p, 0.34, 0.62)
	ball(RED, p + Vector3(0, 0.62, 0), Vector3(0.36, 0.26, 0.36))
	rod(YELLOW, p + Vector3(-0.27, 0.4, 0), p + Vector3(0.27, 0.4, 0), 0.13)
	ball(SNOW, p + Vector3(0, 0.76, 0), Vector3(0.24, 0.1, 0.24))


func bench(p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	for s in [-0.7, 0.7]:
		box(DARK, p + r * Vector3(s, 0.24, 0), Vector3(0.07, 0.48, 0.5), yaw)
		box(DARK, p + r * Vector3(s, 0.72, -0.24), Vector3(0.07, 0.55, 0.07), yaw)
	box(WOOD, p + Vector3(0, 0.52, 0), Vector3(1.7, 0.08, 0.52), yaw)
	for i in 2:
		box(WOOD, p + r * Vector3(0, 0.72 + i * 0.22, -0.28), Vector3(1.7, 0.16, 0.05), yaw)
	ball(SNOW, p + r * Vector3(0.35, 0.57, 0), Vector3(0.8, 0.1, 0.45))


func can(p: Vector3, c := GREEN) -> void:
	up("cyl", c, p, 0.56, 0.85)
	ball(c.darkened(0.25), p + Vector3(0, 0.85, 0), Vector3(0.62, 0.24, 0.62))
	ball(SNOW, p + Vector3(0, 0.98, 0), Vector3(0.4, 0.09, 0.4))


func newsbox(p: Vector3, yaw: float, c: Color) -> void:
	var r := Basis(Vector3.UP, yaw)
	up("cyl", STEEL, p, 0.12, 0.5)
	box(c, p + Vector3(0, 0.75, 0), Vector3(0.46, 0.52, 0.4), yaw)
	box(WHITE, p + r * Vector3(0, 0.82, 0.21), Vector3(0.32, 0.22, 0.02), yaw)
	ball(SNOW, p + Vector3(0, 1.02, 0), Vector3(0.42, 0.1, 0.36))


func shelter(p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	for x in [-1.5, 1.5]:
		for z in [-0.7, 0.7]:
			up("cyl", STEEL, p + r * Vector3(x, 0, z), 0.1, 2.35, 0)
	box(Color(0.5, 0.68, 0.76), p + r * Vector3(0, 1.3, -0.72), Vector3(2.9, 1.7, 0.04), yaw, 0)
	box(BLUE, p + Vector3(0, 2.4, 0), Vector3(3.4, 0.12, 1.8), yaw, 0)
	box(SNOW, p + Vector3(0, 2.53, 0), Vector3(3.3, 0.14, 1.7), yaw, 0)
	bench(p + r * Vector3(0, 0, -0.3), yaw)
	box(BLUE, p + r * Vector3(1.85, 2.0, 0.6), Vector3(0.45, 0.45, 0.06), yaw)
	_col(p + r * Vector3(0, 1.2, -0.72), Vector3(3.0, 2.4, 0.12) if absf(sin(yaw)) < 0.5 else Vector3(0.12, 2.4, 3.0))


func _street_furniture() -> void:
	# [x, z, yaw of the furniture facing the road]
	var runs: Array = []
	for x: float in WorldBuilder.X_LINES:
		for s in [-1.0, 1.0]:
			runs.append([Vector3(x + s * 8.2, 0.12, -82.0), Vector3(x + s * 8.2, 0.12, 58.0), -s * PI * 0.5])
	for z: float in WorldBuilder.Z_LINES:
		for s in [-1.0, 1.0]:
			runs.append([Vector3(-84.0, 0.12, z + s * 8.2), Vector3(84.0, 0.12, z + s * 8.2), 0.0 if s < 0.0 else PI])
	for s in [-1.0, 1.0]:
		runs.append([Vector3(TownLayout.BENTON_X + s * 8.0, 0.1, -86.0), Vector3(TownLayout.BENTON_X + s * 8.0, 0.1, 54.0), -s * PI * 0.5])
		runs.append([Vector3(-512.0, 0.06, TownLayout.ROCKVILLE_Z + s * 7.0), Vector3(-334.0, 0.06, TownLayout.ROCKVILLE_Z + s * 7.0), 0.0 if s < 0.0 else PI])
	var small: Array[Rect2] = []   # solids only: the road keep-outs are where this furniture belongs
	for o in _block:
		if o.size.x < 18.0 and o.size.y < 18.0:
			small.append(o)
	var kind := 0
	for run: Array in runs:
		var a: Vector3 = run[0]
		var b: Vector3 = run[1]
		var yaw: float = run[2]
		var len := a.distance_to(b)
		var t := _rng.randf_range(2.0, 9.0)
		while t < len:
			var p := a.lerp(b, t / len)
			t += _rng.randf_range(11.0, 19.0)
			var blocked := false
			for o in small:
				if o.intersects(Rect2(p.x - 1.6, p.z - 1.6, 3.2, 3.2)):
					blocked = true
					break
			for x: float in WorldBuilder.X_LINES:
				if absf(p.x - x) < 7.8 and absf(p.x) < 90.0 and p.z < 70.0:
					blocked = true
			for z: float in WorldBuilder.Z_LINES:
				if absf(p.z - z) < 7.8 and absf(p.x) < 90.0:
					blocked = true
			if p.x > 170.0 and (absf(p.z) < 9.0 or absf(p.z + 60.0) < 9.0):
				blocked = true
			if p.x < -300.0 and absf(p.x - TownLayout.ROCKVILLE_CROSS_X) < 9.0:
				blocked = true
			if blocked:
				continue
			kind += 1
			match kind % 7:
				0: hydrant(p)
				1:
					bench(p, yaw)
					can(p + Basis(Vector3.UP, yaw) * Vector3(1.35, 0, 0))
				2:
					newsbox(p, yaw, RED)
					newsbox(p + Basis(Vector3.UP, yaw) * Vector3(0.6, 0, 0), yaw, BLUE)
				3: can(p)
				4:
					box(BLUE, p + Vector3(0, 0.82, 0), Vector3(0.6, 0.85, 0.55), yaw)
					_add("cyl", BLUE, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.6, 0.55, 0.6)), p + Vector3(0, 1.25, 0)))
					up("box", DARK, p, 0.4, 0.4)
					ball(SNOW, p + Vector3(0, 1.56, 0), Vector3(0.45, 0.1, 0.4))
				5:   # bike frozen to a post
					var r := Basis(Vector3.UP, yaw)
					for k in [-0.5, 0.5]:
						var w := p + r * Vector3(k, 0.34, 0)
						for i in 8:
							rod(DARK, w + r * Vector3(cos(i * TAU / 8.0), sin(i * TAU / 8.0), 0) * 0.32, w + r * Vector3(cos((i + 1) * TAU / 8.0), sin((i + 1) * TAU / 8.0), 0) * 0.32, 0.05)
						rod(RED, w, p + r * Vector3(0, 0.62, 0), 0.05)
					rod(RED, p + r * Vector3(-0.5, 0.34, 0), p + r * Vector3(0.5, 0.34, 0), 0.05)
					up("cyl", STEEL, p + r * Vector3(0, 0, -0.2), 0.08, 1.1)
				_:
					bush(p, 0.8)
	shelter(Vector3(-24.0, 0.12, -8.3), 0.0)
	shelter(Vector3(33.0, 0.12, 8.3), PI)
	shelter(Vector3(-494.0, 0.06, TownLayout.ROCKVILLE_Z + 8.4), PI)


# ================================================================ yards
func fence(a: Vector3, b: Vector3, c := WHITE, collide := true) -> void:
	var len := a.distance_to(b)
	var n := maxi(1, int(len / 0.42))
	var v := (b - a) / len
	var yaw := atan2(-v.z, v.x)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		box(c, p + Vector3(0, 0.5, 0), Vector3(0.12, 1.0, 0.045), yaw)
		up("cone", c, p + Vector3(0, 1.0, 0), 0.16, 0.14)
	for h in [0.3, 0.78]:
		rod(c.darkened(0.15), a + Vector3(0, h, 0), b + Vector3(0, h, 0), 0.07)
	rod(SNOW, a + Vector3(0, 0.04, 0), b + Vector3(0, 0.04, 0), 0.26)
	if collide:
		var m := (a + b) * 0.5
		_col(m + Vector3(0, 0.55, 0), Vector3(maxf(absf(b.x - a.x), 0.15), 1.1, maxf(absf(b.z - a.z), 0.15)))


func woodpile(p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	var along := r * Vector3(0, 0, 0.3)
	for row in 3:
		for i in 6 - row:
			var at := p + r * Vector3((i - (5 - row) * 0.5) * 0.3, 0.16 + row * 0.26, 0)
			rod(WOOD if (i + row) % 2 == 0 else WOOD_D, at - along, at + along, 0.29)
			rod(Color(0.72, 0.56, 0.36), at - along * 1.04, at - along * 1.01, 0.2)
			rod(Color(0.72, 0.56, 0.36), at + along * 1.01, at + along * 1.04, 0.2)
	for s in [-0.95, 0.95]:
		up("cyl", STEEL, p + r * Vector3(s, 0, 0), 0.08, 0.95)
	box(SNOW, p + Vector3(0, 0.9, 0), Vector3(0.9, 0.12, 0.62), yaw)


func snowblower(p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	box(ORANGE, p + r * Vector3(0, 0.42, 0), Vector3(0.6, 0.38, 0.6), yaw)
	ball(DARK, p + r * Vector3(0, 0.68, -0.06), Vector3(0.38, 0.3, 0.38))
	rod(STEEL, p + r * Vector3(-0.45, 0.3, 0.46), p + r * Vector3(0.45, 0.3, 0.46), 0.3)
	box(ORANGE, p + r * Vector3(0, 0.34, 0.54), Vector3(1.0, 0.48, 0.1), yaw)
	rod(ORANGE, p + r * Vector3(0.15, 0.6, 0.35), p + r * Vector3(0.25, 1.05, 0.55), 0.16)
	for s in [-0.34, 0.34]:
		rod(DARK, p + r * Vector3(s - 0.07, 0.2, -0.16), p + r * Vector3(s + 0.07, 0.2, -0.16), 0.4)
		rod(DARK, p + r * Vector3(s * 0.8, 0.5, -0.25), p + r * Vector3(s * 0.8, 1.05, -0.85), 0.06)


func shed(p: Vector3, yaw: float, wall: Color) -> void:
	var r := Basis(Vector3.UP, yaw)
	box(wall, p + Vector3(0, 1.1, 0), Vector3(3.0, 2.2, 2.4), yaw, 0)
	_add("prism", Color(0.24, 0.25, 0.3), Transform3D(r * Basis.from_scale(Vector3(3.4, 0.95, 2.7)), p + Vector3(0, 2.67, 0)), 0)
	_add("prism", SNOW, Transform3D(r * Basis.from_scale(Vector3(3.2, 0.9, 2.9)), p + Vector3(0, 2.76, 0)), 0)
	box(wall.darkened(0.35), p + r * Vector3(-0.5, 0.9, 1.22), Vector3(0.9, 1.8, 0.06), yaw)
	box(WHITE, p + r * Vector3(0.75, 1.35, 1.22), Vector3(0.75, 0.65, 0.05), yaw)
	box(Color(1.0, 0.82, 0.46), p + r * Vector3(0.75, 1.35, 1.26), Vector3(0.62, 0.52, 0.02), yaw, 2)
	box(WHITE, p + r * Vector3(0.75, 1.35, 1.285), Vector3(0.05, 0.52, 0.02), yaw)
	for sx in [-1.5, 1.5]:
		for sz in [-1.2, 1.2]:
			box(WHITE, p + r * Vector3(sx, 1.1, sz), Vector3(0.14, 2.2, 0.14), yaw)
	# shovel and skis leaning by the door
	rod(WOOD, p + r * Vector3(-1.15, 0.1, 1.6), p + r * Vector3(-1.15, 1.45, 1.25), 0.07)
	box(RED, p + r * Vector3(-1.15, 0.16, 1.62), Vector3(0.36, 0.3, 0.07), yaw)
	for s in [0.05, 0.22]:
		rod(BLUE, p + r * Vector3(0.0 + s, 0.05, 1.45), p + r * Vector3(0.0 + s, 1.9, 1.24), 0.07)
	drift(p + r * Vector3(1.5, 0, 0.6), 1.3, 0.35, 1.8, yaw)
	_col(p + Vector3(0, 1.2, 0), Vector3(3.1, 2.4, 2.5) if absf(sin(yaw)) < 0.5 else Vector3(2.5, 2.4, 3.1))


func porch(p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	# low deck (walkable height, no collider), side rails, posts and a snowy roof over the door
	box(WOOD, p + r * Vector3(0, 0.09, 0.75), Vector3(2.8, 0.1, 1.5), yaw)
	box(WOOD_D, p + r * Vector3(0, 0.04, 1.7), Vector3(1.6, 0.07, 0.4), yaw)
	for s in [-1.32, 1.32]:
		up("cyl", WHITE, p + r * Vector3(s, 0.1, 1.42), 0.12, 2.4, 0)
		rod(WHITE, p + r * Vector3(s, 0.95, 0.1), p + r * Vector3(s, 0.95, 1.42), 0.08)
		for i in 4:
			up("cyl", WHITE, p + r * Vector3(s, 0.1, 0.35 + i * 0.28), 0.05, 0.86)
	box(Color(0.24, 0.25, 0.3), p + r * Vector3(0, 2.55, 0.75), Vector3(3.1, 0.12, 1.75), yaw, 0)
	box(SNOW, p + r * Vector3(0, 2.68, 0.75), Vector3(3.0, 0.13, 1.65), yaw, 0)
	box(Color(0.2, 0.16, 0.14), p + r * Vector3(0, 0.15, 0.45), Vector3(0.9, 0.02, 0.55), yaw)
	up("cyl", Color(0.55, 0.24, 0.16), p + r * Vector3(1.0, 0.14, 0.4), 0.34, 0.34)
	up("cone", PINE[1], p + r * Vector3(1.0, 0.46, 0.4), 0.38, 0.8)
	# wreath on the wall beside the door
	for i in 9:
		var a := i * TAU / 9.0
		ball(PINE[i % 4], p + r * Vector3(-0.95 + cos(a) * 0.24, 1.75 + sin(a) * 0.24, 0.09), Vector3.ONE * 0.17)
	ball(RED, p + r * Vector3(-0.95, 1.52, 0.15), Vector3(0.22, 0.14, 0.08))


func _clutter(p: Vector3, kind: int) -> void:
	match kind % 8:
		0:   # tyre stack
			for i in 3:
				up("cyl", DARK, p + Vector3(0, i * 0.22, 0), 0.85, 0.2)
				up("cyl", STEEL, p + Vector3(0, i * 0.22 + 0.2, 0), 0.4, 0.012)
			ball(SNOW, p + Vector3(0, 0.68, 0), Vector3(0.7, 0.14, 0.7))
		1:   # sled and kids' saucer
			box(RED, p + Vector3(0, 0.22, 0), Vector3(1.2, 0.07, 0.45), 0.5)
			for s in [-0.2, 0.2]:
				rod(STEEL, p + Vector3(-0.55, 0.06, s - 0.28), p + Vector3(0.55, 0.06, s + 0.32), 0.05)
			ball(BLUE, p + Vector3(0.9, 0.1, 0.5), Vector3(0.75, 0.14, 0.75))
		2:
			snowblower(p, _rng.randf() * TAU)
		3:
			can(p)
			can(p + Vector3(0.7, 0, 0.1), BLUE)
			ball(Color(0.12, 0.12, 0.13), p + Vector3(-0.6, 0.24, 0.3), Vector3(0.6, 0.5, 0.55))
		4:   # snowman
			ball(SNOW, p + Vector3(0, 0.45, 0), Vector3(0.95, 0.9, 0.95))
			ball(SNOW, p + Vector3(0, 1.15, 0), Vector3(0.7, 0.66, 0.7))
			ball(SNOW, p + Vector3(0, 1.66, 0), Vector3(0.46, 0.46, 0.46))
			up("cyl", DARK, p + Vector3(0, 1.84, 0), 0.34, 0.24)
			rod(ORANGE, p + Vector3(0, 1.67, 0.2), p + Vector3(0, 1.65, 0.45), 0.07, 1, "taper")
			box(RED, p + Vector3(0, 1.43, 0), Vector3(0.52, 0.09, 0.52), 0.4)
			for s in [-1.0, 1.0]:
				rod(WOOD_D, p + Vector3(s * 0.3, 1.2, 0), p + Vector3(s * 0.95, 1.55, 0.1), 0.05)
		5:   # pallets and crates
			for i in 3:
				box(WOOD, p + Vector3(0, 0.08 + i * 0.17, 0), Vector3(1.2, 0.11, 1.0), i * 0.08)
			box(WOOD_D, p + Vector3(0.1, 0.78, 0), Vector3(0.7, 0.55, 0.6), 0.3)
			ball(SNOW, p + Vector3(0.1, 1.08, 0), Vector3(0.66, 0.13, 0.55))
		6:   # oil barrels and a propane tank
			for i in 3:
				var at := p + Vector3([0.0, 0.66, 0.3][i], 0, [0.0, 0.1, 0.62][i])
				up("cyl", [BLUE, RED, STEEL][i], at, 0.58, 0.9)
				ball(SNOW, at + Vector3(0, 0.93, 0), Vector3(0.46, 0.1, 0.46))
		_:   # propane grill under a cover
			box(DARK, p + Vector3(0, 0.6, 0), Vector3(0.9, 0.55, 0.55))
			ball(DARK, p + Vector3(0, 0.88, 0), Vector3(0.92, 0.45, 0.57))
			for s in [-0.36, 0.36]:
				up("cyl", STEEL, p + Vector3(s, 0, 0), 0.07, 0.36)
			ball(SNOW, p + Vector3(0, 1.12, 0), Vector3(0.7, 0.14, 0.4))


## Rockville homes: porch, fenced back yard, shed or woodpile, clothesline and clutter.
func _yards() -> void:
	var i := 0
	for h: Array in wb.env_houses:
		var pos: Vector3 = h[0]
		var yaw: float = h[1]
		var gs: float = h[2]
		var rot := Basis(Vector3.UP, yaw)
		porch(pos + rot * Vector3(0, 0, 3.52), yaw)
		for x in [-3.0, -2.2, 2.2, 3.0]:
			bush(pos + rot * Vector3(x, 0, 4.1), 0.6)
		var back: Vector3 = pos + rot * Vector3(0, 0, -7.8)
		if _free(back.x, back.z, 8.0, 5.0):
			shed(pos + rot * Vector3(-gs * 2.4, 0, -8.0), yaw, PAINT[i % PAINT.size()])
			woodpile(pos + rot * Vector3(gs * 1.2, 0, -7.0), yaw)
			_clutter(pos + rot * Vector3(gs * 3.6, 0, -7.6), i)
			fence(pos + rot * Vector3(-5.2, 0, -10.6), pos + rot * Vector3(5.2, 0, -10.6))
			fence(pos + rot * Vector3(-5.2, 0, -10.6), pos + rot * Vector3(-5.2, 0, -3.5))
			_claim(back.x, back.z, 9.0, 7.0)
		else:
			woodpile(pos + rot * Vector3(-gs * 4.5, 0, -1.0), yaw + PI * 0.5)
		# side yard: AC unit / oil tank and something left out
		var side: Vector3 = pos + rot * Vector3(-gs * 4.6, 0, 1.6)
		_clutter(side, i + 3)
		i += 1


# ================================================================ empty ground
## Fill every free plot with one purposeful little scene.
func _vignette(c: Vector3, k: int) -> void:
	var yaw := float(_rng.randi() % 4) * PI * 0.5
	var r := Basis(Vector3.UP, yaw)
	match k % 8:
		0:   # pine and birch grove
			pine(c + Vector3(-1.6, 0, -1.2), _rng.randf_range(0.95, 1.35))
			pine(c + Vector3(1.7, 0, 1.0), _rng.randf_range(0.7, 1.0))
			birch(c + Vector3(1.4, 0, -1.8), _rng.randf_range(0.85, 1.15))
			bush(c + Vector3(-1.2, 0, 1.8))
			drift(c + Vector3(0, 0, 0.4), 2.6, 0.22, 1.8, yaw)
		1:   # backyard shed
			shed(c + r * Vector3(-0.6, 0, -0.8), yaw, PAINT[_rng.randi() % PAINT.size()])
			woodpile(c + r * Vector3(1.9, 0, 0.6), yaw + PI * 0.5)
			_clutter(c + r * Vector3(-1.6, 0, 1.9), _rng.randi())
		2:   # parked toys: snowmobile trailer corner with fence
			fence(c + r * Vector3(-3.0, 0, -2.6), c + r * Vector3(3.0, 0, -2.6), WOOD)
			_snowmobile(c + r * Vector3(-0.8, 0, 0), yaw + 0.3)
			_clutter(c + r * Vector3(1.8, 0, -0.8), 0)
			_clutter(c + r * Vector3(1.7, 0, 1.4), 6)
		3:   # picnic spot
			box(WOOD, c + Vector3(0, 0.76, 0), Vector3(2.0, 0.1, 0.9), yaw)
			for s in [-0.75, 0.75]:
				box(WOOD, c + r * Vector3(0, 0.46, s), Vector3(2.0, 0.08, 0.34), yaw)
				box(SNOW, c + r * Vector3(0.3, 0.53, s), Vector3(1.2, 0.05, 0.3), yaw)
			for s in [-0.75, 0.75]:
				rod(STEEL, c + r * Vector3(s, 0, -0.9), c + r * Vector3(s, 0.76, -0.2), 0.08)
				rod(STEEL, c + r * Vector3(s, 0, 0.9), c + r * Vector3(s, 0.76, 0.2), 0.08)
			box(SNOW, c + Vector3(0, 0.85, 0), Vector3(1.7, 0.08, 0.75), yaw)
			birch(c + r * Vector3(2.4, 0, -1.6), 1.0)
			can(c + r * Vector3(-2.0, 0, 0.8))
			_col(c + Vector3(0, 0.45, 0), Vector3(2.0, 0.9, 1.9) if absf(sin(yaw)) < 0.5 else Vector3(1.9, 0.9, 2.0))
		4:   # work yard: dumpster, pallets, barrels
			_dumpster(c + r * Vector3(-1.0, 0, -0.8), yaw)
			_clutter(c + r * Vector3(1.7, 0, -0.4), 5)
			_clutter(c + r * Vector3(0.6, 0, 1.6), 6)
			drift(c + r * Vector3(-2.2, 0, 1.3), 2.2, 0.55, 1.7, yaw)
		5:   # front-yard fun
			_clutter(c + Vector3(-1.0, 0, 0), 4)
			_clutter(c + Vector3(1.6, 0, 0.8), 1)
			for s in [-1.0, 1.0]:   # swing set
				rod(RED, c + Vector3(s * 1.6, 0, -2.6), c + Vector3(s * 1.3, 2.2, -2.0), 0.1)
				rod(RED, c + Vector3(s * 1.6, 0, -1.4), c + Vector3(s * 1.3, 2.2, -2.0), 0.1)
			rod(RED, c + Vector3(-1.4, 2.2, -2.0), c + Vector3(1.4, 2.2, -2.0), 0.1)
			for s in [-0.5, 0.5]:
				rod(STEEL, c + Vector3(s - 0.2, 2.2, -2.0), c + Vector3(s - 0.2, 0.7, -2.0), 0.025)
				rod(STEEL, c + Vector3(s + 0.2, 2.2, -2.0), c + Vector3(s + 0.2, 0.7, -2.0), 0.025)
				box(YELLOW, c + Vector3(s, 0.68, -2.0), Vector3(0.5, 0.06, 0.22))
		6:   # woodlot
			woodpile(c + r * Vector3(-1.2, 0, 0.4), yaw)
			up("cyl", WOOD_D, c + r * Vector3(0.9, 0, 0.8), 0.7, 0.45)
			rod(WOOD, c + r * Vector3(0.9, 0.45, 0.8), c + r * Vector3(1.3, 1.1, 0.9), 0.07)
			box(STEEL, c + r * Vector3(0.93, 0.55, 0.8), Vector3(0.24, 0.16, 0.06), yaw)
			pine(c + r * Vector3(1.6, 0, -1.6), _rng.randf_range(0.9, 1.3))
			birch(c + r * Vector3(-2.0, 0, -1.8), 0.9)
		_:   # billboard or yard sign in the open
			for s in [-1.4, 1.4]:
				up("cyl", WOOD_D, c + r * Vector3(s, 0, 0), 0.22, 2.4, 0)
			box(PAINT[_rng.randi() % PAINT.size()], c + Vector3(0, 2.7, 0), Vector3(3.8, 1.5, 0.12), yaw, 0)
			for i in 3:
				box(WHITE, c + r * Vector3(-0.3 + i * 0.15, 3.05 - i * 0.38, 0.08), Vector3(2.4 - i * 0.5, 0.2, 0.02), yaw)
			box(SNOW, c + Vector3(0, 3.5, 0), Vector3(3.9, 0.12, 0.24), yaw, 0)
			bush(c + Vector3(1.0, 0, 1.2))
			bush(c + Vector3(-1.4, 0, 0.9))
			_col(c + Vector3(0, 1.2, 0), Vector3(3.0, 2.4, 0.3) if absf(sin(yaw)) < 0.5 else Vector3(0.3, 2.4, 3.0))


func _snowmobile(p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	var body: Color = [RED, BLUE, GREEN, ORANGE][_rng.randi() % 4]
	box(DARK, p + r * Vector3(0, 0.26, -0.35), Vector3(0.5, 0.3, 1.4), yaw)
	ball(body, p + r * Vector3(0, 0.55, 0.4), Vector3(0.75, 0.55, 1.2))
	box(DARK, p + r * Vector3(0, 0.62, -0.45), Vector3(0.36, 0.2, 0.9), yaw)
	box(Color(0.6, 0.75, 0.85), p + r * Vector3(0, 0.95, 0.45), Vector3(0.5, 0.35, 0.05), yaw)
	rod(DARK, p + r * Vector3(-0.38, 0.92, 0.22), p + r * Vector3(0.38, 0.92, 0.22), 0.06)
	for s in [-0.34, 0.34]:
		rod(STEEL, p + r * Vector3(s, 0.08, 0.3), p + r * Vector3(s, 0.08, 1.35), 0.09)
		rod(STEEL, p + r * Vector3(s, 0.08, 1.35), p + r * Vector3(s, 0.3, 1.55), 0.08)
		rod(STEEL, p + r * Vector3(s, 0.08, 0.75), p + r * Vector3(s * 0.5, 0.45, 0.65), 0.07)
	_col(p + Vector3(0, 0.5, 0), Vector3(1.3, 1.0, 1.3))


func _dumpster(p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	box(GREEN, p + Vector3(0, 0.72, 0), Vector3(2.2, 1.1, 1.2), yaw)
	box(DARK, p + r * Vector3(-0.55, 1.33, 0), Vector3(1.06, 0.09, 1.25), yaw)
	box(SNOW, p + r * Vector3(0.55, 1.34, 0), Vector3(1.06, 0.14, 1.2), yaw)
	for i in 4:
		box(GREEN.darkened(0.3), p + r * Vector3(-0.75 + i * 0.5, 0.72, 0.62), Vector3(0.08, 1.0, 0.04), yaw)
	for sx in [-0.95, 0.95]:
		for sz in [-0.45, 0.45]:
			ball(DARK, p + r * Vector3(sx, 0.1, sz), Vector3.ONE * 0.2)
	_col(p + Vector3(0, 0.7, 0), Vector3(2.3, 1.4, 1.3) if absf(sin(yaw)) < 0.5 else Vector3(1.3, 1.4, 2.3))


func _plots(x0: float, x1: float, z0: float, z1: float, step: float, chance: float) -> void:
	var k := _rng.randi() % 8
	var z := z0 + step * 0.5
	while z < z1:
		var x := x0 + step * 0.5
		while x < x1:
			var c := Vector3(x + _rng.randf_range(-1.0, 1.0), 0.08, z + _rng.randf_range(-1.0, 1.0))
			if _rng.randf() < chance:
				if _free(c.x, c.z, 5.2, 5.2):
					k += 3 if _rng.randf() < 0.8 else 1
					_vignette(c, k)
					_claim(c.x, c.z, 5.0, 5.0)
				elif _free(c.x, c.z, 2.4, 2.4):
					match _rng.randi() % 4:
						0: pine(c, _rng.randf_range(0.6, 0.9))
						1: _clutter(c, _rng.randi())
						2: bush(c, 1.1)
						_: drift(c, 2.2, 0.35, 1.6, _rng.randf() * TAU)
					_claim(c.x, c.z, 2.2, 2.2)
			x += step
		z += step


func _vignettes() -> void:
	_plots(-96.0, 90.0, -96.0, 62.0, 5.6, 0.95)      # St. Cloud blocks
	_plots(92.0, 103.0, -96.0, 66.0, 5.6, 0.9)       # East St. Cloud
	_plots(156.0, 177.0, -96.0, 66.0, 7.5, 0.85)     # Sauk Rapids river side
	_plots(196.0, 254.0, -96.0, 66.0, 8.0, 0.9)      # behind the storefronts
	_plots(-528.0, -324.0, -52.0, 62.0, 9.0, 0.8)    # Rockville
	_plots(-320.0, -100.0, -46.0, 56.0, 14.0, 0.65)  # highway 23 roadside


## Belts of trees, field fences and drifts across the open country and along the map edge.
func _forests() -> void:
	var zones := [
		[-556.0, -324.0, -94.0, -56.0, 110], [-556.0, -444.0, 64.0, 66.0, 12], [-430.0, -324.0, 62.0, 66.0, 10],
		[-320.0, -100.0, -94.0, -48.0, 110], [-320.0, -100.0, 44.0, 64.0, 60], [-556.0, -528.0, -52.0, 62.0, 30],
		[-96.0, 100.0, -95.0, -91.0, 36], [232.0, 253.0, -95.0, 66.0, 60], [-96.0, -92.0, -86.0, 62.0, 24],
		[156.0, 252.0, 68.0, 95.0, 45]]
	for zone: Array in zones:
		var made := 0
		var tries := 0
		while made < int(zone[4]) and tries < int(zone[4]) * 6:
			tries += 1
			var p := Vector3(_rng.randf_range(zone[0], zone[1]), 0.0, _rng.randf_range(zone[2], zone[3]))
			if not _free(p.x, p.z, 1.8, 1.8):
				continue
			made += 1
			if _rng.randf() < 0.74:
				pine(p, _rng.randf_range(0.75, 1.5), made % 3 == 0)
			else:
				birch(p, _rng.randf_range(0.8, 1.25), false)
			_claim(p.x, p.z, 1.6, 1.6)
			if made % 4 == 0:
				drift(p + Vector3(1.6, 0, 0.8), _rng.randf_range(2.5, 5.0), 0.3, _rng.randf_range(1.5, 2.5), _rng.randf() * 3.0)
	# post-and-wire field fences along Highway 23
	for z in [-15.0, 15.0]:
		var x := -316.0
		var prev := Vector3.INF
		while x < -102.0:
			var p := Vector3(x, 0, z)
			if _free(p.x, p.z, 0.4, 0.4):
				up("cyl", WOOD_D, p, 0.16, 1.15)
				ball(SNOW, p + Vector3(0, 1.17, 0), Vector3(0.2, 0.1, 0.2))
				if prev != Vector3.INF:
					for h in [0.55, 0.95]:
						rod(STEEL, prev + Vector3(0, h, 0), p + Vector3(0, h, 0), 0.025, 1, "box")
				prev = p
			else:
				prev = Vector3.INF
			x += 3.0


# ================================================================ water
func fish_house(p: Vector3, yaw: float, c: Color) -> void:
	var r := Basis(Vector3.UP, yaw)
	for s in [-0.8, 0.8]:
		rod(WOOD_D, p + r * Vector3(s, 0.08, -1.3), p + r * Vector3(s, 0.08, 1.4), 0.12)
	box(c, p + Vector3(0, 1.1, 0), Vector3(2.0, 1.9, 2.2), yaw, 0)
	_add("prism", Color(0.22, 0.22, 0.26), Transform3D(r * Basis.from_scale(Vector3(2.3, 0.6, 2.4)), p + Vector3(0, 2.35, 0)), 0)
	_add("prism", SNOW, Transform3D(r * Basis.from_scale(Vector3(2.1, 0.56, 2.55)), p + Vector3(0, 2.42, 0)), 0)
	box(c.darkened(0.35), p + r * Vector3(-0.3, 0.95, 1.12), Vector3(0.7, 1.55, 0.05), yaw)
	box(Color(1.0, 0.82, 0.46), p + r * Vector3(0.55, 1.4, 1.12), Vector3(0.45, 0.4, 0.05), yaw, 2)
	up("cyl", STEEL, p + r * Vector3(0.6, 2.2, -0.5), 0.16, 0.9, 0)
	for i in 3:
		ball(Color(0.8, 0.82, 0.86), p + r * Vector3(0.6 + i * 0.3, 3.3 + i * 0.5, -0.5), Vector3.ONE * (0.35 + i * 0.18))
	# hole, auger, bucket, tip-up
	var h := p + r * Vector3(1.7, 0, 1.3)
	up("cyl", Color(0.08, 0.14, 0.22), h, 0.34, 0.1)
	rod(RED, p + r * Vector3(1.3, 0.05, 0.4), p + r * Vector3(1.4, 1.25, 0.35), 0.07)
	box(ORANGE, p + r * Vector3(1.41, 1.3, 0.35), Vector3(0.24, 0.2, 0.2), yaw)
	up("cyl", WHITE, p + r * Vector3(1.8, 0.05, 0.6), 0.36, 0.4)
	rod(WOOD, h + Vector3(0.3, 0.1, 0.2), h + Vector3(0.3, 0.55, 0.2), 0.04)
	box(RED, h + Vector3(0.38, 0.55, 0.2), Vector3(0.18, 0.12, 0.01), yaw)
	_col(p + Vector3(0, 1.2, 0), Vector3(2.1, 2.4, 2.3) if absf(sin(yaw)) < 0.5 else Vector3(2.3, 2.4, 2.1))


func _river_ice() -> void:
	var k := 0
	var spots: Array = []
	for x in [-505.0, -468.0, -431.0, -398.0, -250.0, -205.0, -58.0, -33.0, 12.0, 47.0, 74.0]:
		spots.append(Vector3(x, 0.1, _rng.randf_range(75.0, 90.0)))
	for z in [-86.0, -42.0, -26.0, 22.0, 40.0, 56.0]:
		spots.append(Vector3(_rng.randf_range(124.0, 130.0), 0.1, z))
	for p: Vector3 in spots:
		fish_house(p, _rng.randf() * TAU, PAINT[k % PAINT.size()])
		if k % 3 == 0:
			_snowmobile(p + Vector3(3.6, 0, -1.5), _rng.randf() * TAU)
		elif k % 3 == 1:
			_clutter(p + Vector3(-3.0, 0, 1.0), 6)
		k += 1
	# dock posts and dead reeds along the south bank
	var x := -540.0
	while x < 150.0:
		for i in 5:
			var at := Vector3(x + _rng.randf_range(-1.2, 1.2), 0.05, 70.0 + _rng.randf_range(0.0, 1.6))
			rod(Color(0.66, 0.55, 0.32), at, at + Vector3(_rng.randf_range(-0.2, 0.2), _rng.randf_range(0.5, 1.1), 0.05), 0.04, 1, "box")
		drift(Vector3(x + 3.0, 0.05, 69.6), 3.4, 0.25, 1.2)
		x += _rng.randf_range(6.0, 11.0)


# ================================================================ fine detail
# Runs last with its own RNG and claims nothing, so the placement above (and server/map.json) never shifts.
# Visual only: no colliders, nothing inside a doorway or standing in a road.
var _fine := RandomNumberGenerator.new()
const SEGMENTS := ["abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abfgcd"]
const SEG := {"a": [0.0, 0.07, true], "b": [0.035, 0.035, false], "c": [0.035, -0.035, false], "d": [0.0, -0.07, true],
	"e": [-0.035, -0.035, false], "f": [-0.035, 0.035, false], "g": [0.0, 0.0, true]}


func _fine_detail() -> void:
	_fine.seed = 1222
	for b: Array in wb.env_buildings:
		_building_trim(b[0], b[1], b[2], b[3])
	for h: Array in wb.env_houses:
		_house_trim(h[0], h[1], h[2])
	_street_detail()


func _icicles(a: Vector3, b: Vector3, longest: float) -> void:
	var span := a.distance_to(b)
	var x := _fine.randf_range(0.1, 0.4)
	while x < span:
		var len := _fine.randf_range(0.08, longest)
		_add("cone", Color(0.8, 0.9, 1.0), Transform3D(Basis.from_scale(Vector3(0.06, -len, 0.06)), a.lerp(b, x / span) - Vector3(0, len * 0.5, 0)))
		x += _fine.randf_range(0.18, 0.6)


## Wall lamp on a curved bracket; `at` is on the wall, `n` points out of it.
func _lamp_arm(at: Vector3, n: Vector3, reach: float) -> void:
	rod(DARK, at, at + n * reach * 0.6 + Vector3(0, 0.16, 0), 0.045)
	rod(DARK, at + n * reach * 0.6 + Vector3(0, 0.16, 0), at + n * reach + Vector3(0, 0.02, 0), 0.045)
	up("cone", DARK, at + n * reach + Vector3(0, -0.12, 0), 0.34, 0.16)
	ball(Color(1.0, 0.86, 0.55), at + n * reach + Vector3(0, -0.13, 0), Vector3(0.15, 0.11, 0.15), 2)


func _building_trim(c: Vector3, s: Vector3, front: Vector3, sign_text: String) -> void:
	var h := s.y
	for n: Vector3 in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var t := Vector3(absf(n.z), 0, absf(n.x))
		var half := (s.z if n.z != 0.0 else s.x) * 0.5
		var span := s.x if n.z != 0.0 else s.z
		var wall := c + n * half
		# gutter under the roof edge
		var g := wall + n * 0.4 + Vector3(0, h - 0.17, 0)
		rod(STEEL, g - t * span * 0.5, g + t * span * 0.5, 0.13)
		if not n.is_equal_approx(front):
			if span > 9.0:
				_lamp_arm(wall + t * (span * 0.28) + Vector3(0, 3.0, 0), n, 0.55)
			continue
		if sign_text == "":
			continue
		# icicles along the awning's lip, above head height
		var aw := minf(span * 0.5, 9.0)
		var lip := wall + n * 1.53 + Vector3(0, 2.6, 0)
		_icicles(lip - t * aw * 0.5, lip + t * aw * 0.5, 0.28)
		# gooseneck lamps over the sign board
		var top := 3.85 + 1.5 + sign_text.count("\n") * 0.9 + 0.3
		if top < h - 0.7:
			var w: float = wb.sign_board_width(sign_text, span)
			for k in [-0.34, 0.0, 0.34]:
				_lamp_arm(wall + t * (w * k) + Vector3(0, top, 0), n, 0.8)
		# entry mat and spilled ice melt on the stoop (flat, walk-over)
		box(DARK.lightened(0.12), wall + n * 0.55 + Vector3(0, 0.15, 0), Vector3(1.4, 0.015, 0.55), atan2(n.x, n.z))
		for i in 14:
			box(Color(0.7, 0.8, 0.9), wall + n * _fine.randf_range(0.2, 1.4) + t * _fine.randf_range(-1.5, 1.5) + Vector3(0, 0.15, 0),
				Vector3(0.05, 0.02, 0.05), _fine.randf() * 3.0)
	# roof: satellite dish and a long duct run
	var roof := c + Vector3(0, h + 0.4, 0)
	var at := roof + Vector3(s.x * 0.3, 0, s.z * 0.28)
	up("cyl", STEEL, at, 0.08, 0.7)
	_add("cyl", WHITE, Transform3D(Basis(Vector3.RIGHT, 0.9) * Basis.from_scale(Vector3(0.8, 0.07, 0.8)), at + Vector3(0, 0.8, 0)))
	var z := -s.z * 0.34
	box(Color(0.55, 0.57, 0.6), roof + Vector3(0, 0.2, z), Vector3(s.x * 0.6, 0.3, 0.4))
	box(SNOW, roof + Vector3(0, 0.39, z), Vector3(s.x * 0.58, 0.08, 0.34))


func _digits(at: Vector3, yaw: float, number: int) -> void:
	var r := Basis(Vector3.UP, yaw)
	box(DARK, at, Vector3(0.46, 0.24, 0.02), yaw)
	var text := str(number)
	for i in text.length():
		var x := (i - (text.length() - 1) * 0.5) * 0.13
		for key: String in SEGMENTS[int(text[i])]:
			var g: Array = SEG[key]
			box(WHITE, at + r * Vector3(x + g[0], g[1], 0.02), Vector3(0.08, 0.018, 0.012) if g[2] else Vector3(0.018, 0.075, 0.012), yaw)


## Rockville homes (8 x 7 m, front at local +Z): shutters, sills, gutters, icicles, house number, mat.
func _house_trim(pos: Vector3, yaw: float, gs: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	var paint: Color = [GREEN, BLUE, RED, WOOD_D][_fine.randi() % 4]
	var windows := [[Vector3(-2.5, 1.9, 3.53), yaw], [Vector3(2.5, 1.9, 3.53), yaw], [Vector3(-gs * 4.03, 1.9, 0), yaw - gs * PI * 0.5]]
	for w: Array in windows:
		var p: Vector3 = pos + r * (w[0] as Vector3)
		var ang: float = w[1]
		var q := Basis(Vector3.UP, ang)
		for s in [-0.9, 0.9]:
			box(paint, p + q * Vector3(s, 0, 0.04), Vector3(0.4, 1.75, 0.07), ang)
			for i in 5:
				box(paint.lightened(0.18), p + q * Vector3(s, -0.6 + i * 0.3, 0.085), Vector3(0.3, 0.05, 0.02), ang)
		box(WHITE, p + q * Vector3(0, 0.92, 0.07), Vector3(1.5, 0.12, 0.14), ang)
		box(WHITE, p + q * Vector3(0, -0.92, 0.09), Vector3(1.5, 0.1, 0.2), ang)
		box(SNOW, p + q * Vector3(0, -0.83, 0.1), Vector3(1.4, 0.08, 0.17), ang)
	for z in [3.96, -3.96]:
		rod(WHITE, pos + r * Vector3(-4.4, 3.17, z), pos + r * Vector3(4.4, 3.17, z), 0.13)
		_icicles(pos + r * Vector3(-4.3, 3.11, z), pos + r * Vector3(4.3, 3.11, z), 0.36)
	for x in [-4.08, 4.08]:
		up("cyl", WHITE, pos + r * Vector3(x, 0.1, 3.58), 0.09, 3.05)
	_icicles(pos + r * Vector3(-1.5, 2.49, 5.13), pos + r * Vector3(1.5, 2.49, 5.13), 0.22)
	_digits(pos + r * Vector3(0.95, 1.6, 3.54), yaw, _fine.randi_range(101, 989))


func _clear(small: Array[Rect2], p: Vector3, size: float) -> bool:
	var area := Rect2(p.x - size * 0.5, p.z - size * 0.5, size, size)
	for o in small:
		if o.intersects(area):
			return false
	return true


func _street_detail() -> void:
	var small: Array[Rect2] = []   # doorways, solids and mission spots (not the road keep-outs)
	for o in _block:
		if o.size.x < 18.0 and o.size.y < 18.0:
			small.append(o)
	for along_x in [true, false]:
		var lines: Array = WorldBuilder.Z_LINES if along_x else WorldBuilder.X_LINES
		var cross: Array = WorldBuilder.X_LINES if along_x else WorldBuilder.Z_LINES
		var ax := Vector3.RIGHT if along_x else Vector3.BACK
		var out := Vector3.BACK if along_x else Vector3.RIGHT
		for line: float in lines:
			for side in [-1.0, 1.0]:
				var t := -84.0 if along_x else -86.0
				var end := 84.0 if along_x else 60.0
				while t < end:
					var base := ax * t + out * line
					var junction: bool = wb._near(t, cross, 9.5)
					t += 2.0
					if wb._near(t - 2.0, cross, 5.6):
						continue
					# kerb stones with a skin of dirty slush
					box(Color(0.5, 0.52, 0.56), base + out * side * 5.08 + Vector3(0, 0.06, 0), Vector3(1.96, 0.09, 0.2) if along_x else Vector3(0.2, 0.09, 1.96))
					if _fine.randf() < 0.45:
						ball(Color(0.20, 0.22, 0.30), base + out * side * 4.93 + Vector3(0, 0.05, 0), Vector3(1.3, 0.06, 0.18) if along_x else Vector3(0.18, 0.06, 1.3))
					# cracks and road salt on the walk
					var at: Vector3 = base + out * side * _fine.randf_range(6.3, 8.6) + Vector3(0, 0.083, 0)
					if _fine.randf() < 0.5:
						var dir := _fine.randf() * TAU
						for i in 3:
							var next: Vector3 = at + Vector3(cos(dir), 0, sin(dir)) * _fine.randf_range(0.25, 0.55)
							rod(Color(0.25, 0.27, 0.31), at, next, 0.018, 1, "box")
							at = next
							dir += _fine.randf_range(-0.9, 0.9)
					else:
						for i in 9:
							box(Color(0.93, 0.95, 0.97), at + Vector3(_fine.randf_range(-0.7, 0.7), 0, _fine.randf_range(-0.7, 0.7)), Vector3(0.05, 0.012, 0.05), _fine.randf() * 3.0)
					# parking meters on the two downtown streets
					var post: Vector3 = base + out * side * 6.2
					if line == 0.0 and not junction and int(t) % 8 == 0 and _clear(small, post, 0.8):
						_meter(post + Vector3(0, 0.08, 0), atan2(-out.x * side, -out.z * side))
	for s in [-1.0, 1.0]:
		var z := -80.0
		while z < 48.0:
			var post := Vector3(TownLayout.BENTON_X + s * 6.2, 0.08, z)
			if absf(z) > 10.0 and absf(z + 60.0) > 10.0 and _clear(small, post, 0.8):
				_meter(post, -s * PI * 0.5)
			z += 9.0
	for x: float in [-41.0, -19.0, 17.0, 41.0]:
		for s in [-1.0, 1.0]:
			var p := Vector3(x, 0.08, s * 8.5)
			if _clear(small, p, 2.4):
				_bike_rack(p)
	# pedestrian crossing signs ahead of the downtown junctions
	for x: float in WorldBuilder.X_LINES:
		for s in [-1.0, 1.0]:
			var p := Vector3(x + s * 9.8, 0.08, s * 6.0)
			if _clear(small, p, 0.6):
				_crossing_sign(p)
	# holiday light strings slung over Main Street
	for x: float in [-47.0, -20.0, 20.0, 46.0]:
		var a := Vector3(x, 0.08, -8.8)
		var b := Vector3(x, 0.08, 8.8)
		if not (_clear(small, a, 0.5) and _clear(small, b, 0.5)):
			continue
		for p: Vector3 in [a, b]:
			up("taper", WOOD_D, p, 0.24, 6.6, 0)
		var prev := a + Vector3(0, 6.4, 0)
		for i in range(1, 25):
			var f := i / 24.0
			var q := a.lerp(b, f) + Vector3(0, 6.4 - 3.6 * f * (1.0 - f), 0)
			rod(PINE[0], prev, q, 0.07, 0, "box")
			if i < 24:
				ball([RED, YELLOW, Color(0.3, 0.9, 0.5), Color(0.4, 0.6, 1.0)][i % 4], q - Vector3(0, 0.1, 0), Vector3.ONE * 0.13, 2)
			prev = q


func _meter(p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	up("cyl", STEEL, p, 0.08, 1.05)
	box(DARK.lightened(0.2), p + Vector3(0, 1.22, 0), Vector3(0.22, 0.34, 0.16), yaw)
	ball(DARK.lightened(0.2), p + Vector3(0, 1.39, 0), Vector3(0.22, 0.14, 0.16))
	box(WHITE, p + r * Vector3(0, 1.28, 0.085), Vector3(0.14, 0.1, 0.01), yaw)
	ball(SNOW, p + Vector3(0, 1.48, 0), Vector3(0.18, 0.08, 0.14))


func _bike_rack(p: Vector3) -> void:
	for i in 4:
		var x := p + Vector3(i * 0.45 - 0.68, 0, 0)
		rod(STEEL, x + Vector3(0, 0, -0.3), x + Vector3(0, 0.75, -0.3), 0.05)
		rod(STEEL, x + Vector3(0, 0, 0.3), x + Vector3(0, 0.75, 0.3), 0.05)
		rod(STEEL, x + Vector3(0, 0.75, -0.3), x + Vector3(0, 0.75, 0.3), 0.05)
		ball(SNOW, x + Vector3(0, 0.8, 0), Vector3(0.12, 0.08, 0.6))


func _crossing_sign(p: Vector3) -> void:
	up("cyl", STEEL, p, 0.09, 2.4)
	for f in [[YELLOW, 0.72, 0.04], [DARK, 0.12, 0.07]]:
		_add("box", f[0], Transform3D(Basis(Vector3.RIGHT, PI * 0.25) * Basis.from_scale(Vector3(f[2], f[1], f[1])), p + Vector3(0, 2.6, 0)))
	ball(DARK, p + Vector3(0, 2.84, 0), Vector3(0.09, 0.12, 0.12))
