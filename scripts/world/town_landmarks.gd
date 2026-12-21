class_name TownLandmarks
extends RefCounted
## Original landmark and storefront models for Sauk Rapids (east bank). Stoney's now lives in RockvilleTown. East St. Cloud and the
## skyline mast live in TownModelsEast. Everything solid sits on pads beyond the kerbs; collision
## boxes hug the visible models because server footprints are exported from them.

const SNOW := Color(0.93, 0.96, 1.0)
const STEEL := Color(0.3, 0.32, 0.38)
const WOOD := Color(0.42, 0.3, 0.2)
const ROOF := Color(0.22, 0.3, 0.34)
const PATH := Color(0.6, 0.64, 0.7)
const SIDEWALK_E := 195.2   # east sidewalk of Benton Drive ends here (road edge 191 + 4 m)

const NAMES := [
	"NORTHWOODS\nHARDWARE", "RAPIDS REALTY\n& TITLE", "LOON LAKE\nBAKERY", "GRANITE LANES\nBOWL & GRILL",
	"MIDWAY\nLAUNDRY", "RIVERBEND\nPHARMACY", "SNOWBIRD\nTHRIFT", "KETTLE & CO.\nCOFFEE",
]
const COLORS := [
	Color(0.5, 0.3, 0.24), Color(0.4, 0.45, 0.5), Color(0.72, 0.6, 0.42), Color(0.35, 0.42, 0.36),
	Color(0.55, 0.38, 0.4), Color(0.45, 0.5, 0.58), Color(0.62, 0.5, 0.36), Color(0.38, 0.33, 0.3),
]


static func build(wb: Node3D) -> void:
	_store_row(wb)
	_vacant_lot(wb)
	_bus_stop(wb)
	_water_tower(wb)
	_clearing(wb)
	_overlook(wb)
	_footpaths(wb)
	_trees(wb)
	_town_signs(wb)
	TownModelsEast.build(wb)


# --------------------------------------------------------------- storefronts
static func _store_row(wb: Node3D) -> void:
	for i in TownLayout.STORE_ROW.size():
		var r: Array = TownLayout.STORE_ROW[i]
		var w: float = r[2]
		# west face sits just behind the sidewalk, the shell faces the street
		var cx := SIDEWALK_E + 0.3 + w * 0.5
		wb._building(cx, r[0], w, r[3], r[1], COLORS[i], NAMES[i], "w")


static func _vacant_lot(wb: Node3D) -> void:
	# The Sauk Rapids storefront Stoney's used to occupy (TownLayout.FORMER_STONEYS_LOT): a vacant property
	# with boarded windows and a FOR LEASE sign, so Benton Drive's row is complete. Stoney's is in Rockville now.
	var p := TownLayout.FORMER_STONEYS_LOT
	var w := 13.0
	var h := 8.0
	var cx := SIDEWALK_E + 0.3 + w * 0.5
	var root: Node3D = wb._building(cx, p.z, w, h, 11.8, Color(0.46, 0.43, 0.4), "", "w")
	root.name = "VacantStorefront"
	var fx := SIDEWALK_E + 0.3 - 0.06   # just proud of the west face
	var board := Color(0.4, 0.3, 0.2)
	for zz in [-4.2, 4.2]:
		for y in [2.6, 5.4]:
			for k in 3:
				wb._deco(Vector3(fx, y - 0.5 + k * 0.5, p.z + zz), Vector3(0.08, 0.2, 1.7), board.lightened(0.05 * k), wb)
	wb._deco(Vector3(fx - 0.05, 4.1, p.z), Vector3(0.1, 1.1, 3.4), Color(0.92, 0.92, 0.88), wb, 0.6)
	wb._label(wb, "FOR LEASE\n555-0142", Vector3(fx - 0.12, 4.1, p.z), 0.4, Color(0.75, 0.1, 0.1), -PI / 2.0)


