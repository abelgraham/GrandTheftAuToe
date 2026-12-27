extends RefCounted
## Real central Minnesota names laid onto the compressed town: street blades, route shields, and Lake
## George, St. Cloud State, Munsinger Gardens and the Rockville granite quarry. Scenery only; anything
## solid here is added for the story game, so the server's footprints do not change.

const Kit := preload("res://scripts/world/metro_kit.gd")
const Signs := preload("res://scripts/world/road_signs.gd")
const Solids := preload("res://scripts/world/sign_solids.gd")
## Old-town roads: east-west by z, north-south by x.
const EW := {-60.0: "St. Germain St", 0.0: "Division St", 60.0: "University Dr"}
const NS := {-60.0: "9th Ave S", 0.0: "5th Ave S", 60.0: "Wilson Ave"}
const LAKE := Vector3(-134.0, 0, -62.0)
const CAMPUS := Vector3(-136.0, 0, 50.0)
const GARDENS := Vector3(166.0, 0, 46.0)
const QUARRY := Vector3(-384.0, 0, -66.0)


static func build(kit: Kit) -> void:
	for z: float in EW:
		for x: float in NS:
			Signs.street(kit, Vector3(x + 5.9, 0, z - 5.9), EW[z], NS[x])
	Signs.street(kit, Vector3(TownLayout.BENTON_X - 5.9, 0, -54.1), "2nd St N", "Benton Dr")
	Signs.street(kit, Vector3(TownLayout.BENTON_X - 5.9, 0, -5.9), "1st St N", "Benton Dr")
	var east := PI * 0.5
	var west := -PI * 0.5
	Signs.route(kit, Vector3(-98.0, 0, -6.6), east, "mn", 23, "WEST")
	Signs.route(kit, Vector3(-98.0, 0, 6.6), west, "mn", 23, "EAST")
	Signs.route(kit, Vector3(-226.0, 0, -6.6), east, "mn", 23, "WEST")
	Signs.speed(kit, Vector3(-184.0, 0, -6.6), east, 55)
	Signs.speed(kit, Vector3(-260.0, 0, 6.6), west, 55)
	Signs.route(kit, Vector3(-204.0, 0, 6.6), west, "i", 94)
	Signs.guide(kit, Vector3(-214.0, 0, -12.0), east, "I-94  St. Augusta\nMinneapolis  SOUTH", 6.0, 1.7)
	Signs.guide(kit, Vector3(-288.0, 0, -12.0), east, "MN 23 WEST\nRockville  <  500 FT", 6.0, 1.7)
	Signs.route(kit, Vector3(-54.0, 0, -76.0), 0.0, "mn", 15, "NORTH")
	Signs.route(kit, Vector3(180.0, 0, 44.0), PI, "us", 10, "SOUTH")
	Signs.speed(kit, Vector3(192.0, 0, -40.0), 0.0, 30)
	_lake_george(kit)
	_campus(kit)
	_gardens(kit)
	_quarry(kit)


static func _bench(kit: Kit, p: Vector3, yaw: float) -> void:
	kit.put("bench", p, yaw, Kit.NEAR)
	Solids.add(kit.wb, p + Vector3(0, 0.6, 0), Vector3(1.8, 1.2, 0.5), yaw)


static func _pine(kit: Kit, p: Vector3, scale: float) -> void:
	kit.put("pine", p, p.x, Kit.MID, Color.WHITE, Vector3.ONE * scale)
	Solids.add(kit.wb, p + Vector3(0, 1.0, 0), Vector3(0.5, 2.0, 0.5), 0.0, true)


static func _lake_george(kit: Kit) -> void:
	var ice := Color(0.62, 0.76, 0.9)
	for s in [[-22.0, -6.0, 40.0, 12.0], [-16.0, -14.0, 28.0, 28.0], [-6.0, -18.0, 10.0, 36.0]]:
		SouthMetro.rect(kit, LAKE.x + s[0], LAKE.z + s[1], LAKE.x + s[0] + s[2], LAKE.z + s[1] + s[3], 0.02 + s[3] * 0.0002, ice, Kit.MID)
	for i in 18:
		var a := i * TAU / 18.0
		_pine(kit, LAKE + Vector3(cos(a) * 27.0, 0, sin(a) * 23.0), 0.8 + 0.3 * (i % 3))
	for x: float in [-10.0, 0.0, 10.0]:
		_bench(kit, LAKE + Vector3(x, 0, 20.0), PI)
	Signs.guide(kit, Vector3(LAKE.x + 6.0, 0, -36.0), 0.0, "LAKE GEORGE\nSkating when it holds", 6.0, 1.5)


