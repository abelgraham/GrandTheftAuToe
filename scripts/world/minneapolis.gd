extends RefCounted
## The city: the Mississippi and its two crossings, the downtown blocks and their landmarks. Government
## buildings and public places carry their real names; business names are scenery signs only. The block
## north-west of the highway belongs to the side story (FraudStory) and carries no real names.

const Kit := preload("res://scripts/world/metro_kit.gd")
const Signs := preload("res://scripts/world/road_signs.gd")
const Solids := preload("res://scripts/world/sign_solids.gd")
const GOLD := Color(0.98, 0.78, 0.18)
const PURPLE := Color(0.3, 0.13, 0.48)
const WATER := Color(0.3, 0.46, 0.64)
const ICE := Color(0.72, 0.82, 0.9)
const BANK := Color(0.86, 0.9, 0.96)
const ROWS_NAMES := ["Washington Ave", "4th St", "6th St", "Franklin Ave"]
const COL_NAMES := ["1st Ave N", "Hennepin Ave", "Nicollet Mall", "Park Ave", "Cedar Ave"]
const BIZ := ["TARGET", "CARIBOU COFFEE", "BEST BUY", "CUB FOODS", "HOLIDAY", "DAYTON'S", "MURRAY'S", "MATT'S BAR",
	"GRUMPY'S", "AL'S BREAKFAST"]


static func build(kit: Kit) -> void:
	_river(kit)
	_street_names(kit)
	_government(kit)
	_downtown(kit)
	_stadium(kit)
	_parks_and_plaza(kit)
	_ballpark(kit)
	_homes(kit)


static func _solid_model(kit: Kit, model: String, pos: Vector3, size: Vector3, yaw := 0.0, cull: int = Kit.FAR) -> void:
	kit.put(model, pos, yaw, cull)
	kit.wall(pos + Vector3(0, size.y * 0.5, 0), size, yaw)


## A name board readable from the street; `face` is +1 south or -1 north.
static func _nameplate(kit: Kit, text: String, pos: Vector3, w: float, h := 1.5, color := Color(0.96, 0.96, 0.9), far := 200.0) -> void:
	for yaw: float in [0.0, PI]:
		var f := Vector3(0, 0, 0.06 if yaw == 0.0 else -0.06)
		kit.fit_label(text, pos + f, w, h, color, yaw, far)
	kit.slab(pos, Vector3(w + 0.8, h + 0.3, 0.1), Color(0.08, 0.1, 0.14), Kit.MID)
	for sx: float in [-1.0, 1.0]:
		var at := pos + Vector3(sx * w * 0.42, 0, 0)
		kit.put("post", Vector3(at.x, 0, at.z), 0.0, Kit.NEAR, Color.WHITE, Vector3(1.4, pos.y, 1.4))
		kit.wall(Vector3(at.x, 1.2, at.z), Vector3(0.22, 2.4, 0.22))


static func _river_line() -> PackedVector2Array:
	var out := PackedVector2Array()
	var x := -560.0
	while x <= 560.0:
		out.append(Vector2(x, SouthMetro.river_z(clampf(x, 40.0, 560.0))))
		x += 10.0
	return out


