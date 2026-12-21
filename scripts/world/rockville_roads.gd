class_name RockvilleRoads
extends RefCounted
## Hwy 23 west of St. Cloud and the roads of Rockville (see the "Rockville (west)" block in TownLayout).
## Highway z=HWY_Z from the old west edge (x=-98) to HWY_JOG_X, a jog south to ROCKVILLE_Z, Main Street west
## to ROCKVILLE_X_WEST and Cross Street at ROCKVILLE_CROSS_X. Density falls off with distance: commercial
## strip (to STRIP_END_X), low-density roadside (to RURAL_END_X), open land, town edge. The town centre
## (x -520..-380, z -50..58) is left to RockvilleTown: only roads, kerbs and flat sidewalk pads are here.
## Everything repeated is a MultiMesh; solid parts are layer-1 colliders through the WorldBuilder helpers.

const ROAD := Color(0.17, 0.19, 0.23)
const SIDEWALK := Color(0.62, 0.66, 0.72)
const SNOW := Color(0.88, 0.91, 0.96)
const GRAVEL := Color(0.5, 0.5, 0.52)
const STEEL := Color(0.3, 0.32, 0.38)
const HALF_W := 5.0
const CENTRE_X0 := -520.0
const CENTRE_X1 := -380.0
const FAR := 280.0   # far scenery stops drawing beyond this distance

# Extra constants (additions only; the contract constants live in TownLayout)
const MAIN_X0 := -315.0   # Main Street's east end (the jog's west kerb)
const HWY_X_START := -90.0   # the old district's road ends here
const HWY_END_X := -325.0

static var _wb: Node3D
static var _rng := RandomNumberGenerator.new()
static var _kit: PropKit


# ------------------------------------------------------------------ graph
static func extend_graph(graph: RoadGraph) -> void:
	var shared := {}
	graph.extend_west(TownLayout.HWY_Z, [-140.0, TownLayout.ST_AUGUSTA_STOP.x, TownLayout.FARM_STAND.x, TownLayout.HWY_JOG_X], shared)
	graph.add_column(TownLayout.HWY_JOG_X, [TownLayout.HWY_Z, TownLayout.ROCKVILLE_Z], shared)
	graph.add_row(TownLayout.ROCKVILLE_Z, [TownLayout.ROCKVILLE_X_EAST, -380.0, TownLayout.ROCKVILLE_CROSS_X, TownLayout.ROCKVILLE_X_WEST], shared)
	graph.add_column(TownLayout.ROCKVILLE_CROSS_X, [-50.0, TownLayout.ROCKVILLE_Z, 58.0], shared)
	graph.refresh_ends()


# ------------------------------------------------------------------ build
static func build(wb: Node3D) -> void:
	_wb = wb
	_kit = PropKit.new(wb)
	_rng.seed = 2323
	_roads()
	_markings()
	_sidewalks()
	_roadside()
	_signs()
	_strip()
	_gas_stop()
	_farm_stand()
	_elevator()
	_barn_cluster()
	_farmhouses()
	_fences()
	_trees()
	_poles()
	_road_ends()
	_kit.flush("RoadProps_", false)


static func _rect(x0: float, x1: float, z0: float, z1: float, color: Color, y := 0.025, h := 0.04) -> MeshInstance3D:
	return _wb._deco(Vector3((x0 + x1) * 0.5, y, (z0 + z1) * 0.5), Vector3(absf(x1 - x0), h, absf(z1 - z0)), color, _wb)


static func _roads() -> void:
	var zr := TownLayout.ROCKVILLE_Z
	_rect(HWY_END_X, HWY_X_START, TownLayout.HWY_Z - HALF_W, TownLayout.HWY_Z + HALF_W, ROAD, 0.025)
	_rect(TownLayout.HWY_JOG_X - HALF_W, TownLayout.HWY_JOG_X + HALF_W, TownLayout.HWY_Z - HALF_W, zr + HALF_W, ROAD, 0.026)
	_rect(TownLayout.ROCKVILLE_X_WEST, MAIN_X0, zr - HALF_W, zr + HALF_W, ROAD, 0.025)
	_rect(TownLayout.ROCKVILLE_CROSS_X - HALF_W, TownLayout.ROCKVILLE_CROSS_X + HALF_W, -50.0, 58.0, ROAD, 0.027)


