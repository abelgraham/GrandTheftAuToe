class_name RockvilleTown
extends RefCounted
## Rockville MN (fictional layout of a real town): Stoney's Bar and Grill, the Co-op, the town square,
## church, diner, hardware, post office, fire hall, water tower, public parking, rows of homes with garages,
## barns and snow fields at the west end of Main Street. Roads, sidewalks and the highway belong to
## RockvilleRoads / TownRoads; everything here stays 9.6 m clear of Cross Street (x=-440) and Main Street (z=24).
## Business names other than the town itself are invented. Nearly everything repeated is batched into
## MultiMeshes (one draw per material and shape); solid footprints are plain boxes under wb.statics.

const SNOW := Color(0.93, 0.96, 1.0)
const STEEL := Color(0.3, 0.32, 0.38)
const WOOD := Color(0.42, 0.3, 0.2)
const ASPHALT := Color(0.2, 0.21, 0.24)
const CLEAR := 9.6                       # 5 m half road + 4 m sidewalk + margin
const CROSS_X := TownLayout.ROCKVILLE_CROSS_X
const MAIN_Z := TownLayout.ROCKVILLE_Z
const WALLS := [Color(0.72, 0.66, 0.52), Color(0.55, 0.62, 0.7), Color(0.75, 0.7, 0.68), Color(0.6, 0.38, 0.32), Color(0.82, 0.8, 0.7), Color(0.5, 0.58, 0.48)]

const SceneryCars := preload("res://scripts/world/scenery_cars.gd")

var wb: Node3D
var _kit: PropKit
var _occ: Array[Rect2] = []              # footprints trees must avoid
var _rng := RandomNumberGenerator.new()
var _homes := 0
var _cars := 0


static func build(wb_: Node3D) -> void:
	var r := RockvilleTown.new()
	r.wb = wb_
	r._kit = PropKit.new(wb_)
	r._rng.seed = 56369
	r._run()


func _run() -> void:
	_occupy_roads()
	_stoneys()
	_public_parking()
	_square()
	_coop()
	_civic()
	_homes_and_yards()
	_rural_west()
	_trees()
	TownLandmarks.water_tower_at(wb, TownLayout.ROCKVILLE_WATER_TOWER, "ROCKVILLE")
	var wt := TownLayout.ROCKVILLE_WATER_TOWER
	_occ.append(Rect2(wt.x - 5.0, wt.z - 5.0, 10.0, 10.0))
	_flush()


# ------------------------------------------------------------ batching (shared with PropKit)
func _b(kind: String, c: Color, xf: Transform3D, rough := 0.9, emis := 0.0) -> void:
	_kit.b(kind, c, xf, rough, emis)


func _box(c: Color, center: Vector3, size: Vector3, yaw := 0.0, rough := 0.9, emis := 0.0) -> void:
	_kit.box(c, center, size, yaw, rough, emis)


func _flush() -> void:
	_kit.flush("Rockville_", true)


## Collision box (axis aligned, centre and size already in world axes).
func _col(center: Vector3, size: Vector3) -> StaticBody3D:
	return wb._collider(center, size)


func _occupy(x: float, z: float, w: float, d: float, pad := 1.0) -> void:
	_occ.append(Rect2(x - w * 0.5 - pad, z - d * 0.5 - pad, w + 2.0 * pad, d + 2.0 * pad))


func _occupy_roads() -> void:
	_occ.append(Rect2(CROSS_X - CLEAR, -56.0, CLEAR * 2.0, 120.0))
	_occ.append(Rect2(-524.0, MAIN_Z - CLEAR, 210.0, CLEAR * 2.0))