# ------------------------------------------------------------------ bus stop
static func _bus_stop(wb: Node3D) -> void:
	var p := TownLayout.BUS_STOP
	var x := p.x - 3.4     # back edge of the west sidewalk, clear of the 181 curb
	var z := p.z
	var glass := Color(0.6, 0.78, 0.85)
	for dz in [-1.4, 1.4]:
		wb._solid(Vector3(x - 1.0, 1.15, z + dz), Vector3(0.14, 2.3, 0.14), STEEL)
		wb._deco(Vector3(x + 1.0, 1.15, z + dz), Vector3(0.1, 2.3, 0.1), STEEL, wb)
	wb._deco(Vector3(x, 2.35, z), Vector3(2.6, 0.15, 3.2), ROOF, wb)
	wb._deco(Vector3(x, 2.5, z), Vector3(2.7, 0.14, 3.3), SNOW, wb, 1.0)
	wb._deco(Vector3(x - 1.0, 1.2, z), Vector3(0.05, 2.0, 2.7), glass, wb, 0.2)
	wb._solid(Vector3(x - 0.5, 0.45, z), Vector3(0.5, 0.1, 2.0), WOOD)
	var sign_post: StaticBody3D = wb._solid(Vector3(x + 1.7, 1.5, z - 2.0), Vector3(0.1, 3.0, 0.1), STEEL)
	sign_post.name = "BusSignPost"
	wb._deco(Vector3(x + 1.7, 3.1, z - 2.0), Vector3(0.12, 0.9, 0.9), Color(0.1, 0.35, 0.65), wb, 0.5, 0.6)
	wb._label(wb, "BUS\nSAUK RAPIDS\nTRANSIT", Vector3(x + 1.77, 3.1, z - 2.0), 0.22, Color(1, 1, 1), PI / 2.0)
	# shelter detail: roof fascia, back-panel frame, bench slats and a route map board
	wb._deco(Vector3(x, 2.2, z), Vector3(2.75, 0.2, 3.35), STEEL, wb)
	for dz in [-1.35, 0.0, 1.35]:
		wb._deco(Vector3(x - 1.0, 1.2, z + dz), Vector3(0.08, 2.05, 0.07), STEEL, wb)
	wb._deco(Vector3(x - 1.0, 0.15, z), Vector3(0.08, 0.3, 2.75), STEEL, wb)
	for k in 3:
		wb._deco(Vector3(x - 0.5, 0.62, z - 0.6 + k * 0.6), Vector3(0.5, 0.05, 0.5), WOOD.lightened(0.15), wb)
	for dz in [-0.9, 0.9]:
		wb._deco(Vector3(x - 0.5, 0.3, z + dz), Vector3(0.45, 0.6, 0.06), STEEL, wb)
	wb._deco(Vector3(x - 0.9, 1.3, z + 0.5), Vector3(0.04, 0.8, 0.6), Color(0.9, 0.9, 0.85), wb, 0.5)
	wb._deco(Vector3(x - 0.5, 0.7, z), Vector3(0.1, 0.04, 2.2), SNOW, wb, 1.0)
	wb._deco(Vector3(x + 1.7, 3.62, z - 2.0), Vector3(0.14, 0.1, 0.95), SNOW, wb, 1.0)
	wb._deco(Vector3(x + 1.7, 0.1, z - 2.0), Vector3(0.4, 0.2, 0.4), STEEL.lightened(0.3), wb)
	var lamp: MeshInstance3D = wb._deco(Vector3(x, 2.25, z), Vector3(1.8, 0.06, 0.3), Color(1.0, 0.95, 0.8), wb, 0.4, 2.0)
	lamp.name = "BusLamp"


# --------------------------------------------------------------- water tower
static func _water_tower(wb: Node3D) -> void:
	water_tower_at(wb, TownLayout.WATER_TOWER, "SAUK RAPIDS")