static func _markings() -> void:
	var zr := TownLayout.ROCKVILLE_Z
	var cx := TownLayout.ROCKVILLE_CROSS_X
	var jx := TownLayout.HWY_JOG_X
	var yellow: Array[Transform3D] = []
	var white: Array[Transform3D] = []
	var x := HWY_X_START - 3.0
	while x > HWY_END_X + 6.0:
		yellow.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x, 0.065, TownLayout.HWY_Z)))
		x -= 6.0
	var z := TownLayout.HWY_Z + 9.0
	while z < zr - 8.0:
		yellow.append(Transform3D(Basis.IDENTITY, Vector3(jx, 0.065, z)))
		z += 6.0
	x = TownLayout.HWY_JOG_X - 11.0
	while x > TownLayout.ROCKVILLE_X_WEST + 4.0:
		if absf(x - cx) > 8.0:
			yellow.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x, 0.065, zr)))
		x -= 6.0
	z = -47.0
	while z < 56.0:
		if absf(z - zr) > 8.0:
			yellow.append(Transform3D(Basis.IDENTITY, Vector3(cx, 0.07, z)))
		z += 6.0
	# white edge lines on the open stretches (a unit box, stretched)
	for spec in [[-175.0, jx + 6.0, TownLayout.HWY_Z], [-326.0, -375.0, zr]]:
		var a: float = spec[0]
		var b: float = spec[1]
		for side in [-1.0, 1.0]:
			white.append(Transform3D(Basis().scaled(Vector3(absf(b - a), 1.0, 0.16)), Vector3((a + b) * 0.5, 0.062, spec[2] + side * 4.6)))
	# parking bay lines: gas stop apron and the farm stand pull-off
	var g := TownLayout.ST_AUGUSTA_STOP
	for i in 7:
		white.append(Transform3D(Basis().scaled(Vector3(0.14, 1.0, 4.4)), Vector3(g.x - 9.0 + i * 3.0, 0.062, g.z - 10.0)))
	var f := TownLayout.FARM_STAND
	for i in 5:
		white.append(Transform3D(Basis().scaled(Vector3(0.14, 1.0, 4.2)), Vector3(f.x - 6.0 + i * 3.0, 0.062, f.z + 3.2)))
	_multi(CharacterBuilder.box(Vector3(0.22, 0.02, 2.6)), yellow, _wb._mat(Color(0.9, 0.75, 0.2), 0.8))
	_multi(CharacterBuilder.box(Vector3(1.0, 0.02, 1.0)), white, _wb._mat(Color(0.92, 0.93, 0.95), 0.8))


static func _sidewalks() -> void:
	var zr := TownLayout.ROCKVILLE_Z
	var cx := TownLayout.ROCKVILLE_CROSS_X
	# commercial strip, both sides of the highway
	for side in [-1.0, 1.0]:
		_rect(TownLayout.STRIP_END_X, HWY_X_START, side * 6.4 - 1.5, side * 6.4 + 1.5, SIDEWALK, 0.03, 0.06)
	# Rockville: flat pads along Main Street (west of the cross street gap) and Cross Street; kerb-side only
	for side in [-1.0, 1.0]:
		var zc: float = zr + side * 6.4
		_rect(CENTRE_X1, cx + 7.5, zc - 1.2, zc + 1.2, SIDEWALK, 0.03, 0.06)
		_rect(cx - 7.5, TownLayout.ROCKVILLE_X_WEST, zc - 1.2, zc + 1.2, SIDEWALK, 0.03, 0.06)
		var xc: float = cx + side * 6.4
		_rect(xc - 1.2, xc + 1.2, -50.0, zr - 7.5, SIDEWALK, 0.03, 0.06)
		_rect(xc - 1.2, xc + 1.2, zr + 7.5, 58.0, SIDEWALK, 0.03, 0.06)


## Ditches and snowbanks along the open road, utility-free. Visual only (low mounds).
static func _roadside() -> void:
	var zr := TownLayout.ROCKVILLE_Z
	var jx := TownLayout.HWY_JOG_X
	var ditch := Color(0.7, 0.75, 0.82)
	for side in [-1.0, 1.0]:
		_rect(HWY_END_X, TownLayout.STRIP_END_X, side * 9.6 - 1.2, side * 9.6 + 1.2, ditch, 0.022, 0.03)
		_rect(MAIN_X0, CENTRE_X1, zr + side * 9.6 - 1.2, zr + side * 9.6 + 1.2, ditch, 0.022, 0.03)
	var mounds: Array[Transform3D] = []
	var x := TownLayout.STRIP_END_X - 4.0
	while x > HWY_END_X:
		for side in [-1.0, 1.0]:
			if side > 0.0 and x < -308.0:
				continue   # the jog leaves the highway here
			if _rng.randf() < 0.8:
				var sc := Vector3(_rng.randf_range(3.0, 6.0), _rng.randf_range(0.45, 0.8), _rng.randf_range(0.9, 1.3))
				mounds.append(Transform3D(Basis().scaled(sc), Vector3(x + _rng.randf_range(-3, 3), 0.0, side * (7.4 + _rng.randf_range(0.0, 0.6)))))
		x -= 9.0
	x = TownLayout.HWY_JOG_X - 11.0
	while x > CENTRE_X1:
		for side in [-1.0, 1.0]:
			var sc := Vector3(_rng.randf_range(3.0, 6.0), _rng.randf_range(0.45, 0.8), _rng.randf_range(0.9, 1.3))
			mounds.append(Transform3D(Basis().scaled(sc), Vector3(x + _rng.randf_range(-3, 3), 0.0, zr + side * (7.4 + _rng.randf_range(0.0, 0.6)))))
		x -= 9.0
	var z := 8.0
	while z < zr - 4.0:   # along the jog
		for side in [-1.0, 1.0]:
			mounds.append(Transform3D(Basis().scaled(Vector3(1.1, 0.55, 4.0)), Vector3(jx + side * 7.6, 0.0, z)))
		z += 9.0
	# mounds at the jog corner outside, and drifts out in the open land
	for i in 14:
		mounds.append(Transform3D(Basis().scaled(Vector3(_rng.randf_range(4, 9), _rng.randf_range(0.6, 1.2), _rng.randf_range(3, 6))),
			Vector3(_rng.randf_range(-375.0, -332.0), 0.0, _rng.randf_range(-30.0, -12.0) if i % 2 == 0 else _rng.randf_range(36.0, 52.0))))
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 10
	s.rings = 5
	_multi(s, mounds, _wb._mat(SNOW, 1.0), true)