# ------------------------------------------------------------ Stoney's
func _stoneys() -> void:
	var c := TownLayout.STONEYS_BUILDING
	var inner := Vector2(10.6, 13.0)   # lateral (z) x depth (x)
	var b := WalkInBuilding.build(wb, {"id": "stoneys", "name": "Stoney's Bar and Grill", "center": c,
		"size": inner, "h": 4.6, "out": Vector3(-1, 0, 0), "door_w": 2.8, "color": Color(0.36, 0.2, 0.18)})
	StoneysInterior.build(b)
	var fz := inner.y * 0.5 + WalkInBuilding.T + 0.03   # local z of the outside of the front wall
	b.deco(Vector3(0, 3.05, fz + 0.45), Vector3(inner.x - 1.0, 0.18, 1.0), Color(0.55, 0.15, 0.2), 0.7)
	b.deco(Vector3(0, 3.96, fz + 0.1), Vector3(7.0, 1.56, 0.2), Color(0.08, 0.08, 0.1), 0.6)
	for part: Array in [["STONEY'S", 4.24, 0.86], ["BAR  AND  GRILL", 3.52, 0.44]]:   # name big enough to read from the street
		var lab := CharacterBuilder.label(b, part[0], Vector3(0, part[1], fz + 0.24), part[2], Color(1.0, 0.8, 0.4))
		lab.outline_size = 10
	for s in [-1.0, 1.0]:
		CharacterBuilder.mesh(b, ShopWindow.quad(Vector2(2.4, 1.5), ShopWindow.GOODS), Vector3(s * 3.9, 1.8, fz + 0.07), ShopWindow.material())
		for bar: Array in [[Vector3(0, 0.78, 0), Vector3(2.56, 0.1, 0.1)], [Vector3(0, -0.78, 0), Vector3(2.7, 0.12, 0.2)],
				[Vector3(-1.23, 0, 0), Vector3(0.1, 1.5, 0.1)], [Vector3(0, 0, 0), Vector3(0.07, 1.5, 0.06)], [Vector3(1.23, 0, 0), Vector3(0.1, 1.5, 0.1)]]:
			b.deco(Vector3(s * 3.9, 1.8, fz + 0.08) + bar[0], bar[1], Color(0.2, 0.12, 0.1), 0.7)
	b.deco(Vector3(3.9, 2.79, fz + 0.06), Vector3(1.0, 0.36, 0.08), Color(0.05, 0.08, 0.07), 0.6)   # dark backing so the neon reads
	CharacterBuilder.label(b, "OPEN", Vector3(3.9, 2.79, fz + 0.12), 0.3, Color(0.4, 1.0, 0.5))
	wb._extra_nodes["stoneys"] = b
	_occupy(c.x, c.z, 15.0, 13.0)
	# parking lot between Cross Street and the door
	var lot := TownLayout.STONEYS_PARKING
	var lc := lot.get_center()
	_box(ASPHALT, Vector3(lc.x, 0.03, lc.y), Vector3(lot.size.x, 0.05, lot.size.y), 0.0, 1.0)
	_occ.append(lot.grow(1.0))
	for z in [-3.0, -0.3, 2.4, 8.4, 11.1, 13.7]:
		_box(Color(0.9, 0.9, 0.85), Vector3(lc.x - 0.3, 0.07, z), Vector3(5.2, 0.02, 0.12))
	for pz in [-1.65, 9.75]:
		_parked_car(Vector3(lc.x - 0.3, 0, pz), 0.0, Color(0.5, 0.18, 0.15) if pz < 0.0 else Color(0.2, 0.3, 0.45))
	for lz in [-2.2, 13.0]:
		_lamp(Vector3(lot.end.x - 0.6, 0, lz))
	# pylon at the Cross Street end of the lot
	var px := lot.position.x + 0.6
	wb._solid(Vector3(px, 1.9, -3.6), Vector3(0.24, 3.8, 0.24), STEEL)
	wb._deco(Vector3(px, 4.4, -3.6), Vector3(0.3, 1.4, 2.8), Color(0.08, 0.08, 0.1), wb, 0.5)
	wb._deco(Vector3(px, 5.15, -3.6), Vector3(0.4, 0.14, 2.95), Color(0.95, 0.97, 1.0), wb, 1.0)   # snow on top
	wb._label(wb, "STONEY'S\nBAR & GRILL\nPARKING", Vector3(px - 0.2, 4.4, -3.6), 0.3, Color(1.0, 0.8, 0.4), -PI / 2.0)
	wb._label(wb, "STONEY'S\nBAR & GRILL\nPARKING", Vector3(px + 0.2, 4.4, -3.6), 0.3, Color(1.0, 0.8, 0.4), PI / 2.0)
	# a sandwich board at the door
	var dz := c.z + 3.2
	_kit.sandwich_board(Vector3(TownLayout.STONEYS_DOOR.x - 0.6, 0, dz), PI * 0.5)
	_kit.trash_can(Vector3(lot.end.x - 0.5, 0, 1.9))


func _parked_car(p: Vector3, yaw: float, color: Color, style := "") -> void:
	var st: String = style if style != "" else PropKit.PARKED_STYLES[_cars % PropKit.PARKED_STYLES.size()]
	_cars += 1
	PropKit.parked_car(wb, p, yaw, color, st, _rng.randf_range(-0.04, 0.04), "ParkedCar_%d" % _cars)


func _lamp(p: Vector3) -> void:
	MapDetail._lamp(wb, wb, p.x, p.z)   # round pole and globe light, same as St. Cloud


# ------------------------------------------------------------ public parking
func _public_parking() -> void:
	var c := TownLayout.ROCKVILLE_PARKING_LOT
	var w := 9.3
	var d := 16.5
	_box(ASPHALT, Vector3(c.x, 0.03, c.z), Vector3(w, 0.05, d), 0.0, 1.0)
	_occ.append(Rect2(c.x - w * 0.5 - 1.0, c.z - d * 0.5 - 1.0, w + 2.0, d + 2.0))
	var z0 := c.z - d * 0.5
	for i in 7:
		_box(Color(0.9, 0.9, 0.85), Vector3(c.x - 2.3, 0.07, z0 + i * 2.75), Vector3(4.6, 0.02, 0.12))
	_parked_car(Vector3(c.x - 2.3, 0, z0 + 1.375), 0.0, Color(0.55, 0.55, 0.58))
	_parked_car(Vector3(c.x - 2.3, 0, z0 + 2.75 * 2 + 1.375), 0.0, Color(0.25, 0.4, 0.3))
	_parked_car(Vector3(c.x - 2.3, 0, z0 + 2.75 * 5 + 1.375), 0.0, Color(0.7, 0.62, 0.3))
	_parked_car(Vector3(c.x - 2.3, 0, z0 + 2.75 * 4 + 1.375), 0.0, Color(0.55, 0.15, 0.12), "pickup")
	_lamp(Vector3(c.x + w * 0.5 - 0.6, 0, z0 + 1.0))
	_lamp(Vector3(c.x + w * 0.5 - 0.6, 0, z0 + d - 1.0))
	# sign post toward Cross Street
	var sx := c.x + w * 0.5 + 0.3
	_kit.sign_post(Vector3(sx, 0, c.z), PI * 0.5, Color(0.1, 0.35, 0.65), 1.6, 0.8)
	_kit.hydrant(Vector3(c.x + w * 0.5 - 0.5, 0, z0 + d * 0.5))
	SignFit.back(wb._label(wb, "PUBLIC\nPARKING", Vector3(sx + 0.1, 3.0, c.z), 0.3, Color(1, 1, 1), PI / 2.0), Color(0.08, 0.25, 0.6))


