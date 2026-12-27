class_name SouthMetro
extends RefCounted
## Everything beyond the old town: St. Cloud Sky Central airport to the east, US 10 south out of Sauk
## Rapids, the Mississippi, Minneapolis (see Minneapolis) and the Minneapolis airport below it. Scenery is
## Blender models batched by MetroKit; solid things get plain box colliders.

const Kit := preload("res://scripts/world/metro_kit.gd")
const Signs := preload("res://scripts/world/road_signs.gd")
const City := preload("res://scripts/world/minneapolis.gd")
const Solids := preload("res://scripts/world/sign_solids.gd")
const TownNames := preload("res://scripts/world/town_names.gd")
const Traffic := preload("res://scripts/world/metro_traffic.gd")

const HWY_X := 186.0                                   # Benton Drive carries on south
const STC := Rect2(256.0, -98.0, 304.0, 196.0)         # x, z, w, d
const METRO := Rect2(40.0, 98.0, 520.0, 802.0)
const COLS: Array[float] = [96.0, 186.0, 280.0, 376.0, 472.0]
const ROWS: Array[float] = [312.0, 372.0, 444.0, 520.0]
const ROAD_W := 10.0
const ARCH_X := 330.0                                  # Stone Arch Bridge (on foot)
const AIR_ROAD_X := 280.0
const SIDE_STREETS: Array[float] = [585.0, 645.0]
const SIDE_X0 := 100.0
const SIDE_X1 := 460.0
const HWY_Z0 := 62.0

const PURPLE := Color(0.3, 0.13, 0.48)
const GOLD := Color(0.98, 0.78, 0.18)
const ASPHALT := Color(0.17, 0.19, 0.23)
const CONCRETE := Color(0.62, 0.65, 0.7)
const SIDEWALK := Color(0.55, 0.59, 0.66)
const SNOW := Color(0.9, 0.93, 0.98)
const PAINT := Color(0.93, 0.93, 0.9)
const CAR_TINTS := [Color(0.55, 0.08, 0.08), Color(0.1, 0.2, 0.45), Color(0.6, 0.62, 0.66), Color(0.08, 0.09, 0.1),
	Color(0.12, 0.3, 0.2), Color(0.75, 0.55, 0.15), Color(0.8, 0.82, 0.85)]
const HOUSE_TINTS := [Color(1, 1, 1), Color(0.75, 0.82, 0.92), Color(0.92, 0.72, 0.62), Color(0.78, 0.86, 0.72), Color(0.95, 0.9, 0.68)]

## Where the aircraft wait: [kind, position, heading].
const PARKED := [
	["plane", Vector3(330.0, 0.1, 40.0), -PI / 2.0],
	["heli", Vector3(312.0, 0.1, -8.0), PI],
	["plane", Vector3(130.0, 0.1, 800.0), -PI / 2.0],
	["heli", Vector3(186.0, 0.1, 736.0), 0.0],
]


static func _bezier(a: Vector2, b: Vector2, c: Vector2, d: Vector2, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(a.bezier_interpolate(b, c, d, float(i) / n))
	return out


## US 10: out of Sauk Rapids it sweeps south-east across country and crosses the river into downtown.
static func highway() -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(HWY_X, HWY_Z0)])
	pts.append_array(_bezier(Vector2(HWY_X, 100), Vector2(HWY_X, 178), Vector2(280, 150), Vector2(280, 232), 24))
	pts.append(Vector2(280, ROWS[0]))
	return pts


## The Mississippi's centre line at x: it swings north and south on its way east.
static func river_z(x: float) -> float:
	return 250.0 + 16.0 * sin((x - 100.0) / 110.0)


## The two residential streets wind a little; they meet the airport road square on.
static func street_z(x: float, s: float) -> float:
	return s + 6.0 * sin((x - AIR_ROAD_X) * PI / 90.0)