static func water_tower_at(wb: Node3D, p: Vector3, town: String) -> void:
	var legs := 2.6
	var h := 16.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			wb._solid(Vector3(p.x + sx * legs, h * 0.5, p.z + sz * legs), Vector3(0.5, h, 0.5), Color(0.55, 0.58, 0.62))
	# cross bracing rings and a catwalk
	for y in [4.0, 9.0, 14.0]:
		for s in [-1.0, 1.0]:
			wb._deco(Vector3(p.x, y, p.z + s * legs), Vector3(legs * 2.0, 0.18, 0.18), STEEL, wb)
			wb._deco(Vector3(p.x + s * legs, y, p.z), Vector3(0.18, 0.18, legs * 2.0), STEEL, wb)
	var tank := CharacterBuilder.mesh(wb, CharacterBuilder.cyl(4.4, 4.4, 5.0, 20), Vector3(p.x, h + 2.6, p.z), wb._mat(Color(0.78, 0.82, 0.88), 0.6))
	tank.name = "WaterTank"
	CharacterBuilder.mesh(wb, CharacterBuilder.cyl(0.0, 4.4, 1.8, 20), Vector3(p.x, h + 6.0, p.z), wb._mat(Color(0.7, 0.74, 0.8), 0.6))
	CharacterBuilder.mesh(wb, CharacterBuilder.cyl(0.6, 3.0, 1.6, 16), Vector3(p.x, h - 0.6, p.z), wb._mat(Color(0.7, 0.74, 0.8), 0.6))
	CharacterBuilder.mesh(wb, CharacterBuilder.sphere(0.3), Vector3(p.x, h + 7.2, p.z), wb._mat(Color(1, 0.1, 0.1), 0.3, 3.0))
	for l: Label3D in [
			wb._label(wb, town, Vector3(p.x, h + 2.8, p.z + 4.45), 1.6, Color(0.1, 0.2, 0.45), 0.0),
			wb._label(wb, town, Vector3(p.x, h + 2.8, p.z - 4.45), 1.6, Color(0.1, 0.2, 0.45), PI),
			wb._label(wb, town, Vector3(p.x - 4.45, h + 2.8, p.z), 1.6, Color(0.1, 0.2, 0.45), -PI / 2.0)]:
		l.double_sided = false
		l.set_meta("sign_max", Vector2(7.2, 3.0))


# ------------------------------------------------------------- The Clearing
static func _clearing(wb: Node3D) -> void:
	var c := TownLayout.THE_CLEARING
	# pavilion: slab, four posts, snow-capped hip roof, picnic tables beneath
	wb._deco(Vector3(c.x, 0.1, c.z), Vector3(9.0, 0.12, 6.4), Color(0.6, 0.62, 0.66), wb)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			wb._solid(Vector3(c.x + sx * 4.0, 1.7, c.z + sz * 2.6), Vector3(0.35, 3.4, 0.35), WOOD)
	wb._deco(Vector3(c.x, 3.55, c.z), Vector3(9.6, 0.3, 7.0), Color(0.3, 0.2, 0.15), wb)
	var roof := CharacterBuilder.mesh(wb, CharacterBuilder.box(Vector3(9.4, 0.8, 6.8)), Vector3(c.x, 4.1, c.z), wb._mat(ROOF, 0.9))
	roof.scale = Vector3(1.0, 1.0, 1.0)
	wb._deco(Vector3(c.x, 4.6, c.z), Vector3(9.6, 0.25, 7.0), SNOW, wb, 1.0)
	wb._deco(Vector3(c.x, 5.0, c.z), Vector3(6.0, 0.5, 4.0), SNOW, wb, 1.0)
	for dx in [-2.0, 2.0]:
		_picnic_table(wb, Vector3(c.x + dx, 0, c.z), false)
	var lamp: MeshInstance3D = wb._deco(Vector3(c.x, 3.3, c.z), Vector3(2.5, 0.08, 0.3), Color(1.0, 0.92, 0.75), wb, 0.4, 2.2)
	lamp.name = "PavilionLamp"
	SignFit.back(wb._label(wb, "THE CLEARING", Vector3(c.x + 4.9, 3.9, c.z), 0.8, Color(1.0, 0.88, 0.5), PI / 2.0), Color(0.3, 0.2, 0.15))
	# two open picnic shelters north and south of the pavilion
	for s in [Vector3(c.x - 3.0, 0, c.z - 15.0), Vector3(c.x - 3.0, 0, c.z + 15.0)]:
		_shelter(wb, s)
	# a fire ring and benches by the pavilion
	CharacterBuilder.mesh(wb, CharacterBuilder.cyl(1.0, 1.0, 0.25, 12), Vector3(c.x - 8.0, 0.12, c.z + 5.0), wb._mat(Color(0.28, 0.28, 0.3), 0.9))
	wb._collider(Vector3(c.x - 8.0, 0.2, c.z + 5.0), Vector3(1.9, 0.4, 1.9))
	for dz in [-2.0, 2.0]:
		wb._solid(Vector3(c.x - 8.0, 0.3, c.z + 5.0 + dz * 1.4), Vector3(0.5, 0.6, 1.8), WOOD)