# ------------------------------------------------------------ town square
func _square() -> void:
	var c := TownLayout.ROCKVILLE_SQUARE
	var w := 20.0
	var d := 18.0
	_box(Color(0.78, 0.8, 0.84), Vector3(c.x, 0.04, c.z), Vector3(w, 0.06, d), 0.0, 1.0)
	_occ.append(Rect2(c.x - w * 0.5 - 1.0, c.z - d * 0.5 - 1.0, w + 2.0, d + 2.0))
	# gazebo: platform, four posts, snow-capped roof
	var g := Vector3(c.x - 2.0, 0, c.z)
	_box(Color(0.55, 0.5, 0.45), g + Vector3(0, 0.15, 0), Vector3(5.6, 0.3, 5.6))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Color(0.9, 0.9, 0.88), g + Vector3(sx * 2.5, 1.7, sz * 2.5), Vector3(0.28, 3.1, 0.28))
			_col(g + Vector3(sx * 2.5, 1.7, sz * 2.5), Vector3(0.3, 3.4, 0.3))
	_box(Color(0.3, 0.2, 0.16), g + Vector3(0, 3.35, 0), Vector3(6.0, 0.3, 6.0))
	_b("prism", Color(0.25, 0.3, 0.36), Transform3D(Basis.from_scale(Vector3(6.4, 1.6, 6.4)), g + Vector3(0, 4.3, 0)))
	_b("prism", SNOW, Transform3D(Basis.from_scale(Vector3(6.2, 1.5, 6.5)) , g + Vector3(0, 4.42, 0)), 1.0)
	_box(Color(1.0, 0.92, 0.75), g + Vector3(0, 3.1, 0), Vector3(1.4, 0.08, 1.4), 0.0, 0.4, 2.0)
	# benches around the square (solid) with snow on the seats
	for bp in [Vector3(c.x - 8.0, 0, c.z - 6.0), Vector3(c.x - 8.0, 0, c.z + 6.0), Vector3(c.x + 3.0, 0, c.z - 7.2), Vector3(c.x + 3.0, 0, c.z + 7.2)]:
		MapDetail._bench(wb, wb, bp.x, bp.z, 0.0 if bp.z > c.z else PI)   # same bench as St. Cloud: seat, back, legs
		_box(SNOW, bp + Vector3(0, 0.6, -0.02), Vector3(1.5, 0.05, 0.4), 0.0, 1.0)
	_kit.flagpole(Vector3(c.x + 8.0, 0, c.z - 6.5))
	# town stone
	var m := Vector3(c.x - 8.5, 0, c.z)
	_kit.monument(m)
	wb._label(wb, "ROCKVILLE\nTOWN SQUARE", m + Vector3(0.38, 0.85, 0), 0.22, Color(0.95, 0.95, 0.9), PI / 2.0)
	_kit.trash_can(Vector3(c.x - 6.2, 0, c.z - 5.2))
	_kit.trash_can(Vector3(c.x + 4.6, 0, c.z + 6.2))
	_kit.bollard(Vector3(c.x - 9.4, 0, c.z - 1.5), PropKit.YELLOW)
	# lit Christmas tree
	var t := Vector3(c.x + 6.0, 0, c.z + 1.0)
	_b("cone", Color(0.12, 0.34, 0.2), Transform3D(Basis.from_scale(Vector3(3.6, 6.0, 3.6)), t + Vector3(0, 3.0, 0)))
	_b("cone", SNOW, Transform3D(Basis.from_scale(Vector3(1.4, 1.8, 1.4)), t + Vector3(0, 4.9, 0)), 1.0)
	_b("sph", Color(1.0, 0.9, 0.5), Transform3D(Basis.from_scale(Vector3.ONE * 0.45), t + Vector3(0, 6.2, 0)), 0.4, 3.0)
	_col(t + Vector3(0, 1.0, 0), Vector3(0.6, 2.0, 0.6))
	for i in 18:
		var a := float(i) * 2.4
		var hh := 0.8 + fmod(float(i) * 0.37, 1.0) * 4.2
		var r := (1.0 - hh / 6.0) * 1.7
		var col: Color = [Color(1.0, 0.25, 0.2), Color(1.0, 0.85, 0.3), Color(0.4, 0.8, 1.0)][i % 3]
		_b("sph", col, Transform3D(Basis.from_scale(Vector3.ONE * 0.2), t + Vector3(cos(a) * r, hh, sin(a) * r)), 0.4, 2.5)
	_lamp(Vector3(c.x - 9.2, 0, c.z - 8.2))
	_lamp(Vector3(c.x + 9.2, 0, c.z + 8.2))


# ------------------------------------------------------------ Co-op (walk-in)
func _coop() -> void:
	var p := TownLayout.ROCKVILLE_COOP
	var inner := Vector2(12.0, 9.0)
	var b := WalkInBuilding.build(wb, {"id": "rockville_coop", "name": "Rockville Co-op", "center": p,
		"size": inner, "h": 4.8, "out": Vector3(0, 0, -1), "door_w": 2.8, "color": Color(0.38, 0.5, 0.36)})
	_coop_interior(b)
	var fz := inner.y * 0.5 + WalkInBuilding.T + 0.03
	b.deco(Vector3(0, 3.05, fz + 0.45), Vector3(inner.x - 1.0, 0.18, 1.0), Color(0.22, 0.38, 0.24), 0.7)
	b.deco(Vector3(0, 4.15, fz + 0.1), Vector3(8.0, 0.9, 0.2), Color(0.95, 0.93, 0.85), 0.6)
	var lab := CharacterBuilder.label(b, "ROCKVILLE CO-OP", Vector3(0, 4.15, fz + 0.24), 0.46, Color(0.14, 0.38, 0.2))
	lab.outline_size = 4
	for s in [-1.0, 1.0]:
		b.deco(Vector3(s * 4.2, 1.8, fz + 0.04), Vector3(2.6, 1.5, 0.06), Color(1.0, 0.9, 0.6), 0.3, 1.0)
	CharacterBuilder.label(b, "OPEN", Vector3(4.2, 2.55, fz + 0.12), 0.32, Color(0.4, 1.0, 0.5))
	wb._extra_nodes["rockville_coop"] = b
	b.set_meta("counter_id", "rockville_coop_counter")
	_occupy(p.x, p.z, 13.0, 10.0)
	_parked_car(Vector3(p.x + 9.6, 0, p.z + 0.5), PI * 0.5, Color(0.3, 0.38, 0.5), "pickup")   # beside the Co-op, clear of the door
	_kit.trash_can(Vector3(p.x + 3.4, 0, p.z - 5.9))
	_kit.newspaper_box(Vector3(p.x - 3.4, 0, p.z - 6.0), 0.0)