# ------------------------------------------------------------------ signs
static func _sign(p: Vector3, text: String, yaw: float, color := Color(0.05, 0.3, 0.18), w := 3.8, h := 1.5) -> void:
	_kit.sign_post(Vector3(p.x, 0, p.z), yaw, color, w, h)
	_wb._label(_wb, text, Vector3(p.x, 3.0, p.z) + Vector3(sin(yaw), 0, cos(yaw)) * 0.1, 0.34, Color(1, 1, 1), yaw).set_meta("sign_max", Vector2(w, h))


static func _signs() -> void:
	var west := PI / 2.0    # face +x: read by westbound traffic
	var east := -PI / 2.0   # face -x: read by eastbound traffic
	var zr := TownLayout.ROCKVILLE_Z
	_sign(Vector3(-106.0, 0, -8.0), "HWY 23 WEST\nST. AUGUSTA  6\nROCKVILLE  10", west, Color(0.05, 0.3, 0.18), 4.8, 1.9)
	_sign(Vector3(-158.0, 0, -8.0), "GAS  FOOD\nST. AUGUSTA STOP  1/4", west)
	_sign(Vector3(-240.0, 0, -8.0), "FARM STAND\nFRESH PRODUCE  1/2", west, Color(0.4, 0.28, 0.1))
	_sign(Vector3(-296.0, 0, -8.0), "HWY 23 TURNS SOUTH\nROCKVILLE  1/4", west, Color(0.05, 0.3, 0.18), 4.6, 1.5)
	_sign(Vector3(-364.0, 0, zr - 8.5), "WELCOME TO\nROCKVILLE\nPOP. 2,114", west, Color(0.12, 0.2, 0.4), 4.2, 2.2)
	_sign(Vector3(-110.0, 0, 8.0), "ST. CLOUD  10\nHWY 23 EAST", east)
	_sign(Vector3(-210.0, 0, 8.0), "ST. AUGUSTA  1\nST. CLOUD  9", east)
	_sign(Vector3(-300.0, 0, 8.0), "ST. CLOUD\nHWY 23 EAST", east)
	_sign(Vector3(-370.0, 0, zr + 8.5), "HWY 23 EAST\nST. CLOUD", east)
	# mile markers (north side, facing the westbound lane)
	for i in 3:
		var mx := -130.0 - i * 90.0
		_wb._collider(Vector3(mx, 0.6, -7.2), Vector3(0.2, 1.2, 0.2))
		_kit.cyl(PropKit.WHITE, Vector3(mx, 0, -7.2), 0.2, 1.1)
		_kit.sph(PropKit.WHITE, Vector3(mx, 1.1, -7.2), Vector3(0.2, 0.14, 0.2))
		_kit.cyl(PropKit.GREEN, Vector3(mx, 0.7, -7.2), 0.22, 0.3)
		_kit.snow_cap(Vector3(mx, 1.18, -7.2), 0.16, 0.16, 0.03)
		_wb._label(_wb, "MILE\n%d" % (9 - i), Vector3(mx, 0.75, -7.2) + Vector3(0.235, 0, 0), 0.22, Color(0.95, 0.95, 0.95), PI / 2.0).set_meta("sign_max", Vector2(0.42, 0.7))


# ------------------------------------------------------------------ commercial strip
static func _strip() -> void:
	var pad := Color(0.34, 0.36, 0.4)
	# (cx, cz, w, h, d, colour, sign, face): lots on both sides, doors toward the highway
	var lots := [
		[-124.0, -21.0, 22.0, 6.5, 12.0, Color(0.5, 0.36, 0.28), "NORTHSTAR\nAUTO PARTS", "s"],
		[-154.0, -20.0, 18.0, 5.5, 11.0, Color(0.38, 0.42, 0.48), "QUICK LUBE", "s"],
		[-126.0, 22.0, 26.0, 5.5, 12.0, Color(0.55, 0.5, 0.4), "PINE MOTEL", "n"],
		[-156.0, 21.0, 16.0, 5.0, 10.0, Color(0.6, 0.3, 0.3), "SNOWBIRD DAIRY", "n"],
	]
	for l in lots:
		var cz: float = l[1]
		var d: float = l[4]
		var side := -1.0 if cz < 0.0 else 1.0
		_wb._building(l[0], cz, l[2], l[3], d, l[5], l[6], l[7], true)
		# lot between the kerb and the front wall
		var front: float = cz - side * (d * 0.5)
		_rect(l[0] - l[2] * 0.5 - 1.0, l[0] + l[2] * 0.5 + 1.0, minf(front, side * 8.0), maxf(front, side * 8.0), pad, 0.021, 0.02)
	# street lamps on the strip (colliders + shared poles)
	var xf: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var x := -108.0
	while x > TownLayout.STRIP_END_X:
		for side in [-1.0, 1.0]:
			var p := Vector3(x + (8.0 if side > 0 else 0.0), 3.0, side * 8.2)
			xf.append(Transform3D(Basis.IDENTITY, p))
			heads.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 3.1, 0)))
			_wb._collider(p, Vector3(0.25, 6.0, 0.25))
		x -= 18.0
	_multi(CharacterBuilder.cyl(0.07, 0.1, 6.0, 6), xf, _wb._mat(Color(0.2, 0.2, 0.24)))
	_multi(CharacterBuilder.sphere(0.28), heads, _wb._mat(Color(1.0, 0.85, 0.55), 0.3, 2.5))