static func _picnic_table(wb: Node3D, p: Vector3, collide: bool) -> void:
	# table runs along x; two benches in front and behind
	if collide:
		wb._solid(p + Vector3(0, 0.45, 0), Vector3(1.9, 0.9, 1.9), WOOD)
		return
	wb._solid(p + Vector3(0, 0.4, 0), Vector3(1.8, 0.8, 0.9), WOOD)
	wb._deco(p + Vector3(0, 0.84, 0), Vector3(1.9, 0.08, 1.0), WOOD.lightened(0.15), wb)
	for s in [-1.0, 1.0]:
		wb._deco(p + Vector3(0, 0.45, s * 0.8), Vector3(1.8, 0.08, 0.4), WOOD.lightened(0.1), wb)


static func _shelter(wb: Node3D, p: Vector3) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			wb._solid(p + Vector3(sx * 2.0, 1.2, sz * 1.5), Vector3(0.25, 2.4, 0.25), WOOD)
	wb._deco(p + Vector3(0, 2.5, 0), Vector3(5.0, 0.2, 3.8), ROOF, wb)
	wb._deco(p + Vector3(0, 2.7, 0), Vector3(5.1, 0.2, 3.9), SNOW, wb, 1.0)
	wb._solid(p + Vector3(0, 0.4, 0), Vector3(1.8, 0.8, 0.9), WOOD)
	wb._deco(p + Vector3(0, 0.84, 0), Vector3(1.9, 0.08, 1.0), WOOD.lightened(0.15), wb)
	wb._deco(p + Vector3(0, 0.1, 0), Vector3(5.2, 0.08, 4.0), Color(0.6, 0.62, 0.66), wb)