func _coop_interior(b: WalkInBuilding) -> void:
	var d := b.size.y
	var w := b.size.x
	var shelf := Color(0.62, 0.6, 0.55)
	# back wall coolers (solid) and two aisles of shelving (solid); the door lane x -1.4..1.4 stays clear
	b.solid(Vector3(0, 1.0, -d * 0.5 + 0.45), Vector3(w - 1.0, 2.0, 0.8), Color(0.82, 0.88, 0.92))
	b.deco(Vector3(0, 1.1, -d * 0.5 + 0.88), Vector3(w - 1.4, 1.6, 0.04), Color(0.6, 0.85, 1.0), 0.3, 0.6)
	for zz in [-1.6, 0.6]:
		b.solid(Vector3(-3.4, 0.85, zz), Vector3(4.4, 1.7, 0.7), shelf)
		for i in 9:
			var c := Color.from_hsv(float((i * 3 + int(zz * 5.0)) % 10) / 10.0, 0.6, 0.85)
			b.deco(Vector3(-5.3 + i * 0.47, 1.45, zz + 0.2), Vector3(0.3, 0.4, 0.2), c, 0.4)
	for i in 3:   # produce bins along the east wall
		b.solid(Vector3(w * 0.5 - 0.6, 0.45, -2.6 + i * 1.5), Vector3(0.9, 0.9, 1.2), Color(0.5, 0.36, 0.2))
		b.deco(Vector3(w * 0.5 - 0.6, 0.95, -2.6 + i * 1.5), Vector3(0.8, 0.12, 1.1), [Color(0.8, 0.2, 0.15), Color(0.9, 0.7, 0.2), Color(0.35, 0.6, 0.25)][i], 0.6)
	# checkout counter and clerk
	b.solid(Vector3(3.3, 0.55, 1.0), Vector3(3.2, 1.1, 0.9), Color(0.4, 0.28, 0.18))
	b.deco(Vector3(3.3, 1.13, 1.0), Vector3(3.4, 0.08, 1.1), Color(0.88, 0.82, 0.68), 0.5)
	b.deco(Vector3(4.0, 1.35, 0.9), Vector3(0.5, 0.35, 0.4), Color(0.2, 0.22, 0.25), 0.4)
	var clerk := CharacterBuilder.build_person(Color(0.25, 0.5, 0.3), Color(0.2, 0.2, 0.28), Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 7701, "clerk")
	clerk.name = "Clerk"
	clerk.position = Vector3(3.3, 0, -0.1)
	clerk.rotation.y = 0.0   # facing +Z (the shop floor and door)
	b.add_child(clerk)
	preload("res://scripts/gfx/anim_life.gd").give(clerk, "clerk")
	CharacterBuilder.label(b, "CO-OP MEMBERS SAVE\nEggs  Milk  Hotdish fixings", Vector3(-w * 0.5 + 0.1, 2.2, 1.8), 0.2, Color(1, 0.95, 0.7)).rotation.y = PI / 2.0
	b.anchors["counter"] = Vector3(3.3, 0, 2.4)
	b.anchors["clerk"] = clerk.position


# ------------------------------------------------------------ civic buildings
func _civic() -> void:
	# north side of Main (fronts face south): diner, post office, church
	wb._building(-476.0, 6.0, 14.0, 7.0, 9.0, Color(0.5, 0.62, 0.6), "MAPLE LEAF\nDINER", "s")
	_occupy(-476.0, 6.0, 14.0, 9.0)
	_box(Color(0.9, 0.2, 0.25), Vector3(-476.0, 3.0, 10.9), Vector3(10.0, 0.18, 1.0), 0.0, 0.7)   # striped awning
	wb._building(-491.0, 7.0, 9.0, 6.0, 8.0, Color(0.7, 0.62, 0.55), "POST OFFICE", "s")
	_occupy(-491.0, 7.0, 9.0, 8.0)
	_kit.mailbox(Vector3(-485.4, 0, 12.6), 0.0, true)   # blue collection box
	_kit.newspaper_box(Vector3(-469.2, 0, 11.8), 0.0)
	_kit.newspaper_box(Vector3(-468.4, 0, 11.8), 0.0)
	_kit.hydrant(Vector3(-483.0, 0, 13.4))
	_kit.trash_can(Vector3(-471.0, 0, 12.4))
	_church(Vector3(-508.0, 0.0, 3.0))
	# south side of Main (fronts face north): hardware, fire hall
	wb._building(-480.0, 40.0, 13.0, 7.0, 9.0, Color(0.5, 0.36, 0.26), "TWIN PINES\nHARDWARE", "n")
	_occupy(-480.0, 40.0, 13.0, 9.0)
	_kit.log_pile(Vector3(-471.2, 0, 39.5))                                                   # firewood stack
	_kit.propane_cage(Vector3(-471.2, 0, 43.0))
	_kit.barrel(Vector3(-471.0, 0, 36.6), PropKit.RED)
	_kit.trash_can(Vector3(-488.0, 0, 34.4))
	_kit.hydrant(Vector3(-490.0, 0, 34.4))
	_fire_hall(Vector3(-500.0, 0.0, 41.0))