# ------------------------------------------------------------------ St. Augusta stop
static func _gas_stop() -> void:
	var g := TownLayout.ST_AUGUSTA_STOP
	var cx := g.x
	_rect(cx - 15.0, cx + 15.0, g.z - 17.0, -HALF_W, Color(0.34, 0.36, 0.4), 0.021, 0.02)   # apron joins the highway
	_wb._building(cx, g.z - 22.0, 16.0, 7.0, 9.0, Color(0.7, 0.68, 0.6), "ST. AUGUSTA STOP", "s", true)
	# pump canopy (open over the pull-in point), two islands, white columns
	var cz := g.z - 4.5
	_wb._deco(Vector3(cx, 4.7, cz), Vector3(14.0, 0.5, 6.0), Color(0.75, 0.15, 0.12), _wb)
	_wb._deco(Vector3(cx, 4.4, cz), Vector3(14.1, 0.12, 6.1), Color(1.0, 0.95, 0.8), _wb, 0.4, 1.2)
	for sx in [-5.5, 5.5]:
		_wb._solid(Vector3(cx + sx, 2.2, cz - 1.5), Vector3(0.45, 4.4, 0.45), Color(0.92, 0.92, 0.94))
	for sx in [-3.0, 3.0]:
		_wb._collider(Vector3(cx + sx, 0.45, cz - 1.5), Vector3(1.0, 0.9, 1.0))
		_kit.rbox(PropKit.CONC, Vector3(cx + sx, 0.1, cz - 1.5), Vector3(1.1, 0.2, 1.1))   # island curb
		_kit.gas_pump(Vector3(cx + sx, 0.2, cz - 1.5), 0.0)
		_kit.bollard(Vector3(cx + sx, 0, cz - 2.6), PropKit.YELLOW)
		_kit.bollard(Vector3(cx + sx, 0, cz - 0.4), PropKit.YELLOW)
	# price pole by the highway
	_wb._solid(Vector3(cx + 11.5, 4.0, g.z - 1.0), Vector3(0.3, 8.0, 0.3), Color(0.3, 0.3, 0.34))
	_wb._deco(Vector3(cx + 11.5, 7.6, g.z - 1.0), Vector3(2.6, 2.4, 0.3), Color(0.9, 0.9, 0.92), _wb, 0.5, 0.6)
	_wb._label(_wb, "GAS\n$3.49", Vector3(cx + 11.5, 7.6, g.z - 0.82), 0.5, Color(0.8, 0.1, 0.1), 0.0)
	_wb._label(_wb, "GAS\n$3.49", Vector3(cx + 11.5, 7.6, g.z - 1.18), 0.5, Color(0.8, 0.1, 0.1), PI)
	# dumpster and bins behind the store, ice machine by the door
	MapDetail._dumpster(_wb, _wb, cx + 13.0, g.z - 24.0, 0.0)
	_kit.barrel(Vector3(cx + 10.0, 0, g.z - 23.4), PropKit.BLUE)
	_kit.barrel(Vector3(cx + 10.8, 0, g.z - 23.0), PropKit.RED)
	_kit.rbox(Color(0.7, 0.8, 0.9), Vector3(cx + 10.0, 0.7, g.z - 16.5), Vector3(1.6, 1.4, 0.9), 0.0, 0.5)   # ice machine
	_kit.snow_cap(Vector3(cx + 10.0, 1.42, g.z - 16.5), 1.4, 0.7, 0.05)
	_kit.collide(Vector3(cx + 10.0, 0.7, g.z - 16.5), Vector3(1.6, 1.4, 0.9))
	_kit.trash_can(Vector3(cx - 7.0, 0, g.z - 17.0))
	_kit.newspaper_box(Vector3(cx - 4.0, 0, g.z - 17.0), 0.0)
	# customers: a sedan at the pumps, a pickup beside the canopy
	PropKit.parked_car(_wb, Vector3(cx, 0, cz - 1.5), PI * 0.5, Color(0.5, 0.4, 0.2), "wagon", 0.02, "ParkedCar_Pump")
	PropKit.parked_car(_wb, Vector3(cx + 9.4, 0, g.z - 13.0), PI * 0.5, Color(0.2, 0.32, 0.5), "pickup", -0.03, "ParkedCar_Stop")