static func _river(kit: Kit) -> void:
	var line := _river_line()
	kit.ribbon(line, 38.0, 0.012, WATER)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1855
	for i in 90:
		var x := rng.randf_range(-540.0, 545.0)
		kit.slab(Vector3(x, 0.02, SouthMetro.river_z(clampf(x, 40.0, 560.0)) + rng.randf_range(-15.0, 15.0)),
			Vector3(rng.randf_range(3.0, 11.0), 0.012, rng.randf_range(2.0, 6.0)), ICE, Kit.MID, false, rng.randf_range(-0.3, 0.3))
	# snowbank kerbs along both bends: low enough to jump, too high for a car; open only at the bridges
	var hx := SouthMetro.AIR_ROAD_X
	var ax := SouthMetro.ARCH_X
	for side: float in [-19.5, 19.5]:
		for span: Array in [[40.0, hx - 6.0], [hx + 6.0, ax - 4.4], [ax + 4.4, 560.0]]:
			var a: float = span[0]
			while a < span[1] - 0.1:
				var c := minf(a + 8.0, span[1])
				var from := Vector2(a, SouthMetro.river_z(a) + side)
				var to := Vector2(c, SouthMetro.river_z(c) + side)
				var mid := (from + to) * 0.5
				var yaw := -(to - from).angle()
				var length := from.distance_to(to) + 0.15
				kit.wall(Vector3(mid.x, 0.3, mid.y), Vector3(length, 0.6, 1.0), yaw)
				kit.slab(Vector3(mid.x, 0.25, mid.y), Vector3(length, 0.5, 1.0), BANK, Kit.MID, false, yaw)
				a = c
	# US 10 bridge: the road ribbon carries straight across, between steel rails
	var z0 := SouthMetro.river_z(hx) - 21.0
	var z1 := SouthMetro.river_z(hx) + 21.0
	var bz := (z0 + z1) * 0.5
	for sx: float in [-6.0, 6.0]:
		kit.wall(Vector3(hx + sx, 0.55, bz), Vector3(0.4, 1.1, z1 - z0))
		for y: float in [0.55, 1.05]:
			kit.slab(Vector3(hx + sx, y, bz), Vector3(0.2, 0.14, z1 - z0), Color(0.34, 0.36, 0.42), Kit.MID)
		var z := z0
		while z <= z1:
			kit.slab(Vector3(hx + sx, 0.55, z), Vector3(0.3, 1.1, 0.3), Color(0.34, 0.36, 0.42), Kit.MID)
			z += 3.8
	# Stone Arch Bridge: on foot, from the riverfront
	var am := SouthMetro.river_z(ax)
	kit.put("arch_bridge", Vector3(ax, 0, am), 0.0, Kit.MID)
	kit.slab(Vector3(ax, 0.028, am), Vector3(8.0, 0.02, 39.0), Color(0.62, 0.55, 0.48))
	for sx: float in [-4.2, 4.2]:
		kit.wall(Vector3(ax + sx, 0.55, am), Vector3(0.6, 1.1, 37.0))
	_nameplate(kit, "STONE ARCH BRIDGE", Vector3(ax + 10.0, 2.6, am + 26.0), 7.0, 0.9)
	# riverfront walk following the south bank, and the brick mill warehouses (they also hide the shop back rooms)
	for span: Array in [[96.0, 272.0], [289.0, 470.0]]:
		var walk := PackedVector2Array()
		var x: float = span[0]
		while x <= span[1]:
			walk.append(Vector2(x, SouthMetro.river_z(x) + 23.0))
			x += 8.0
		kit.ribbon(walk, 4.0, 0.025, Color(0.55, 0.59, 0.66), 0.0, 0.0, Kit.MID)
	for wx: float in [300.0, 340.0, 380.0]:
		kit.put("warehouse", Vector3(wx, 0, 300.0), 0.0, Kit.MID)
		# walls round the room, never inside it (the back rooms are 12 x 10)
		for sx: float in [-6.5, 6.5]:
			kit.wall(Vector3(wx + sx, 3.5, 300.0), Vector3(0.4, 7.0, 11.4))
		for sz: float in [-5.5, 5.5]:
			kit.wall(Vector3(wx, 3.5, 300.0 + sz), Vector3(13.4, 7.0, 0.4))
	for i in 20:
		var px := 104.0 + i * 19.0
		if absf(px - hx) < 14.0 or absf(px - ax) < 8.0:
			continue
		var edge := SouthMetro.river_z(px)
		kit.put("pine", Vector3(px, 0, edge + 29.0), i * 1.3, Kit.MID, Color.WHITE, Vector3.ONE * 0.6)
		kit.put("bench", Vector3(px + 8.0, 0, SouthMetro.river_z(px + 8.0) + 26.0), PI, Kit.TINY)


static func _street_names(kit: Kit) -> void:
	for j in SouthMetro.ROWS.size():
		for i in SouthMetro.COLS.size():
			Signs.street(kit, Vector3(SouthMetro.COLS[i] - 5.9, 0, SouthMetro.ROWS[j] - 5.9), ROWS_NAMES[j], COL_NAMES[i])


static func _government(kit: Kit) -> void:
	_solid_model(kit, "city_hall", Vector3(214.0, 0, 342.0), Vector3(36.0, 15.0, 22.0))
	_nameplate(kit, "MINNEAPOLIS CITY HALL", Vector3(214.0, 2.6, 325.0), 10.0, 1.0)
	_solid_model(kit, "gov_center", Vector3(254.5, 0, 343.0), Vector3(28.0, 44.0, 18.0))
	_nameplate(kit, "HENNEPIN COUNTY\nGOVERNMENT CENTER", Vector3(254.5, 2.6, 326.0), 9.0, 1.5)
	_solid_model(kit, "courthouse", Vector3(309.0, 0, 345.0), Vector3(30.0, 13.0, 16.0))
	_nameplate(kit, "UNITED STATES COURTHOUSE", Vector3(309.0, 2.6, 325.0), 11.0, 1.0)
	_solid_model(kit, "library", Vector3(347.0, 0, 344.0), Vector3(30.0, 11.0, 18.0))
	_nameplate(kit, "CENTRAL LIBRARY", Vector3(347.0, 2.6, 325.0), 8.0, 1.0)
	# Mill City, down by the river
	_solid_model(kit, "mill", Vector3(424.0, 0, 352.0), Vector3(36.0, 12.0, 2.0))
	kit.wall(Vector3(424.0, 9.0, 344.0), Vector3(20.0, 18.0, 6.0))
	kit.fit_label("NORTH STAR FLOUR", Vector3(421.4, 16.0, 347.2), 17.0, 2.4, Color(0.6, 0.1, 0.08), 0.0, 260.0)
	_nameplate(kit, "MILL CITY MUSEUM", Vector3(424.0, 2.6, 325.0), 9.0, 1.0)