func _church(p: Vector3) -> void:
	var w := 12.0
	var d := 18.0
	var h := 8.0
	var body: Node3D = wb._building(p.x, p.z, w, h, d, Color(0.84, 0.8, 0.7), "", "s")
	body.name = "Church"
	if wb.interiors:
		wb.interiors.set_type(p, "church", "PRAIRIE CHURCH")
	_occupy(p.x, p.z, w, d)
	# gable roof over the nave (ridge along z), snow on top
	_b("prism", Color(0.3, 0.26, 0.28), Transform3D(Basis.from_scale(Vector3(w + 1.0, 3.6, d + 1.0)), Vector3(p.x, h + 1.8 + 0.2, p.z)))
	_b("prism", SNOW, Transform3D(Basis.from_scale(Vector3(w + 0.8, 3.4, d + 0.8)), Vector3(p.x, h + 1.95 + 0.2, p.z)), 1.0)
	# front bell tower in the south-west corner of the nave, with spire and cross
	var tx := p.x - 3.6
	var tz := p.z + d * 0.5 + 0.2
	_box(Color(0.8, 0.76, 0.66), Vector3(tx, 7.5, tz), Vector3(4.2, 15.0, 4.2))
	_col(Vector3(tx, 7.5, tz), Vector3(4.2, 15.0, 4.2))
	_box(Color(0.1, 0.1, 0.12), Vector3(tx, 13.0, tz + 2.12), Vector3(1.4, 2.4, 0.08))
	_b("cone", Color(0.22, 0.24, 0.3), Transform3D(Basis.from_scale(Vector3(6.0, 8.0, 6.0)), Vector3(tx, 19.0, tz)))
	_b("cone", SNOW, Transform3D(Basis.from_scale(Vector3(3.0, 3.0, 3.0)), Vector3(tx, 21.2, tz)), 1.0)
	_box(Color(0.9, 0.9, 0.88), Vector3(tx, 24.4, tz), Vector3(0.18, 1.8, 0.18))
	_box(Color(0.9, 0.9, 0.88), Vector3(tx, 24.8, tz), Vector3(1.0, 0.18, 0.18))
	# stained glass along both long walls
	for z in [-6.0, -2.0, 2.0, 6.0]:
		for s in [-1.0, 1.0]:
			var col: Color = [Color(0.9, 0.3, 0.3), Color(0.3, 0.5, 0.9), Color(0.95, 0.8, 0.3)][int(absf(z)) % 3]
			_box(col, Vector3(p.x + s * (w * 0.5 + 0.06), 4.2, p.z + z), Vector3(0.06, 2.8, 1.0), 0.0, 0.4, 1.0)
	wb._label(wb, "PRAIRIE\nCHURCH", Vector3(p.x + 2.0, 6.4, p.z + d * 0.5 + 0.3), 0.5, Color(0.2, 0.18, 0.16), 0.0)


func _fire_hall(p: Vector3) -> void:
	var w := 16.0
	var d := 11.0
	var body: Node3D = wb._building(p.x, p.z, w, 7.0, d, Color(0.62, 0.28, 0.24), "ROCKVILLE\nFIRE HALL", "n")
	body.name = "FireHall"
	_occupy(p.x, p.z, w, d)
	var fz := p.z - d * 0.5 - 0.06
	for dx in [-5.2, 5.2]:   # two engine bay doors
		_box(Color(0.9, 0.9, 0.92), Vector3(p.x + dx, 1.8, fz), Vector3(3.8, 3.6, 0.1), 0.0, 0.5)
		for k in 5:
			_box(Color(0.7, 0.7, 0.74), Vector3(p.x + dx, 0.6 + k * 0.7, fz - 0.06), Vector3(3.7, 0.06, 0.04))
	# snowplow parked in the yard between the hall and the hardware store, a barrel and a hydrant by the doors
	var plow: Node3D = VehicleBuilder.build("plow", Color(0.9, 0.55, 0.1), false)
	plow.name = "ParkedPlow"
	var plow_body := _farm_vehicle(plow, Vector3(p.x + w * 0.5 + 3.0, 0, p.z + 0.5), 0.0, Vector3(2.3, 1.9, 5.2))
	SceneryCars.tag(plow, "plow", "plow", Color(0.9, 0.55, 0.1), plow_body)
	_kit.barrel(Vector3(p.x - w * 0.5 + 0.6, 0, p.z - d * 0.5 - 1.2), PropKit.RED)
	_kit.hydrant(Vector3(p.x - 1.0, 0, p.z - d * 0.5 - 1.5))
	# hose tower at the back-east corner
	_box(Color(0.55, 0.24, 0.2), Vector3(p.x + w * 0.5 - 1.6, 5.5, p.z + d * 0.5 - 1.6), Vector3(3.0, 11.0, 3.0))
	_col(Vector3(p.x + w * 0.5 - 1.6, 5.5, p.z + d * 0.5 - 1.6), Vector3(3.0, 11.0, 3.0))
	_box(SNOW, Vector3(p.x + w * 0.5 - 1.6, 11.1, p.z + d * 0.5 - 1.6), Vector3(3.3, 0.3, 3.3), 0.0, 1.0)