## A solid rural building; in the story it is hollow with a door facing +z/-z (`face`), `door_x` metres off centre.
static func _walk_in(cx: float, cz: float, sz: Vector3, color: Color, face: float, door_x: float, type: String, label: String) -> void:
	if _wb.interiors == null:
		_wb._solid(Vector3(cx, sz.y * 0.5, cz), sz, color)
		return
	var t: float = Interiors.T
	var dw := 1.4
	var fz := cz + face * (sz.z - t) * 0.5
	var a := door_x - dw * 0.5 + sz.x * 0.5
	var b := sz.x * 0.5 - door_x - dw * 0.5
	_wb._solid(Vector3(cx, sz.y * 0.5, cz - face * (sz.z - t) * 0.5), Vector3(sz.x, sz.y, t), color)
	for side in [-1.0, 1.0]:
		_wb._solid(Vector3(cx + side * (sz.x - t) * 0.5, sz.y * 0.5, cz), Vector3(t, sz.y, sz.z - 2.0 * t), color)
	_wb._solid(Vector3(cx - sz.x * 0.5 + a * 0.5, sz.y * 0.5, fz), Vector3(a, sz.y, t), color)
	_wb._solid(Vector3(cx + sz.x * 0.5 - b * 0.5, sz.y * 0.5, fz), Vector3(b, sz.y, t), color)
	_wb._solid(Vector3(cx + door_x, (2.3 + sz.y) * 0.5, fz), Vector3(dw, sz.y - 2.3, t), color)
	var leaf: MeshInstance3D = _wb._deco(Vector3(cx + door_x, 1.15, cz + face * (sz.z * 0.5 + 0.03)), Vector3(dw, 2.3, 0.06), Color(0.3, 0.17, 0.1), _wb)
	_wb.interiors.add_site({"pos": Vector3(cx, 0, cz), "out": Vector3(0, 0, face), "lat": sz.x, "depth": sz.z,
		"ceil": minf(sz.y - 0.25, 3.4), "door_w": dw, "door_off": door_x * face, "door_h": 2.3, "type": type, "name": label,
		"hide": [leaf], "slabs": []})


# ------------------------------------------------------------------ farm stand
static func _farm_stand() -> void:
	var f := TownLayout.FARM_STAND
	_rect(f.x - 12.0, f.x + 12.0, HALF_W, f.z + 8.0, GRAVEL.darkened(0.2), 0.021, 0.02)
	var sz := f.z + 6.5
	_wb._solid(Vector3(f.x, 1.3, sz), Vector3(5.0, 2.6, 2.2), Color(0.55, 0.38, 0.22))
	_wb._deco(Vector3(f.x, 2.95, sz + 0.2), Vector3(5.8, 0.15, 3.2), Color(0.5, 0.15, 0.12), _wb, 0.9)
	_wb._deco(Vector3(f.x, 0.5, sz - 1.5), Vector3(5.0, 0.15, 1.2), Color(0.5, 0.35, 0.2), _wb)
	for i in 6:
		var cp := Vector3(f.x - 2.2 + i * 0.9, 0.3, sz - 1.7)
		_kit.rbox(PropKit.WOOD.lightened(0.15), cp, Vector3(0.7, 0.6, 0.7))
		_kit.sph(Color(0.9, 0.5, 0.1), cp + Vector3(0, 0.34, 0), Vector3(0.6, 0.3, 0.6))   # pumpkins and squash
		_kit.snow_cap(cp + Vector3(0.1, 0.46, 0.0), 0.3, 0.3, 0.03)
	_kit.barrel(Vector3(f.x + 3.6, 0, sz - 1.6), PropKit.BLUE)
	_kit.hay_square(Vector3(f.x - 3.8, 0.4, sz - 1.5), 0.0)
	_kit.mailbox(Vector3(f.x + 7.0, 0, 7.0), PI * 0.5)
	PropKit.parked_car(_wb, Vector3(f.x + 8.0, 0, f.z + 2.0), PI * 0.5, Color(0.55, 0.14, 0.1), "pickup", 0.05, "ParkedCar_FarmStand")
	SignFit.back(_wb._label(_wb, "FRESH PRODUCE\nHONEY  SQUASH", Vector3(f.x, 2.45, sz - 1.12), 0.35, Color(1, 0.95, 0.8), PI), Color(0.35, 0.22, 0.1))