static func street(s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var x := SIDE_X0
	while x <= SIDE_X1:
		out.append(Vector2(x, street_z(x, s)))
		x += 6.0
	return out


## The ramp that leaves the Sky Central road and sweeps up to the terminal's landside.
static func stc_ramp() -> PackedVector2Array:
	return _bezier(Vector2(262, 0), Vector2(284, 0), Vector2(290, -16), Vector2(290, -62), 14)


## The MSP drop-off loop, between the two car parks.
static func msp_loop() -> PackedVector2Array:
	var out := _bezier(Vector2(280, 652), Vector2(262, 668), Vector2(264, 694), Vector2(280, 694), 12)
	out.append_array(_bezier(Vector2(280, 694), Vector2(296, 694), Vector2(298, 668), Vector2(280, 652), 12))
	return out


## Every curved road as [centre line, width].
static func curves() -> Array:
	var out := [[highway(), ROAD_W], [stc_ramp(), 9.0], [msp_loop(), 6.0]]
	for s in SIDE_STREETS:
		out.append([street(s), ROAD_W])
	return out


## Metres from `p` to the nearest point of a polyline.
static func distance_to(pts: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in pts.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best


static func _strip_rects(pts: PackedVector2Array, width: float, out: Array[Rect2]) -> void:
	var line := Kit.resample(pts, 6.0)
	for i in line.size() - 1:
		out.append(Rect2(line[i], Vector2.ZERO).expand(line[i + 1]).grow(width * 0.5))


## Road rectangles beyond the old town, for the minimap (x, z, w, d).
static func road_rects() -> Array[Rect2]:
	var h := ROAD_W * 0.5
	var out: Array[Rect2] = []
	for c: Array in curves():
		_strip_rects(c[0], c[1], out)
	for z in ROWS:
		out.append(Rect2(COLS[0] - h, z - h, COLS[-1] - COLS[0] + ROAD_W, ROAD_W))
	for x in COLS:
		out.append(Rect2(x - h, ROWS[0], ROAD_W, ROWS[-1] - ROWS[0]))
	out.append(Rect2(AIR_ROAD_X - h, ROWS[-1], ROAD_W, 652.0 - ROWS[-1]))
	out.append(Rect2(230.0, -h, 34.0, ROAD_W))      # out to Sky Central
	out.append(Rect2(ARCH_X - 4.0, river_z(ARCH_X) - 19.0, 8.0, 38.0))   # Stone Arch Bridge
	return out


static func water_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var x := METRO.position.x
	while x < METRO.end.x:
		out.append(Rect2(x, river_z(x + 6.0) - 19.0, 12.0, 38.0))
		x += 12.0
	return out


static func runway_rects() -> Array[Rect2]:
	return [Rect2(296.0, 30.0, 252.0, 20.0), Rect2(90.0, 794.0, 450.0, 20.0), Rect2(90.0, 844.0, 450.0, 20.0)]


static func extend_graph(graph: RoadGraph) -> void:
	var shared := {}
	for z in ROWS:
		graph.add_row(z, COLS, shared)
	for x in COLS:
		graph.add_column(x, ROWS, shared)
	# US 10 joins the end of Benton Drive to Washington Avenue
	var line := Kit.resample(highway(), 30.0)
	var prev := graph.nearest(Vector3(HWY_X, 0, HWY_Z0))
	for i in range(1, line.size()):
		var key := Vector2(line[i].x, line[i].y)
		var last := i == line.size() - 1
		var id: int = shared[Vector2(AIR_ROAD_X, ROWS[0])] if last else graph.add_point(Vector3(key.x, 0, key.y))
		graph.link(prev, id)
		prev = id
	graph.refresh_ends()


static func build(wb: Node3D) -> void:
	var root := Node3D.new()
	root.name = "SouthMetro"
	wb.add_child(root)
	var kit := Kit.new(wb, root)
	_ground(wb, kit)
	_roads(kit)
	_sky_central(kit)
	City.build(kit)
	_suburbs(kit)
	_msp(kit)
	_signs(kit)
	TownNames.build(kit)
	kit.flush()
	if WorldBuilder.story_interiors:
		var traffic := Traffic.new()
		traffic.name = "MetroTraffic"
		traffic.add_to_group("metro_traffic")
		root.add_child(traffic)


static func rect(kit: Kit, x0: float, z0: float, x1: float, z1: float, y: float, color: Color, cull: int = Kit.FAR) -> void:
	kit.slab(Vector3((x0 + x1) * 0.5, y - 0.02, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.04, z1 - z0), color, cull)


static func _ground(wb: Node3D, kit: Kit) -> void:
	wb._solid(Vector3(416.0, -0.5, 0.0), Vector3(304.0, 1.0, 260.0), SNOW, null, 1.0)
	wb._solid(Vector3(300.0, -0.5, 521.0), Vector3(536.0, 1.0, 782.0), SNOW, null, 1.0)
	# snowfields to the west of the metro: seen from the air, never reached (the boundary wall is at x=40)
	wb._deco(Vector3(-266.0, -0.05, 521.0), Vector3(596.0, 0.1, 782.0), SNOW, null, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 320
	for i in 420:
		var p := Vector3(rng.randf_range(-540.0, 34.0), 0, rng.randf_range(140.0, 890.0))
		if absf(p.z - river_z(clampf(p.x, METRO.position.x, METRO.end.x))) < 23.0:
			continue
		kit.put("pine", p, rng.randf() * TAU, Kit.MID, Color.WHITE, Vector3.ONE * rng.randf_range(0.8, 1.5))


static func _lanes(kit: Kit, a: Vector2, b: Vector2) -> void:
	var d := b - a
	var n := int(d.length() / 6.0)
	for i in n:
		var p := a + d * ((i + 0.5) / n)
		kit.slab(Vector3(p.x, 0.045, p.y), Vector3(0.22, 0.02, 2.6) if absf(d.y) > absf(d.x) else Vector3(2.6, 0.02, 0.22), GOLD, Kit.NEAR)


static func _crosswalk(kit: Kit, c: Vector2, along_x: bool) -> void:
	for i in 6:
		var off := -3.75 + i * 1.5
		kit.slab(Vector3(c.x + (0.0 if along_x else off), 0.046, c.y + (off if along_x else 0.0)),
			Vector3(2.4, 0.02, 0.6) if along_x else Vector3(0.6, 0.02, 2.4), PAINT, Kit.NEAR)


static func _lamp(kit: Kit, p: Vector3, yaw: float, banner := false) -> void:
	kit.put("lamp", p, yaw, Kit.MID)
	if banner:
		kit.put("banner", p, yaw + PI * 0.5, Kit.NEAR)
	kit.wall(p + Vector3(0, 2.0, 0), Vector3(0.3, 4.0, 0.3))


static func _roads(kit: Kit) -> void:
	var h := ROAD_W * 0.5
	# US 10 sweeping down to the river and into town
	var us10 := highway()
	kit.ribbon(us10, ROAD_W + 3.2, 0.022, SIDEWALK)
	kit.ribbon(us10, ROAD_W, 0.043, ASPHALT)
	kit.ribbon(us10, 0.22, 0.056, GOLD, 0.0, 3.0, Kit.MID)
	for side: float in [-4.5, 4.5]:
		kit.ribbon(us10, 0.18, 0.056, PAINT, side, 0.0, Kit.MID)
	var d := 50.0
	while d < 260.0:
		var at: Array = Kit.at_length(us10, d)
		var p: Vector2 = at[0]
		var right := Vector2(-(at[1] as Vector2).y, (at[1] as Vector2).x)
		if absf(p.y - river_z(p.x)) > 27.0:
			var q := p + right * 8.0
			_lamp(kit, Vector3(q.x, 0, q.y), atan2(-right.x, -right.y))
		d += 34.0
	# downtown grid: rows run through, columns fill between them so nothing overlaps
	for r in ROWS:
		rect(kit, COLS[0] - h, r - h, COLS[-1] + h, r + h, 0.04, ASPHALT)
		for side: float in [-1.0, 1.0]:
			for i in COLS.size() - 1:
				rect(kit, COLS[i] + h, r + side * 7.0 - 2.0, COLS[i + 1] - h, r + side * 7.0 + 2.0, 0.025, SIDEWALK)
		for i in COLS.size() - 1:
			_lanes(kit, Vector2(COLS[i] + 8.0, r), Vector2(COLS[i + 1] - 8.0, r))
	for x in COLS:
		for j in ROWS.size() - 1:
			rect(kit, x - h, ROWS[j] + h, x + h, ROWS[j + 1] - h, 0.04, ASPHALT)
			_lanes(kit, Vector2(x, ROWS[j] + 8.0), Vector2(x, ROWS[j + 1] - 8.0))
			for side: float in [-1.0, 1.0]:
				rect(kit, x + side * 7.0 - 2.0, ROWS[j] + 9.0, x + side * 7.0 + 2.0, ROWS[j + 1] - 9.0, 0.025, SIDEWALK)
		for r in ROWS:
			if r > ROWS[0]:
				_crosswalk(kit, Vector2(x, r - 6.6), false)
			if r < ROWS[-1]:
				_crosswalk(kit, Vector2(x, r + 6.6), false)
	# streetlights stand at the back of the sidewalk, Vikings banners on the streets round the stadium
	for r in ROWS:
		var x := COLS[0] + 20.0
		while x < COLS[-1] - 10.0:
			if not _near_col(x):
				_lamp(kit, Vector3(x, 0, r - 8.4), 0.0, (r == ROWS[2] or r == ROWS[1]) and x > 300.0)
				_lamp(kit, Vector3(x + 14.0, 0, r + 8.4), PI, (r == ROWS[2] or r == ROWS[1]) and x + 14.0 > 300.0)
			x += 32.0
	# the airport road, its drop-off loop and the two winding streets of houses
	rect(kit, AIR_ROAD_X - h, ROWS[-1] + h, AIR_ROAD_X + h, 653.0, 0.04, ASPHALT)
	_lanes(kit, Vector2(AIR_ROAD_X, ROWS[-1] + 12.0), Vector2(AIR_ROAD_X, 650.0))
	kit.ribbon(msp_loop(), 6.0, 0.044, ASPHALT)
	kit.ribbon(msp_loop(), 0.16, 0.057, PAINT, 0.0, 2.0, Kit.MID)
	var z := ROWS[-1] + 26.0
	while z < 650.0:
		if absf(z - 585.0) > 12.0 and absf(z - 645.0) > 12.0:
			_lamp(kit, Vector3(AIR_ROAD_X + 7.6, 0, z), -PI * 0.5)
		z += 34.0
	for s in SIDE_STREETS:
		var line := street(s)
		kit.ribbon(line, ROAD_W + 4.0, 0.021, SIDEWALK)
		kit.ribbon(line, ROAD_W, 0.041 if s < 600.0 else 0.042, ASPHALT)
		kit.ribbon(line, 0.2, 0.055, GOLD, 0.0, 3.0, Kit.NEAR)
		var x := SIDE_X0 + 20.0
		while x < SIDE_X1:
			if absf(x - AIR_ROAD_X) > 12.0:
				_lamp(kit, Vector3(x, 0, street_z(x, s) - 7.6), 0.0)
			x += 44.0
	# the road out to Sky Central and the ramp up to its front door
	rect(kit, 230.0, -h, 264.0, h, 0.04, ASPHALT)
	_lanes(kit, Vector2(232, 0), Vector2(262, 0))
	kit.ribbon(stc_ramp(), 9.0, 0.045, ASPHALT)
	kit.ribbon(stc_ramp(), 0.18, 0.058, GOLD, 0.0, 2.5, Kit.MID)


static func _near_col(x: float) -> bool:
	for c in COLS:
		if absf(x - c) < 11.0 or absf(x + 14.0 - c) < 11.0:
			return true
	return false


static func house(kit: Kit, p: Vector3, yaw: float, tint: Color) -> void:
	kit.put("house", p, yaw, Kit.MID, tint)
	kit.wall(p + Vector3(0, 2.0, 0), Vector3(9.0, 4.0, 7.0), yaw)


## A real car that SceneryCars makes drivable when Aaron walks up to it. `yaw` 0 parks it along z.
## The metro is built after StaticMerge, so each look is folded into one mesh here and shared.
static func parked(kit: Kit, p: Vector3, yaw: float, tint: Color) -> void:
	var mix: Array = VehicleBuilder.PARKED_MIX
	var style: String = mix[absi(int(p.x * 7.0 + p.z * 3.0)) % mix.size()]
	var color := Color(0.95, 0.72, 0.03) if style == "taxi" else tint
	var car := Node3D.new()
	car.name = "MetroCar"
	kit.wb.add_child(car)
	car.position = p
	car.rotation.y = yaw + PI      # VehicleBuilder faces -Z
	var size := Vector3(1.95, 1.5, 4.7)
	var body: StaticBody3D = kit.wb._collider(p + Vector3(0, 0.75, 0), size)
	body.rotation.y = yaw
	var full := MeshInstance3D.new()
	full.mesh = _folded(style, color)
	full.visibility_range_end = FULL_CAR
	car.add_child(full)
	car.add_child(stand_in(color))
	preload("res://scripts/world/scenery_cars.gd").tag(car, "car", style, color, body)


static var _folds := {}


static func _folded(style: String, color: Color) -> Mesh:
	var key := "%s|%s" % [style, color.to_html()]
	if not _folds.has(key):
		var model := VehicleBuilder.build(style, color, false, false)
		var parts: Array[MeshInstance3D] = []
		for n in model.find_children("*", "MeshInstance3D", true, false):
			if (n as MeshInstance3D).mesh != null and StaticMerge._shown_within(n, model):
				parts.append(n)
		_folds[key] = StaticMerge._bake_proxy(model, parts)[0]
		model.free()
	return _folds[key]


const FULL_CAR := 40.0    # metres: beyond this a metro car is one cheap mesh
const STAND_IN_END := 140.0
static var _tints := {}


## The one-surface Blender car, for distance only. Child of a VehicleBuilder car (which faces -Z).
static func stand_in(tint: Color) -> MeshInstance3D:
	if not _tints.has(tint):
		var m: StandardMaterial3D = Kit.material().duplicate()
		m.albedo_color = tint
		_tints[tint] = m
	var far := MeshInstance3D.new()
	far.name = "StandIn"
	far.mesh = Kit.mesh("car")
	far.material_override = _tints[tint]
	far.rotation.y = PI
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.visibility_range_begin = FULL_CAR
	far.visibility_range_end = STAND_IN_END
	return far



static func _lot(kit: Kit, x0: float, x1: float, z: float, rng: RandomNumberGenerator) -> void:
	rect(kit, x0 - 2.0, z - 3.5, x1 + 2.0, z + 3.5, 0.03, Color(0.24, 0.26, 0.3), Kit.MID)
	var x := x0
	while x <= x1:
		rect(kit, x + 1.55, z - 2.6, x + 1.65, z + 2.6, 0.045, PAINT, Kit.NEAR)
		if rng.randf() < 0.45:   # real cars cost more to draw than the old stand-ins
			parked(kit, Vector3(x, 0, z), PI if rng.randf() < 0.3 else 0.0, CAR_TINTS[rng.randi() % CAR_TINTS.size()])
		x += 3.2


## North-east Minneapolis above the river, the residential south side, and pines round the edges.
static func _suburbs(kit: Kit) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 763
	var us10 := highway()
	for row in [[152.0, 0.0], [196.0, PI]]:
		for x: float in [112.0, 134.0, 156.0, 228.0, 250.0, 272.0, 312.0, 334.0, 356.0, 404.0, 426.0, 448.0]:
			if distance_to(us10, Vector2(x, row[0])) < 17.0:
				continue
			house(kit, Vector3(x, 0, row[0]), row[1], HOUSE_TINTS[rng.randi() % HOUSE_TINTS.size()])
			if rng.randf() < 0.45 and distance_to(us10, Vector2(x + 6.8, row[0])) > 12.0:
				parked(kit, Vector3(x + 6.8, 0, row[0]), 0.0, CAR_TINTS[rng.randi() % CAR_TINTS.size()])
	# [street, side of it]
	for spec in [[585.0, -1.0], [585.0, 1.0], [645.0, -1.0], [645.0, 1.0]]:
		var x := 112.0
		while x < 456.0:
			if absf(x - AIR_ROAD_X) > 16.0 and not (spec[0] == 645.0 and spec[1] > 0.0 and x > 190.0 and x < 370.0):
				var z: float = street_z(x, spec[0]) + 13.5 * spec[1]
				var lean := atan2(street_z(x + 2.0, spec[0]) - street_z(x - 2.0, spec[0]), 4.0)
				house(kit, Vector3(x, 0, z), (0.0 if spec[1] < 0.0 else PI) - lean, HOUSE_TINTS[rng.randi() % HOUSE_TINTS.size()])
				if rng.randf() < 0.4:
					var cz: float = street_z(x + 7.5, spec[0]) + 13.5 * spec[1]
					parked(kit, Vector3(x + 7.5, 0, cz), -lean, CAR_TINTS[rng.randi() % CAR_TINTS.size()])
			x += 23.0
	for x: float in [128.0, 170.0, 232.0, 330.0, 388.0, 440.0]:
		kit.put("apartment", Vector3(x, 0, 543.0), 0.0, Kit.MID, HOUSE_TINTS[rng.randi() % HOUSE_TINTS.size()])
		kit.wall(Vector3(x, 5.0, 543.0), Vector3(22.0, 10.0, 10.0))
	# pines wherever there is nothing else
	for area: Rect2 in [Rect2(44, 104, 44, 126), Rect2(486, 104, 68, 126), Rect2(44, 282, 40, 240), Rect2(486, 282, 68, 240),
			Rect2(44, 530, 46, 150), Rect2(470, 530, 84, 150), Rect2(196, 105, 24, 126), Rect2(44, 690, 40, 190)]:
		for i in int(area.get_area() / 320.0):
			var p := Vector3(rng.randf_range(area.position.x, area.end.x), 0, rng.randf_range(area.position.y, area.end.y))
			if distance_to(us10, Vector2(p.x, p.z)) < 12.0 or absf(p.z - river_z(p.x)) < 23.0:
				continue
			kit.put("pine", p, rng.randf() * TAU, Kit.MID, Color.WHITE, Vector3.ONE * rng.randf_range(0.8, 1.35))
			kit.wall(p + Vector3(0, 1.0, 0), Vector3(0.5, 2.0, 0.5))


static func _runway(kit: Kit, x0: float, x1: float, z: float) -> void:
	rect(kit, x0, z - 10.0, x1, z + 10.0, 0.04, Color(0.13, 0.14, 0.17))
	var x := x0 + 14.0
	while x < x1 - 14.0:
		rect(kit, x, z - 0.3, x + 7.0, z + 0.3, 0.06, PAINT, Kit.MID)
		x += 14.0
	for end: float in [x0 + 4.0, x1 - 10.0]:
		for i in 6:
			rect(kit, end, z - 8.0 + i * 3.0, end + 6.0, z - 6.8 + i * 3.0, 0.06, PAINT, Kit.MID)
	x = x0
	while x <= x1:
		for side in [-11.0, 11.0]:
			kit.slab(Vector3(x, 0.18, z + side), Vector3(0.25, 0.35, 0.25), Color(0.3, 0.6, 1.0), Kit.MID, true)
		x += 16.0


static func _hangar(kit: Kit, pos: Vector3, w: float, text: String) -> void:
	kit.put("hangar", pos, 0.0, Kit.MID, Color.WHITE, Vector3(w / 20.0, 1, 1))
	kit.wall(pos + Vector3(0, 4.0, -7.0), Vector3(w, 8.0, 0.5))
	for sx: float in [-1.0, 1.0]:
		kit.wall(pos + Vector3(sx * w * 0.5, 4.0, 0), Vector3(0.5, 8.0, 14.0))
	kit.fit_label(text, pos + Vector3(0, 7.4, 7.55), w * 0.75, 1.3)
	kit.fit_label(text, pos + Vector3(0, 4.5, -7.3), w * 0.8, 1.6, Color(0.96, 0.96, 0.9), PI)


static func _terminal(kit: Kit, pos: Vector3, model: String, w: float, name_text: String, sub: String) -> void:
	kit.put(model, pos, 0.0, Kit.FAR)
	kit.wall(pos + Vector3(0, 3.8, 0), Vector3(w, 7.6, 12.0))
	for yaw: float in [0.0, PI]:
		var f := Vector3(0, 0, 1.0 if yaw == 0.0 else -1.0)
		kit.fit_label(name_text, pos + Vector3(0, 6.2, 0) + f * 6.12, w - 4.0, 1.4, Color(0.1, 0.16, 0.3), yaw, 220.0)
		kit.fit_label(sub, pos + Vector3(0, 5.0, 0) + f * 6.12, w - 6.0, 0.8, Color(0.45, 0.28, 0.02), yaw, 140.0)
	var tower := pos + Vector3(w * 0.5 + 8.0, 0, 0)
	kit.put("control_tower", tower, 0.0, Kit.FAR)
	kit.wall(tower + Vector3(0, 9.0, 0), Vector3(3.6, 18.0, 3.6))


static func _sky_central(kit: Kit) -> void:
	rect(kit, 296.0, -34.0, 372.0, 24.0, 0.035, CONCRETE)          # apron
	rect(kit, 312.0, 24.0, 324.0, 30.0, 0.037, CONCRETE)           # taxiway
	_runway(kit, 296.0, 548.0, 40.0)
	_terminal(kit, Vector3(334.0, 0, -44.0), "terminal_small", 34.0, "SKY CENTRAL", "ST. CLOUD REGIONAL  STC")
	_hangar(kit, Vector3(402.0, 0, -20.0), 20.0, "PETE'S FLYING SERVICE")
	_hangar(kit, Vector3(428.0, 0, -20.0), 20.0, "NORTHSTAR AIR")
	# public side, north of the terminal: walk, car park, and a few pines
	rect(kit, 294.0, -57.0, 380.0, -52.0, 0.025, SIDEWALK, Kit.MID)
	var rng := RandomNumberGenerator.new()
	rng.seed = 56301
	_lot(kit, 300.0, 376.0, -64.0, rng)
	_lot(kit, 300.0, 376.0, -78.0, rng)
	for x: float in [308.0, 348.0, 372.0]:
		_lamp(kit, Vector3(x, 0, -71.0), 0.0)
	for i in 26:
		var p := Vector3(rng.randf_range(262.0, 280.0), 0, rng.randf_range(-92.0, -16.0))
		kit.put("pine", p, rng.randf() * TAU, Kit.MID)
		kit.wall(p + Vector3(0, 1.0, 0), Vector3(0.5, 2.0, 0.5))


static func _msp(kit: Kit) -> void:
	rect(kit, 110.0, 714.0, 440.0, 790.0, 0.035, CONCRETE)         # apron (airfield side)
	rect(kit, 110.0, 690.0, 440.0, 714.0, 0.033, SIDEWALK)         # public frontage
	_runway(kit, 90.0, 540.0, 804.0)
	_runway(kit, 90.0, 540.0, 854.0)
	_terminal(kit, Vector3(280.0, 0, 704.0), "terminal_big", 90.0, "MINNEAPOLIS-ST. PAUL", "TERMINAL 1  MSP")
	_hangar(kit, Vector3(140.0, 0, 706.0), 26.0, "SUN COUNTY CARGO")
	_hangar(kit, Vector3(420.0, 0, 706.0), 26.0, "LOON AIR")
	var rng := RandomNumberGenerator.new()
	rng.seed = 55111
	for z: float in [668.0, 682.0]:
		_lot(kit, 202.0, 268.0, z, rng)
		_lot(kit, 292.0, 358.0, z, rng)
	for x: float in [204.0, 236.0, 320.0, 356.0]:
		_lamp(kit, Vector3(x, 0, 675.0), 0.0)


## [position, yaw] beside US 10, `d` metres along it: `north` puts it on the northbound driver's right.
static func beside(d: float, off: float, north := false) -> Array:
	var at: Array = Kit.at_length(highway(), d)
	var dir: Vector2 = at[1]
	if north:
		dir = -dir
	var p: Vector2 = (at[0] as Vector2) + Vector2(-dir.y, dir.x) * off
	return [Vector3(p.x, 0, p.y), atan2(-dir.x, -dir.y)]


static func _on_hwy(kit: Kit, d: float, off: float, north: bool, text: String, w: float, h: float) -> void:
	var b := beside(d, off, north)
	Signs.guide(kit, b[0], b[1], text, w, h)


## Route shields, speed limits and the guide boards that lead the drive to both airports and back.
static func _signs(kit: Kit) -> void:
	var n := PI          # read by southbound traffic
	var e := PI * 0.5    # read by westbound traffic
	var w := -PI * 0.5   # read by eastbound traffic
	var b := beside(14.0, 7.6)
	Signs.route(kit, b[0], b[1], "us", 10, "SOUTH")
	_on_hwy(kit, 40.0, 12.0, false, "Minneapolis  65\nMSP Airport  72", 8.0, 2.2)
	b = beside(70.0, 7.6)
	Signs.speed(kit, b[0], b[1], 60)
	_on_hwy(kit, 112.0, 11.0, false, "Mississippi River\n1/4 MILE", 6.0, 1.8)
	_on_hwy(kit, 150.0, 12.0, false, "EXIT 1  Washington Ave\nDowntown  1/4 MILE", 8.0, 2.2)
	Signs.guide(kit, Vector3(AIR_ROAD_X, 0, 292.0), n, "< EXIT 1  MSP AIRPORT     DOWNTOWN >", 13.0, 1.8, 14.0)
	b = beside(30.0, 7.6, true)
	Signs.route(kit, b[0], b[1], "us", 10, "NORTH")
	_on_hwy(kit, 215.0, 12.0, true, "Sauk Rapids  64\nSt. Cloud  65", 8.0, 2.2)
	b = beside(190.0, 7.6, true)
	Signs.speed(kit, b[0], b[1], 60)
	# downtown: the way to MSP and back, each announced before the turn
	Signs.guide(kit, Vector3(362.0, 0, 320.5), e, "MSP Airport\nNicollet Mall  <  500 FT", 6.5, 1.8)
	Signs.guide(kit, Vector3(198.0, 0, 303.5), w, "US 10 NORTH\nNicollet Mall  <  500 FT", 6.5, 1.8)
	Signs.route(kit, Vector3(288.0, 0, 304.0), 0.0, "us", 10, "NORTH")
	Signs.guide(kit, Vector3(272.0, 0, 534.0), n, "MSP Terminal 1\n1/2 MILE  ^", 6.5, 1.8)
	Signs.guide(kit, Vector3(272.0, 0, 622.0), n, "Departures  ^\nParking  < >  500 FT", 6.5, 1.8)
	Signs.guide(kit, Vector3(288.5, 0, 612.0), 0.0, "Downtown\nUS 10 North  ^", 6.5, 1.8)
	Signs.speed(kit, Vector3(272.5, 0, 560.0), n, 30)
	for s in SIDE_STREETS:
		Signs.stop(kit, Vector3(AIR_ROAD_X - 6.5, 0, s - 7.0), w)
		Signs.stop(kit, Vector3(AIR_ROAD_X + 6.5, 0, s + 7.0), e)
		Signs.street(kit, Vector3(AIR_ROAD_X + 6.5, 0, s - 7.0), "34th Ave" if s < 600.0 else "66th St", "Airport Rd")
	Signs.yield_sign(kit, Vector3(284.0, 0, 650.0), n)
	Signs.yield_sign(kit, Vector3(296.0, 0, -12.0), 0.0)
	# Sky Central turnoff, signed from every way in
	Signs.guide(kit, Vector3(168.0, 0, 8.5), w, "SKY CENTRAL Airport\n1/4 MILE  ^", 5.0, 1.7)
	Signs.guide(kit, Vector3(193.5, 0, 19.0), 0.0, "SKY CENTRAL\nAirport  >", 4.4, 1.6)
	Signs.guide(kit, Vector3(178.5, 0, -19.0), n, "SKY CENTRAL\n<  Airport", 4.4, 1.6)
	Signs.guide(kit, Vector3(246.0, 0, -8.0), w, "DEPARTURES  <\nPARKING  <  500 FT", 5.0, 1.7)
	# the restricted-area boards are AirportSecurity's; make them something to walk into
	for f: Dictionary in AirportSecurity.FIELDS:
		for sign: Array in f["signs"]:
			Solids.add(kit.wb, (sign[0] as Vector3) + Vector3(0, 1.15, 0), Vector3(2.6, 2.3, 0.14), sign[1], true)