# ------------------------------------------------------------ homes
func _homes_and_yards() -> void:
	# Main Street, north side: fronts face south (garage on the east side)
	var xs := [-393.0, -376.0, -359.0, -342.0]
	for i in xs.size():
		_house(Vector3(xs[i], 0, 7.0), 0.0, 1.0, WALLS[i % WALLS.size()], 4.9)
	# Main Street, south side: fronts face north
	for i in xs.size():
		_house(Vector3(xs[i], 0, 41.0), PI, -1.0, WALLS[(i + 2) % WALLS.size()], 4.9)
	# Cross Street, west side (fronts face east) and east side (fronts face west)
	var zs := [-10.0, -25.0, -40.0]
	for i in zs.size():
		_house(Vector3(-456.1, 0, zs[i]), PI * 0.5, 1.0, WALLS[(i + 1) % WALLS.size()], 4.0)
	var zn := [-45.0, -30.0, -15.0]
	for i in zn.size():
		_house(Vector3(-423.9, 0, zn[i]), -PI * 0.5, 1.0, WALLS[(i + 3) % WALLS.size()], 4.0)
	# a few snowmen and a sled in the yards
	for sp in [Vector3(-386.0, 0, 11.8), Vector3(-351.0, 0, 36.0), Vector3(-452.0, 0, -30.0)]:
		_b("sph", SNOW, Transform3D(Basis.from_scale(Vector3(1.0, 0.9, 1.0)), sp + Vector3(0, 0.45, 0)), 1.0)
		_b("sph", SNOW, Transform3D(Basis.from_scale(Vector3(0.75, 0.7, 0.75)), sp + Vector3(0, 1.2, 0)), 1.0)
		_b("sph", SNOW, Transform3D(Basis.from_scale(Vector3(0.5, 0.5, 0.5)), sp + Vector3(0, 1.8, 0)), 1.0)
		_col(sp + Vector3(0, 0.9, 0), Vector3(0.9, 1.8, 0.9))


func _swap_xz(sz: Vector3, yaw: float) -> Vector3:
	return Vector3(sz.z, sz.y, sz.x) if absf(sin(yaw)) > 0.5 else sz


## One home: body 8 x 7 m (local +Z is the front), snow gable roof, door, windows, attached garage on
## local side `gs` (+1/-1), driveway of `drive` m to the street. `yaw` must be a multiple of 90 degrees.
func _house(pos: Vector3, yaw: float, gs: float, wall: Color, drive: float) -> void:
	_homes += 1
	wb.env_houses.append([pos, yaw, gs])
	var rot := Basis(Vector3.UP, yaw)
	var W := 8.0
	var D := 7.0
	var H := 3.2
	if wb.interiors == null:
		_box_l(pos, rot, yaw, Vector3(0, H * 0.5, 0), Vector3(W, H, D), wall, true)
	else:   # story: hollow walls with a doorway
		var t: float = Interiors.T
		var side := W * 0.5 - 0.55
		for p in [[Vector3(0, H * 0.5, -D * 0.5 + t * 0.5), Vector3(W, H, t)],
				[Vector3(-W * 0.5 + t * 0.5, H * 0.5, 0), Vector3(t, H, D - 2.0 * t)],
				[Vector3(W * 0.5 - t * 0.5, H * 0.5, 0), Vector3(t, H, D - 2.0 * t)],
				[Vector3(-W * 0.5 + side * 0.5, H * 0.5, D * 0.5 - t * 0.5), Vector3(side, H, t)],
				[Vector3(W * 0.5 - side * 0.5, H * 0.5, D * 0.5 - t * 0.5), Vector3(side, H, t)],
				[Vector3(0, (2.2 + H) * 0.5, D * 0.5 - t * 0.5), Vector3(1.1, H - 2.2, t)]]:
			_box_l(pos, rot, yaw, p[0], p[1], wall, true)
	# roof: dark gable prism with a snow prism above (ridge along local x)
	var rb := rot * Basis(Vector3.UP, PI * 0.5)
	_b("prism", Color(0.26, 0.28, 0.34), Transform3D(rb * Basis.from_scale(Vector3(D + 1.0, 2.0, W + 0.8)), pos + rot * Vector3(0, H + 1.0, 0)))
	_b("prism", SNOW, Transform3D(rb * Basis.from_scale(Vector3(D + 0.8, 1.85, W + 0.7)), pos + rot * Vector3(0, H + 1.12, 0)), 1.0)
	_box_l(pos, rot, yaw, Vector3(-gs * 2.0, H + 1.6, -1.0), Vector3(0.7, 1.6, 0.7), Color(0.5, 0.25, 0.2), false)
	# door, step and porch light
	if wb.interiors == null:
		_box_l(pos, rot, yaw, Vector3(0, 1.05, D * 0.5 + 0.04), Vector3(1.0, 2.1, 0.1), Color(0.35, 0.12, 0.1), false)
	else:
		var leaf: MeshInstance3D = wb._deco(pos + rot * Vector3(0, 1.1, D * 0.5 + 0.04), Vector3(1.1, 2.2, 0.1), Color(0.35, 0.12, 0.1), wb)
		leaf.rotation.y = yaw
		wb.interiors.add_site({"pos": pos, "out": rot * Vector3(0, 0, 1), "lat": W, "depth": D, "ceil": 2.9, "door_w": 1.1,
			"door_off": 0.0, "door_h": 2.2, "type": "house", "name": "house", "hide": [leaf], "slabs": []})
	_box_l(pos, rot, yaw, Vector3(0, 0.08, D * 0.5 + 0.5), Vector3(1.8, 0.16, 0.9), Color(0.7, 0.7, 0.72), false)
	_box_l(pos, rot, yaw, Vector3(0.9, 2.3, D * 0.5 + 0.08), Vector3(0.15, 0.2, 0.1), Color(1.0, 0.85, 0.5), false, 0.4, 2.0)
	# garage
	var gx := gs * (W * 0.5 + 2.25)
	_box_l(pos, rot, yaw, Vector3(gx, 1.3, -0.5), Vector3(4.5, 2.6, 6.0), wall.darkened(0.08), true)
	var gb := rot * Basis.from_scale(Vector3(4.9, 1.1, 6.4))
	_b("prism", Color(0.26, 0.28, 0.34), Transform3D(gb, pos + rot * Vector3(gx, 2.6 + 0.55, -0.5)))
	_b("prism", SNOW, Transform3D(rot * Basis.from_scale(Vector3(4.7, 1.0, 6.3)), pos + rot * Vector3(gx, 2.6 + 0.62, -0.5)), 1.0)
	_box_l(pos, rot, yaw, Vector3(gx, 1.05, 2.54), Vector3(3.6, 2.1, 0.1), Color(0.85, 0.85, 0.82), false, 0.5)
	if drive > 0.5:
		_box_l(pos, rot, yaw, Vector3(gx, 0.03, 2.5 + drive * 0.5), Vector3(3.6, 0.05, drive), Color(0.3, 0.31, 0.34), false, 1.0)
	# windows (batched quads owned by the world builder): two on the front, one on the end wall
	for sx in [-2.5, 2.5]:
		_window(pos + rot * Vector3(sx, 1.9, D * 0.5 + 0.03), yaw)
	_window(pos + rot * Vector3(-gs * (W * 0.5 + 0.03), 1.9, 0), yaw - gs * PI * 0.5)
	# curbside mailbox at the end of the walk
	_kit.mailbox(pos + rot * Vector3(-gs * 3.4, 0, D * 0.5 + 3.3), yaw)
	# footprints for tree blocking
	var f := pos + rot * Vector3(gs * 2.25, 0, 0)
	var ext := _swap_xz(Vector3(W + 4.5, 1.0, D + 4.0), yaw)
	_occ.append(Rect2(f.x - ext.x * 0.5 - 1.0, f.z - ext.z * 0.5 - 1.0, ext.x + 2.0, ext.z + 2.0 + drive))