# ------------------------------------------------------------------ grain elevator
static func _elevator() -> void:
	var cx := -236.0
	var cz := -38.0
	var concrete := Color(0.74, 0.74, 0.74)
	for i in 3:
		var x := cx - 5.0 + i * 6.6
		_wb._collider(Vector3(x, 8.0, cz + 4.0), Vector3(6.4, 16.0, 6.4))
		CharacterBuilder.mesh(_wb, CharacterBuilder.cyl(3.2, 3.2, 16.0, 14), Vector3(x, 8.0, cz + 4.0), _wb._mat(concrete, 0.9))
		CharacterBuilder.mesh(_wb, CharacterBuilder.cyl(0.0, 3.4, 1.8, 14), Vector3(x, 16.9, cz + 4.0), _wb._mat(Color(0.5, 0.52, 0.56), 0.6))
	var head: StaticBody3D = _wb._solid(Vector3(cx + 1.6, 12.0, cz - 2.0), Vector3(7.0, 24.0, 5.0), Color(0.62, 0.58, 0.5))
	_wb._deco(Vector3(cx + 1.6, 24.4, cz - 2.0), Vector3(7.3, 0.8, 5.3), SNOW, _wb)
	_walk_in(cx + 1.6, cz - 9.0, Vector3(14.0, 6.0, 9.0), Color(0.55, 0.5, 0.42), -1.0, 0.0, "office", "elevator office")
	_wb._deco(Vector3(cx + 1.6, 6.2, cz - 9.0), Vector3(14.4, 0.5, 9.4), SNOW, _wb)
	_wb._label(_wb, "ST. AUGUSTA\nCO-OP ELEVATOR", Vector3(cx + 1.6, 16.0, cz - 2.0 + 2.6), 1.0, Color(0.15, 0.2, 0.15), 0.0)
	_rect(cx + 15.0, cx + 19.0, -HALF_W, cz + 7.5, GRAVEL, 0.021, 0.02)   # gravel lane from the highway to the truck scale
	_kit.truck_scale(Vector3(cx + 17.0, 0, cz + 4.0), 0.0)
	_kit.scale_house(Vector3(cx + 22.0, 0, cz + 4.0), 0.0)
	var gt := PropKit.grain_truck(Color(0.78, 0.7, 0.18))   # loaded grain truck waiting on the scale
	gt.name = "GrainTruck"
	gt.position = Vector3(cx + 17.0, 0.2, cz + 4.0)
	_wb.add_child(gt)
	var gt_body: StaticBody3D = _wb._collider(gt.position + Vector3(0, 0.95, 0), Vector3(1.95, 1.9, 4.7))
	preload("res://scripts/world/scenery_cars.gd").tag(gt, "grain", "pickup", Color(0.78, 0.7, 0.18), gt_body)
	_kit.barrel(Vector3(cx + 22.0, 0, cz + 7.0), PropKit.BLUE)
	_kit.barrel(Vector3(cx + 22.8, 0, cz + 7.3), PropKit.RED)
	head.name = "ElevatorHead"


# ------------------------------------------------------------------ barn cluster + farmhouse
static func _barn_cluster() -> void:
	var cx := -296.0
	var cz := -42.0
	var red := Color(0.5, 0.14, 0.11)
	_walk_in(cx, cz, Vector3(20.0, 8.0, 12.0), red, 1.0, 0.0, "garage", "hay barn")
	for side in [-1.0, 1.0]:   # gable roof
		var roof: MeshInstance3D = _wb._deco(Vector3(cx, 9.6, cz + side * 3.1), Vector3(21.0, 0.3, 7.4), Color(0.78, 0.8, 0.84), _wb)
		roof.rotation.x = -side * 0.43
	if _wb.interiors == null:
		_wb._deco(Vector3(cx, 4.0, cz + 6.06), Vector3(5.0, 5.0, 0.12), Color(0.9, 0.9, 0.85), _wb)   # big door trim (south)
	_wb._solid(Vector3(cx + 15.0, 7.0, cz - 2.0), Vector3(4.6, 14.0, 4.6), Color(0.7, 0.72, 0.74))
	CharacterBuilder.mesh(_wb, CharacterBuilder.cyl(2.3, 2.3, 14.0, 12), Vector3(cx + 15.0, 7.0, cz - 2.0), _wb._mat(Color(0.68, 0.7, 0.72), 0.9))
	CharacterBuilder.mesh(_wb, CharacterBuilder.cyl(0.0, 2.5, 1.5, 12), Vector3(cx + 15.0, 14.7, cz - 2.0), _wb._mat(Color(0.4, 0.42, 0.46), 0.6))
	_walk_in(cx - 14.0, cz + 4.0, Vector3(9.0, 4.0, 6.0), Color(0.45, 0.4, 0.34), 1.0, 0.0, "garage", "tool shed")
	_wb._deco(Vector3(cx - 14.0, 4.1, cz + 4.0), Vector3(9.4, 0.3, 6.4), SNOW, _wb)
	for i in 8:
		_kit.hay_round(Vector3(cx + 3.0 + (i % 4) * 1.6 + (0.8 if i >= 4 else 0.0), 0.7 + (0.95 if i >= 4 else 0.0), cz + 9.5 + (0.4 if i == 6 else 0.0)), 0.0)
	var tr := Node3D.new()   # tractor parked by the silo
	tr.name = "BarnTractor"
	_wb.add_child(tr)
	var tv := PropKit.tractor(Color(0.72, 0.16, 0.12))
	tr.add_child(tv)
	tr.position = Vector3(cx + 14.0, 0, cz + 8.0)
	tr.rotation.y = -0.5
	var tr_body: StaticBody3D = _wb._collider(tr.position + Vector3(0, 1.4, 0), Vector3(3.6, 2.8, 4.4))
	preload("res://scripts/world/scenery_cars.gd").tag(tv, "tractor", "sedan", Color(0.72, 0.16, 0.12), tr_body)
	_kit.barrel(Vector3(cx - 8.0, 0, cz + 6.8), PropKit.BLUE)
	_kit.barrel(Vector3(cx - 7.2, 0, cz + 7.0), PropKit.RED)
	_wb._collider(Vector3(cx + 4.5, 1.0, cz + 9.5), Vector3(7.0, 2.0, 1.6))
	_rect(cx - 2.0, cx + 2.0, -HALF_W, cz + 6.0, GRAVEL, 0.021, 0.02)   # drive