static func _campus(kit: Kit) -> void:
	kit.put("apartment", CAMPUS, PI, Kit.MID, Color(0.85, 0.46, 0.34))
	Solids.add(kit.wb, CAMPUS + Vector3(0, 5.0, 0), Vector3(22.0, 10.0, 10.0), 0.0, true)
	for x: float in [-17.0, 17.0]:
		_pine(kit, CAMPUS + Vector3(x, 0, -2.0), 1.1)
	Signs.guide(kit, Vector3(CAMPUS.x, 0, CAMPUS.z - 11.0), PI, "ST. CLOUD STATE\nUniversity   Go Huskies", 7.0, 1.6)


static func _gardens(kit: Kit) -> void:
	for i in 3:
		for side: float in [-1.0, 1.0]:
			var p := GARDENS + Vector3(side * 3.0, 0, -6.0 + i * 6.0)
			kit.slab(p + Vector3(0, 0.18, 0), Vector3(3.2, 0.36, 2.0), Color(0.45, 0.3, 0.22), Kit.NEAR)
			kit.slab(p + Vector3(0, 0.42, 0), Vector3(3.0, 0.12, 1.8), Color(0.92, 0.95, 1.0), Kit.NEAR)
			Solids.add(kit.wb, p + Vector3(0, 0.3, 0), Vector3(3.2, 0.6, 2.0))
	_pine(kit, GARDENS + Vector3(-7.0, 0, 9.0), 0.9)
	_pine(kit, GARDENS + Vector3(-7.0, 0, -9.0), 0.9)
	Signs.guide(kit, GARDENS + Vector3(6.5, 0, 0), PI * 0.5, "MUNSINGER\nGARDENS", 3.6, 1.3)


static func _quarry(kit: Kit) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 56369
	var pink := Color(0.66, 0.44, 0.42)
	SouthMetro.rect(kit, QUARRY.x - 13.0, QUARRY.z - 10.0, QUARRY.x + 13.0, QUARRY.z + 8.0, 0.02, Color(0.2, 0.28, 0.34), Kit.MID)
	for i in 46:
		var a := rng.randf() * TAU
		if i < 8:
			a = -PI * 0.5 + rng.randf_range(-0.9, 0.9)
		var p := QUARRY + Vector3(cos(a) * rng.randf_range(14.0, 19.0), 0, sin(a) * rng.randf_range(11.0, 15.0) - 1.0)
		var size := Vector3(rng.randf_range(1.6, 4.0), rng.randf_range(0.7, 2.6), rng.randf_range(1.4, 3.2))
		var yaw := rng.randf_range(-0.6, 0.6)
		if p.z > QUARRY.z + 7.0 and absf(p.x - QUARRY.x) < 6.0:
			continue   # the way in
		kit.slab(p + Vector3(0, size.y * 0.5, 0), size, pink.darkened(rng.randf() * 0.25), Kit.MID, false, yaw)
		kit.slab(p + Vector3(0, size.y + 0.08, 0), Vector3(size.x * 0.9, 0.16, size.z * 0.9), Color(0.93, 0.95, 1.0), Kit.NEAR, false, yaw)
		Solids.add(kit.wb, p + Vector3(0, size.y * 0.5, 0), size, yaw, true)
	for s in [[Vector3(-9, 4.5, -11), Vector3(0.5, 9.0, 0.5)], [Vector3(-5.5, 8.8, -11), Vector3(8.0, 0.4, 0.4)], [Vector3(-2.0, 6.4, -11), Vector3(0.1, 4.6, 0.1)]]:
		kit.slab(QUARRY + s[0], s[1], Color(0.95, 0.7, 0.1), Kit.MID)
	kit.slab(QUARRY + Vector3(-2.0, 3.6, -11), Vector3(2.2, 1.4, 1.6), pink, Kit.MID)
	Signs.guide(kit, QUARRY + Vector3(9.0, 0, 16.0), 0.0, "ROCKVILLE GRANITE\nQUARRY  (no swimming)", 6.0, 1.5)