func _box_l(pos: Vector3, rot: Basis, yaw: float, local: Vector3, size: Vector3, color: Color, solid: bool, rough := 0.9, emis := 0.0) -> void:
	var c := pos + rot * local
	_box(color, c, size, yaw, rough, emis)
	if solid:
		_col(c, _swap_xz(size, yaw))


func _window(p: Vector3, ang: float) -> void:
	var t := Transform3D(Basis(Vector3.UP, ang), p)
	if _rng.randf() < 0.5:
		wb._lit.append(t)
	else:
		wb._unlit.append(t)


# ------------------------------------------------------------ west end: farms
func _rural_west() -> void:
	# farmhouse, two barns, a silo, hay bales, fence lines and plowed snow fields
	_house(Vector3(-546.0, 0, 30.0), PI * 0.5, 1.0, Color(0.85, 0.84, 0.8), 6.0)
	_barn(Vector3(-546.0, 0, 3.0), 12.0, 16.0)
	_barn(Vector3(-546.0, 0, 52.0), 12.0, 14.0)
	var s := Vector3(-533.5, 0, 46.0)
	_b("cyl", Color(0.72, 0.74, 0.78), Transform3D(Basis.from_scale(Vector3(4.0, 12.0, 4.0)), s + Vector3(0, 6.0, 0)))
	_b("cone", Color(0.5, 0.52, 0.58), Transform3D(Basis.from_scale(Vector3(4.4, 1.6, 4.4)), s + Vector3(0, 12.8, 0)))
	_b("cyl", SNOW, Transform3D(Basis.from_scale(Vector3(4.1, 0.2, 4.1)), s + Vector3(0, 12.0, 0)), 1.0)
	_col(s + Vector3(0, 6.0, 0), Vector3(4.0, 12.0, 4.0))
	_occupy(s.x, s.z, 5.0, 5.0)
	for i in 7:
		var bp := Vector3(-532.0 - float(i % 4) * 1.9, 0.7, 10.0 + float(i / 4) * 1.8 - (4.0 if i > 4 else 0.0))
		_kit.hay_round(bp, 0.0 if i % 3 else 0.25)
		_occupy(bp.x, bp.z, 1.8, 1.8)
	_kit.hay_square(Vector3(-537.5, 0.4, 14.5), 0.1)
	_kit.hay_square(Vector3(-537.5, 1.2, 14.5), -0.1)
	_kit.barrel(Vector3(-538.6, 0, 13.0), PropKit.BLUE)
	_kit.barrel(Vector3(-539.4, 0, 13.4), PropKit.RED)
	# farm machines: tractor and a grain truck in the yard
	var tractor := PropKit.tractor(Color(0.2, 0.45, 0.22))
	var tractor_body := _farm_vehicle(tractor, Vector3(-535.0, 0, 20.0), 0.35, Vector3(2.4, 2.9, 3.8))
	SceneryCars.tag(tractor, "tractor", "sedan", Color(0.2, 0.45, 0.22), tractor_body)
	var truck := PropKit.grain_truck(Color(0.62, 0.2, 0.16))
	var truck_body := _farm_vehicle(truck, Vector3(-536.5, 0, 33.5), PI * 0.5, Vector3(1.95, 1.9, 4.7))
	SceneryCars.tag(truck, "grain", "pickup", Color(0.62, 0.2, 0.16), truck_body)
	# fence lines: long thin colliders, posts and two rails batched
	_fence(Vector2(-556.0, -54.0), Vector2(-452.0, -54.0))
	_fence(Vector2(-529.0, -54.0), Vector2(-529.0, 12.0))
	_fence(Vector2(-529.0, 36.0), Vector2(-529.0, 60.0))
	_fence(Vector2(-556.0, 60.0), Vector2(-447.0, 60.0))
	_fence(Vector2(-433.0, 60.0), Vector2(-330.0, 60.0))
	# plowed fields: rows of faint furrows
	var furrow := Color(0.8, 0.85, 0.93)
	var z := -50.0
	while z < -8.0:
		_box(furrow, Vector3(-515.0, 0.025, z), Vector3(82.0, 0.03, 0.5), 0.0, 1.0)
		z += 3.0
	z = 64.0
	while z < 96.0:
		_box(furrow, Vector3(-443.0, 0.025, z), Vector3(226.0, 0.03, 0.5), 0.0, 1.0)
		z += 3.5