# ------------------------------------------------------------------ overlook
static func _overlook(wb: Node3D) -> void:
	var o := TownLayout.OVERLOOK
	var x0 := TownLayout.RIVER_X1 + 1.3
	var x1 := o.x + 4.0
	var hz := 3.2
	wb._deco(Vector3((x0 + x1) * 0.5, 0.13, o.z), Vector3(x1 - x0, 0.14, hz * 2.0), Color(0.5, 0.36, 0.25), wb)
	# railing on the north and south sides plus a short return on the river side leaves the bank rail to guard the water
	for s in [-1.0, 1.0]:
		var zz: float = o.z + s * hz
		wb._collider(Vector3((x0 + x1) * 0.5, 0.55, zz), Vector3(x1 - x0, 1.1, 0.14))
		wb._deco(Vector3((x0 + x1) * 0.5, 1.08, zz), Vector3(x1 - x0, 0.1, 0.18), WOOD, wb)
		var x := x0 + 0.4
		while x < x1:
			wb._deco(Vector3(x, 0.55, zz), Vector3(0.1, 1.1, 0.1), STEEL, wb)
			x += 1.5
	# bench facing the water, viewing sign
	wb._solid(Vector3(o.x + 2.0, 0.35, o.z), Vector3(0.5, 0.7, 2.4), WOOD)
	wb._deco(Vector3(o.x + 2.28, 0.8, o.z), Vector3(0.08, 0.6, 2.4), WOOD.lightened(0.1), wb)
	wb._solid(Vector3(x1 - 0.5, 0.65, o.z - hz + 0.9), Vector3(0.12, 1.3, 0.12), STEEL)
	wb._deco(Vector3(x1 - 0.5, 1.5, o.z - hz + 0.9), Vector3(0.15, 0.9, 1.6), Color(0.1, 0.3, 0.2), wb)
	wb._label(wb, "RAPIDS\nOVERLOOK", Vector3(x1 - 0.57, 1.5, o.z - hz + 0.9), 0.3, Color(1, 1, 1), -PI / 2.0)
	# snowy rocks on the bank flanks
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 14:
		var side := -1.0 if i % 2 == 0 else 1.0
		var zz: float = o.z + side * rng.randf_range(5.0, 22.0)
		if absf(zz) < 7.0 or absf(zz + 60.0) < 7.0:
			continue
		var r := rng.randf_range(0.5, 1.0)
		var p := Vector3(rng.randf_range(155.4, 158.5), r * 0.25, zz)
		var rock := CharacterBuilder.mesh(wb, CharacterBuilder.sphere(r), p, wb._mat(Color(0.32, 0.34, 0.38), 0.9))
		rock.scale = Vector3(1.3, 0.6, 1.0)
		var cap := CharacterBuilder.mesh(wb, CharacterBuilder.sphere(r * 0.7), p + Vector3(0, r * 0.25, 0), wb._mat(SNOW, 1.0))
		cap.scale = Vector3(1.3, 0.35, 0.95)
		if r > 0.8:
			wb._collider(Vector3(p.x, 0.3, p.z), Vector3(r * 2.0, 0.6, r * 1.8))


# ---------------------------------------------------------------- footpaths
static func _footpaths(wb: Node3D) -> void:
	var c := TownLayout.THE_CLEARING
	var o := TownLayout.OVERLOOK
	var y := 0.07
	var segs := [
		# sidewalk -> pavilion (east-west), pavilion -> overlook, shelters spur, parking link
		[Vector3(173.0, y, c.z), 7.0, 2.2, 0.0],
		[Vector3((o.x + c.x) * 0.5, y, c.z), c.x - o.x - 6.0, 2.0, 0.0],
		[Vector3(o.x + 3.0, y, (o.z + c.z) * 0.5), 2.0, 6.0 - 0.0, 0.0],
		[Vector3(c.x - 3.0, y, c.z - 8.0), 2.0, 11.0, 0.0],
		[Vector3(c.x - 3.0, y, c.z + 8.0), 2.0, 11.0, 0.0],
		[Vector3(173.5, y, -22.0), 2.0, 16.0, 0.0],
	]
	for s in segs:
		wb._deco(s[0], Vector3(s[1], 0.03, s[2]) if s[3] == 0.0 else Vector3(s[1], 0.03, s[2]), PATH, wb)


# --------------------------------------------------------------------- trees
static func _trees(wb: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var pts: Array[Transform3D] = []
	var trunks: Array[Transform3D] = []
	var tries := 0
	while pts.size() < 46 and tries < 600:
		tries += 1
		var east_side := rng.randf() < 0.3
		var x := rng.randf_range(210.0, 252.0) if east_side else rng.randf_range(159.5, 176.0)
		var z := rng.randf_range(-94.0, 60.0)
		if _tree_blocked(x, z):
			continue
		var s := rng.randf_range(0.8, 1.4)
		pts.append(Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(x, 2.6 * s, z)))
		trunks.append(Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(x, 0.5 * s, z)))
	# five tapered tiers (each a shared cone MultiMesh), a snow skirt on tiers 1-3 and a trunk
	var cols := [Color(0.1, 0.24, 0.17), Color(0.12, 0.28, 0.2), Color(0.14, 0.31, 0.22), Color(0.16, 0.33, 0.24), Color(0.18, 0.35, 0.26)]
	for i in 5:
		var tier: Array[Transform3D] = []
		var snow: Array[Transform3D] = []
		for t in pts:
			var sc := t.basis.y.y
			var o := t.origin - Vector3(0, 2.6 * sc, 0)
			tier.append(Transform3D(t.basis, o + Vector3(0, (1.0 + i * 0.95) * sc, 0)))
			var rs := (2.0 - i * 0.38) / 1.7
			snow.append(Transform3D(Basis().scaled(Vector3(sc * rs * 0.42, sc, sc * rs * 0.42)), o + Vector3(0, (1.45 + i * 0.95) * sc, 0)))
		var r := 1.7 * (2.0 - i * 0.38) / 1.7
		_multi(wb, CharacterBuilder.cyl(0.05, r, 1.5 / 1.0 * 0.9, 8), wb._mat(cols[i], 0.95), tier)
		_multi(wb, CharacterBuilder.cyl(0.02, 1.7, 0.45, 8), wb._mat(SNOW, 1.0), snow)
	_multi(wb, CharacterBuilder.cyl(0.14, 0.25, 1.4, 6), wb._mat(Color(0.28, 0.2, 0.15), 0.95), trunks)