static func _house(cx: float, cz: float, face_south: bool, color: Color) -> void:
	# gabled farmhouse; the long wall faces the highway; collides as one box
	var w := 10.0
	var d := 7.5
	var s := 1.0 if face_south else -1.0   # +z faces south
	_walk_in(cx, cz, Vector3(w, 4.6, d), color, s, 2.0, "house", "farmhouse")
	for side in [-1.0, 1.0]:
		var roof: MeshInstance3D = _wb._deco(Vector3(cx, 5.6, cz + side * 2.1), Vector3(w + 0.8, 0.25, 4.7), Color(0.32, 0.3, 0.32), _wb)
		roof.rotation.x = -side * 0.5
		var snow: MeshInstance3D = _wb._deco(Vector3(cx, 6.0, cz + side * 1.9), Vector3(w + 0.8, 0.12, 4.0), SNOW, _wb)
		snow.rotation.x = -side * 0.5
	var fz := cz + s * (d * 0.5 + 0.05)
	if _wb.interiors == null:
		_wb._deco(Vector3(cx + 2.0, 1.1, fz), Vector3(1.1, 2.2, 0.1), Color(0.3, 0.17, 0.1), _wb)
	for wx in [-3.0, 0.0, 3.5]:
		_wb._deco(Vector3(cx + wx - 0.5, 2.5, fz), Vector3(1.2, 1.3, 0.08), Color(1.0, 0.82, 0.5), _wb, 0.3, 1.0)
	_wb._deco(Vector3(cx - 3.0, 7.0, cz), Vector3(0.9, 2.4, 0.9), Color(0.4, 0.2, 0.17), _wb)


static func _farmhouses() -> void:
	_house(-272.0, -50.0, true, Color(0.76, 0.72, 0.6))
	_rect(-275.0, -272.0, -HALF_W, -46.0, GRAVEL, 0.021, 0.02)
	_house(-212.0, 42.0, false, Color(0.66, 0.74, 0.8))
	_rect(-214.0, -210.0, 38.0, HALF_W, GRAVEL, 0.021, 0.02)
	_walk_in(-196.0, 46.0, Vector3(8.0, 4.0, 6.0), Color(0.5, 0.2, 0.15), -1.0, 0.0, "garage", "shed")
	_house(-298.0, 44.0, false, Color(0.82, 0.78, 0.68))
	_rect(-300.0, -296.0, 40.0, HALF_W, GRAVEL, 0.021, 0.02)


# ------------------------------------------------------------------ fences, trees, poles
static func _fence(x0: float, x1: float, z: float, gaps: Array, posts: Array[Transform3D]) -> void:
	# x0 > x1 (westward). Splits at gaps [[xa, xb], ...] given as (east, west) pairs.
	var cursor := x0
	var spans: Array = []
	for g in gaps:
		spans.append([cursor, g[0]])
		cursor = g[1]
	spans.append([cursor, x1])
	for sp in spans:
		var a: float = sp[0]
		var b: float = sp[1]
		if a - b < 2.0:
			continue
		_wb._collider(Vector3((a + b) * 0.5, 0.55, z), Vector3(a - b, 1.1, 0.14))
		_kit.fence(Vector2(a, z), Vector2(b, z), 4.0)


static func _fences() -> void:
	var posts: Array[Transform3D] = []
	var start := -212.0   # the gas stop and strip lots end here
	# north side (z=-20): elevator drive, barn drive, farmhouse drive
	_fence(start, -316.0, -20.0, [[-216.0, -222.0], [-232.0, -240.0], [-270.0, -278.0], [-294.0, -300.0]], posts)
	# south side (z=+18): farm stand pull-off, house drives
	_fence(-178.0, -316.0, 18.0, [[-208.0, -216.0], [-254.0, -282.0], [-294.0, -302.0]], posts)
	# open land west of the jog
	_fence(-326.0, -376.0, zr_north(), [], posts)
	_fence(-326.0, -376.0, TownLayout.ROCKVILLE_Z + 18.0, [], posts)


static func zr_north() -> float:
	return TownLayout.ROCKVILLE_Z - 20.0