static func _tower(kit: Kit, model: String, pos: Vector3, size: Vector3, tint: Color, biz: String) -> void:
	kit.put(model, pos, 0.0, Kit.FAR, tint, size)
	kit.wall(pos + Vector3(0, size.y * 0.5, 0), size)
	if biz != "":
		for yaw: float in [0.0, PI]:
			var f := Vector3(0, 0, size.z * 0.5 + 0.35) * (1.0 if yaw == 0.0 else -1.0)
			kit.slab(pos + Vector3(0, 4.2, 0) + f, Vector3(size.x * 0.82, 1.5, 0.12), Color(0.1, 0.12, 0.17), Kit.MID)
			kit.fit_label(biz, pos + Vector3(0, 4.2, 0) + f * 1.008, size.x * 0.75, 1.3, Color(1, 0.97, 0.9), yaw, 160.0)


static func _downtown(kit: Kit) -> void:
	var models := ["tower_bands", "tower_ribs", "tower_grid"]
	var tints := [Color(0.85, 0.9, 1.0), Color(0.82, 0.55, 0.46), Color(0.92, 0.86, 0.72), Color(0.6, 0.72, 0.9), Color(0.7, 0.72, 0.76)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 612   # the area code
	var biz := 0
	# [centre x, centre z, width, depth, height]
	for t in [[123.0, 392.0, 30.0, 20.0, 26.0], [160.0, 392.0, 28.0, 20.0, 18.0], [123.0, 424.0, 30.0, 18.0, 16.0], [160.0, 424.0, 28.0, 18.0, 30.0],
			[309.0, 392.0, 30.0, 20.0, 46.0], [348.0, 392.0, 32.0, 20.0, 34.0], [309.0, 424.0, 30.0, 18.0, 30.0], [348.0, 424.0, 32.0, 18.0, 52.0],
			[205.0, 390.0, 17.0, 17.0, 38.0], [261.0, 390.0, 17.0, 17.0, 44.0], [205.0, 426.0, 17.0, 15.0, 28.0], [261.0, 426.0, 17.0, 15.0, 24.0]]:
		_tower(kit, models[rng.randi() % 3], Vector3(t[0], 0, t[1]), Vector3(t[2], t[4], t[3]), tints[rng.randi() % tints.size()], BIZ[biz % BIZ.size()] if biz < 10 else "")
		biz += 1
	_solid_model(kit, "ids", Vector3(233.0, 0, 408.0), Vector3(18.0, 66.0, 18.0))
	_nameplate(kit, "IDS CENTER", Vector3(233.0, 5.6, 418.6), 8.0, 1.2, GOLD)
	_nameplate(kit, "IDS CENTER", Vector3(233.0, 5.6, 397.4), 8.0, 1.2, GOLD)


static func _stadium(kit: Kit) -> void:
	var s := Vector3(424.0, 0, 408.0)
	kit.put("stadium", s, 0.0, Kit.FAR)
	kit.wall(s + Vector3(3.0, 8.0, 0), Vector3(58.0, 16.0, 48.0))
	kit.wall(s + Vector3(-29.0, 8.0, 0), Vector3(8.0, 16.0, 18.0))
	for yaw: float in [0.0, PI]:
		var f := Vector3(0, 0, 24.5) * (1.0 if yaw == 0.0 else -1.0)
		kit.fit_label("U.S. BANK STADIUM", s + Vector3(6.0, 9.6, 0) + f, 34.0, 3.0, GOLD, yaw, 320.0)
		kit.fit_label("SKOL  VIKINGS", s + Vector3(6.0, 6.6, 0) + f, 24.0, 2.4, Color.WHITE, yaw, 260.0)
	kit.fit_label("SKOL", s + Vector3(32.6, 9.0, 0), 26.0, 5.0, GOLD, PI * 0.5, 260.0)
	_solid_model(kit, "horn", Vector3(393.0, 0, 431.0), Vector3(5.0, 3.0, 3.0), 0.0, Kit.MID)
	_nameplate(kit, "SKOL SUNDAY\nWE MEAN IT THIS YEAR", Vector3(399.0, 2.7, 437.5), 8.0, 1.5, GOLD)


static func _parks_and_plaza(kit: Kit) -> void:
	# Loring Park: frozen pond, pines, benches, lamps
	SouthMetro.rect(kit, 122.0, 470.0, 160.0, 496.0, 0.02, ICE, Kit.MID)
	SouthMetro.rect(kit, 130.0, 466.0, 152.0, 470.0, 0.02, ICE, Kit.MID)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1883
	for i in 34:
		var p := Vector3(rng.randf_range(108.0, 174.0), 0, rng.randf_range(456.0, 508.0))
		if Rect2(118, 462, 46, 38).has_point(Vector2(p.x, p.z)):
			continue
		kit.put("pine", p, rng.randf() * TAU, Kit.MID, Color.WHITE, Vector3.ONE * rng.randf_range(0.7, 1.2))
		kit.wall(p + Vector3(0, 1.0, 0), Vector3(0.5, 2.0, 0.5))
	for x: float in [128.0, 141.0, 154.0]:
		kit.put("bench", Vector3(x, 0, 499.0), PI, Kit.NEAR)
		Solids.add(kit.wb, Vector3(x, 0.6, 499.0), Vector3(1.8, 1.2, 0.5))
	_nameplate(kit, "LORING PARK", Vector3(141.0, 2.4, 505.0), 6.0, 0.9)
	# Nicollet plaza: the walleye on a fork, a neighbourhood coffee counter and the Foshay
	_solid_model(kit, "walleye", Vector3(233.0, 0, 478.0), Vector3(8.0, 1.0, 8.0), 0.0, Kit.MID)
	_nameplate(kit, "WALLEYE, ON A FORK\n(the city paid for this)", Vector3(233.0, 2.4, 487.0), 6.0, 1.2)
	kit.put("house", Vector3(206.0, 0, 460.0), 0.0, Kit.MID, Color(0.85, 0.5, 0.38))
	kit.wall(Vector3(206.0, 2.0, 460.0), Vector3(9.0, 4.0, 7.0))
	_nameplate(kit, "HODAN'S COFFEE\nSAMBUSAS HOT ALL DAY", Vector3(206.0, 2.7, 468.0), 6.5, 1.3, GOLD)
	_solid_model(kit, "foshay", Vector3(256.0, 0, 495.0), Vector3(11.0, 40.0, 11.0))
	kit.fit_label("FOSHAY", Vector3(256.0, 37.0, 498.3), 5.6, 1.2, Color(0.18, 0.14, 0.08), 0.0, 280.0)
	_nameplate(kit, "FOSHAY TOWER", Vector3(256.0, 2.4, 505.0), 6.0, 0.9)


static func _ballpark(kit: Kit) -> void:
	var p := Vector3(328.0, 0, 486.0)
	kit.put("ballpark", p, 0.0, Kit.FAR)
	for sx: float in [-34.0, 34.0]:
		kit.wall(p + Vector3(sx, 4.0, -2.0), Vector3(8.6, 8.0, 40.0))
	kit.wall(p + Vector3(0, 4.0, -25.0), Vector3(76.0, 8.0, 8.0))
	for sx: float in [-21.0, 21.0]:
		kit.wall(p + Vector3(sx, 3.0, 19.0), Vector3(18.0, 6.0, 2.0))
	kit.fit_label("TARGET FIELD", p + Vector3(0, 14.0, -29.4), 18.0, 4.0, Color(0.95, 0.94, 0.86), 0.0, 280.0)
	_nameplate(kit, "TARGET FIELD", p + Vector3(0, 4.6, 20.6), 11.0, 1.4)


static func _homes(kit: Kit) -> void:
	# Cedar-Riverside: homes, with the corner store downstairs
	for p: Vector3 in [Vector3(400.0, 0, 466.0), Vector3(424.0, 0, 497.0), Vector3(449.0, 0, 466.0)]:
		_solid_model(kit, "riverside", p, Vector3(14.0, 40.0, 11.0))
	_nameplate(kit, "CEDAR-RIVERSIDE", Vector3(424.0, 2.6, 455.0), 8.0, 1.0)
	for x: float in [392.0, 418.0, 446.0]:
		kit.put("bench", Vector3(x, 0, 481.0), 0.0, Kit.NEAR)
		Solids.add(kit.wb, Vector3(x, 0.6, 481.0), Vector3(1.8, 1.2, 0.5))