static func _tree_blocked(x: float, z: float) -> bool:
	for rz: float in TownLayout.EAST_ROAD_Z:
		if absf(z - rz) < 9.5 and x < TownLayout.EAST_END_X + 6.0:
			return true
	if absf(x - TownLayout.BENTON_X) < 11.0 or x > 244.0 and z < -64.0 and z > -80.0:
		return true
	if x > 190.0 and x < 213.0 and z > -94.0 and z < 46.0:
		return true
	if x > 155.0 and x < 180.0:
		for r in [Rect2(160, -36, 18, 12), Rect2(160, -48, 12, 10), Rect2(168, -22, 14, 14), Rect2(155, -48, 6, 40), Rect2(160, 4, 24, 30), Rect2(160, -48, 8, 20)]:
			if r.has_point(Vector2(x, z)):
				return true
		if z > -46.0 and z < -10.0 and x < 178.0:
			return true
	if x > 225.0 and absf(z - TownLayout.WATER_TOWER.z) < 8.0:
		return true
	if absf(x - 214.0) < 4.0 and absf(z + 36.0) < 4.0:
		return true
	return false


static func _multi(wb: Node3D, mesh: Mesh, mat: Material, xf: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	wb.add_child(mmi)


# ------------------------------------------------------------ approach signs
static func _town_signs(wb: Node3D) -> void:
	# lit pylon sign west of Benton Drive so downtown reads from the north bridge approach
	var p := Vector3(175.5, 0, -70.0)
	wb._solid(Vector3(p.x, 2.0, p.z), Vector3(0.3, 4.0, 0.3), STEEL)
	var board: MeshInstance3D = wb._deco(Vector3(p.x, 4.6, p.z), Vector3(0.3, 2.0, 5.4), Color(0.08, 0.22, 0.36), wb, 0.5, 0.35)
	board.name = "DowntownPylon"
	wb._label(wb, "DOWNTOWN\nSAUK RAPIDS", Vector3(p.x + 0.2, 4.6, p.z), 0.6, Color(1.0, 0.9, 0.55), PI / 2.0)
	wb._label(wb, "DOWNTOWN\nSAUK RAPIDS", Vector3(p.x - 0.2, 4.6, p.z), 0.6, Color(1.0, 0.9, 0.55), -PI / 2.0)
	# Clearing pointer on the sidewalk side of the park path
	var q := Vector3(174.0, 0, -37.0)
	wb._solid(Vector3(q.x, 1.2, q.z), Vector3(0.14, 2.4, 0.14), STEEL)
	wb._deco(Vector3(q.x, 2.3, q.z), Vector3(0.12, 0.9, 2.8), Color(0.1, 0.3, 0.2), wb, 0.5, 0.3)
	wb._label(wb, "THE CLEARING\nRAPIDS OVERLOOK  <", Vector3(q.x + 0.07, 2.3, q.z), 0.3, Color(1, 1, 1), PI / 2.0)