static func _trees() -> void:
	var near: Array[Vector3] = []   # have a trunk collider
	var far: Array[Vector3] = []
	var x := -176.0
	while x > -318.0:
		if absf(x - TownLayout.FARM_STAND.x) > 16.0:
			far.append(Vector3(x + _rng.randf_range(-2, 2), 0, -60.0 + _rng.randf_range(-3, 3)))
		far.append(Vector3(x + _rng.randf_range(-2, 2), 0, 62.0 + _rng.randf_range(-3, 3)))
		x -= 5.0
	for px in [-140.0, -176.0, -204.0, -228.0, -262.0, -284.0, -310.0]:
		if absf(px - TownLayout.FARM_STAND.x) > 18.0:
			near.append(Vector3(px, 0, 12.0 + _rng.randf_range(0, 3)))
		if absf(px - TownLayout.ST_AUGUSTA_STOP.x) > 20.0 and absf(px + 236.0) > 12.0:
			near.append(Vector3(px + 7.0, 0, -13.0 - _rng.randf_range(0, 2)))
	for t in near:
		_wb._collider(Vector3(t.x, 1.0, t.z), Vector3(0.5, 2.0, 0.5))
	var all := near + far
	var tr: Array[Transform3D] = []
	var c1: Array[Transform3D] = []
	var c2: Array[Transform3D] = []
	var c3: Array[Transform3D] = []
	for t in all:
		var s := _rng.randf_range(0.9, 1.4)
		var b := Basis().scaled(Vector3(s, s, s))
		tr.append(Transform3D(b, t + Vector3(0, 1.0 * s, 0)))
		c1.append(Transform3D(b, t + Vector3(0, 2.6 * s, 0)))
		c2.append(Transform3D(b, t + Vector3(0, 3.9 * s, 0)))
		c3.append(Transform3D(b, t + Vector3(0, 5.2 * s, 0)))
	_multi(CharacterBuilder.cyl(0.18, 0.25, 2.0, 6), tr, _wb._mat(Color(0.3, 0.2, 0.12)), true)
	_multi(CharacterBuilder.cyl(0.0, 2.0, 2.6, 8), c1, _wb._mat(Color(0.13, 0.3, 0.2).lerp(Color(0.85, 0.9, 0.95), 0.25)), true)
	_multi(CharacterBuilder.cyl(0.0, 1.55, 2.6, 8), c2, _wb._mat(Color(0.13, 0.3, 0.2).lerp(Color(0.85, 0.9, 0.95), 0.35)), true)
	_multi(CharacterBuilder.cyl(0.0, 1.1, 2.6, 8), c3, _wb._mat(Color(0.13, 0.3, 0.2).lerp(Color(0.85, 0.9, 0.95), 0.45)), true)


static func _poles() -> void:
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var x := -216.0
	var xs: Array[float] = []
	while x > -318.0:
		poles.append(Transform3D(Basis.IDENTITY, Vector3(x, 4.5, -10.5)))
		arms.append(Transform3D(Basis.IDENTITY, Vector3(x, 8.4, -10.5)))
		_wb._collider(Vector3(x, 4.5, -10.5), Vector3(0.35, 9.0, 0.35))
		xs.append(x)
		x -= 40.0
	_multi(CharacterBuilder.cyl(0.14, 0.18, 9.0, 6), poles, _wb._mat(Color(0.35, 0.26, 0.18)))
	_multi(CharacterBuilder.box(Vector3(0.15, 0.15, 2.4)), arms, _wb._mat(Color(0.3, 0.22, 0.15)))
	var xa: float = xs[0]
	var xb: float = xs[xs.size() - 1]
	for dz in [-0.9, 0.0, 0.9]:
		_wb._deco(Vector3((xa + xb) * 0.5, 8.35, -10.5 + dz), Vector3(xa - xb, 0.03, 0.03), Color(0.1, 0.1, 0.12), _wb)


# ------------------------------------------------------------------ road ends
static func _road_ends() -> void:
	# highway end at the jog: hay bales and a chevron board where the road turns south
	_wb._collider(Vector3(HWY_END_X - 5.0, 0.7, 0.0), Vector3(1.4, 1.4, 11.0))
	for i in 8:
		_kit.hay_square(Vector3(HWY_END_X - 5.0, 0.4, -4.9 + i * 1.4), PI * 0.5)
	for i in 7:
		_kit.hay_square(Vector3(HWY_END_X - 5.0, 1.2, -4.2 + i * 1.4), PI * 0.5, i % 2 == 0)
	var board: MeshInstance3D = _wb._deco(Vector3(HWY_END_X - 3.9, 2.4, 0.0), Vector3(0.15, 2.0, 9.0), Color(0.95, 0.8, 0.1), _wb)
	board.name = "ChevronBoard"
	_wb._label(_wb, "<<  TURN SOUTH  <<", Vector3(HWY_END_X - 3.8, 2.4, 0.0), 0.5, Color(0.05, 0.05, 0.05), PI / 2.0)
	# dead ends of Main Street and Cross Street
	_wb._barrier(TownLayout.ROCKVILLE_X_WEST - 3.0, TownLayout.ROCKVILLE_Z, PI / 2.0)
	_wb._barrier(TownLayout.ROCKVILLE_CROSS_X, -53.0, 0.0)
	_wb._barrier(TownLayout.ROCKVILLE_CROSS_X, 61.0, 0.0)


# ------------------------------------------------------------------ helper
static func _multi(mesh: Mesh, xf: Array[Transform3D], mat: Material, far := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if far:
		mmi.visibility_range_end = FAR
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wb.add_child(mmi)
	return mmi