## Place a built vehicle (faces -Z) with its collider. `size` is its footprint (width, height, length) before yaw.
func _farm_vehicle(v: Node3D, p: Vector3, yaw: float, size: Vector3) -> StaticBody3D:
	v.position = p
	v.rotation.y = yaw
	wb.add_child(v)
	var cy := absf(cos(yaw))
	var sy := absf(sin(yaw))
	var half := Vector3(size.x * cy + size.z * sy, 0.0, size.x * sy + size.z * cy)   # axis-aligned bound
	var body := _col(p + Vector3(0, size.y * 0.5, 0), Vector3(half.x, size.y, half.z))
	_occupy(p.x, p.z, half.x, half.z, 1.5)
	return body


func _barn(p: Vector3, w: float, d: float) -> void:
	# long axis along z; big door on the east face toward the end of Main Street
	var red := Color(0.55, 0.16, 0.14)
	if wb.interiors == null:
		_box(red, p + Vector3(0, 3.0, 0), Vector3(w, 6.0, d))
		_col(p + Vector3(0, 3.0, 0), Vector3(w, 6.0, d))
	else:   # story: hollow barn, big door on the east face
		var side := (d - 4.8) * 0.5
		for q in [[Vector3(-w * 0.5 + 0.125, 3.0, 0), Vector3(0.25, 6.0, d)],
				[Vector3(0, 3.0, -d * 0.5 + 0.125), Vector3(w - 0.5, 6.0, 0.25)],
				[Vector3(0, 3.0, d * 0.5 - 0.125), Vector3(w - 0.5, 6.0, 0.25)],
				[Vector3(w * 0.5 - 0.125, 3.0, -d * 0.5 + side * 0.5), Vector3(0.25, 6.0, side)],
				[Vector3(w * 0.5 - 0.125, 3.0, d * 0.5 - side * 0.5), Vector3(0.25, 6.0, side)],
				[Vector3(w * 0.5 - 0.125, 5.1, 0), Vector3(0.25, 1.8, 4.8)]]:
			_box(red, p + q[0], q[1])
			_col(p + q[0], q[1])
	_b("prism", Color(0.28, 0.26, 0.28), Transform3D(Basis.from_scale(Vector3(w + 1.2, 3.8, d + 1.2)), p + Vector3(0, 7.9, 0)))
	_b("prism", SNOW, Transform3D(Basis.from_scale(Vector3(w + 1.0, 3.6, d + 1.0)), p + Vector3(0, 8.05, 0)), 1.0)
	var fx := p.x + w * 0.5 + 0.06
	if wb.interiors == null:
		_box(Color(0.9, 0.88, 0.8), Vector3(fx, 2.1, p.z), Vector3(0.1, 4.2, 5.2))
		_box(red.darkened(0.3), Vector3(fx + 0.03, 2.1, p.z), Vector3(0.1, 3.8, 4.8))
		_box(Color(0.9, 0.88, 0.8), Vector3(fx + 0.06, 2.1, p.z), Vector3(0.1, 0.18, 5.0))
	else:
		var leaves := [wb._deco(Vector3(fx, 2.1, p.z), Vector3(0.1, 4.2, 4.8), red.darkened(0.3), wb),
			wb._deco(Vector3(fx + 0.06, 2.1, p.z), Vector3(0.04, 0.18, 4.8), Color(0.9, 0.88, 0.8), wb)]
		wb.interiors.add_site({"pos": Vector3(p.x, 0, p.z), "out": Vector3(1, 0, 0), "lat": d, "depth": w, "ceil": 4.2, "door_w": 4.8,
			"door_off": 0.0, "door_h": 4.2, "type": "garage", "name": "barn", "hide": leaves, "slabs": []})
	_occupy(p.x, p.z, w, d, 2.0)


func _fence(a: Vector2, b: Vector2) -> void:
	var len := a.distance_to(b)
	var mid := (a + b) * 0.5
	var along_x := absf(b.x - a.x) > absf(b.y - a.y)
	_kit.fence(a, b, 2.5)
	_col(Vector3(mid.x, 0.6, mid.y), Vector3(len, 1.2, 0.2) if along_x else Vector3(0.2, 1.2, len))
	_occ.append(Rect2(minf(a.x, b.x) - 1.5, minf(a.y, b.y) - 1.5, absf(b.x - a.x) + 3.0, absf(b.y - a.y) + 3.0))


# ------------------------------------------------------------ trees
func _trees() -> void:
	var made := 0
	var tries := 0
	while made < 90 and tries < 1500:
		tries += 1
		var x := _rng.randf_range(-556.0, -332.0)
		var z := _rng.randf_range(-92.0, 94.0)
		if _tree_blocked(x, z):
			continue
		made += 1
		var s := _rng.randf_range(0.8, 1.4)
		_b("cone", Color(0.16, 0.3, 0.24), Transform3D(Basis.from_scale(Vector3(3.4, 5.2, 3.4) * s), Vector3(x, 2.6 * s, z)), 0.95)
		_b("cone", SNOW, Transform3D(Basis.from_scale(Vector3(2.0, 2.6, 2.0) * s), Vector3(x, 3.5 * s, z)), 1.0)
		_b("cyl", Color(0.28, 0.2, 0.15), Transform3D(Basis.from_scale(Vector3(0.4, 1.0, 0.4) * s), Vector3(x, 0.5 * s, z)), 0.95)
		if made % 3 == 0:
			_col(Vector3(x, 1.0, z), Vector3(0.5, 2.0, 0.5))


func _tree_blocked(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for r in _occ:
		if r.has_point(p):
			return true
	return false
