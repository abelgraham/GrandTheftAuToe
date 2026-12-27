class_name SouthMetro
extends RefCounted
## Rough first pass at everything beyond the old town: St. Cloud Sky Central airport to the east,
## Highway 10 south out of Sauk Rapids, Minneapolis, and the Minneapolis airport below it.
## Towers are a few MultiMeshes and plain box colliders, so it costs little from across the map.

const HWY_X := 186.0                                   # Benton Drive carries on south
const STC := Rect2(256.0, -98.0, 304.0, 196.0)         # x, z, w, d
const METRO := Rect2(40.0, 98.0, 520.0, 802.0)
const COLS: Array[float] = [96.0, 186.0, 280.0, 376.0, 472.0]
const ROWS: Array[float] = [300.0, 372.0, 444.0, 520.0]
const ROAD_W := 10.0
const PURPLE := Color(0.3, 0.13, 0.48)
const GOLD := Color(0.98, 0.78, 0.18)
const ASPHALT := Color(0.17, 0.19, 0.23)
const CONCRETE := Color(0.62, 0.65, 0.7)
const SNOW := Color(0.9, 0.93, 0.98)

## Where the aircraft wait: [kind, position, heading].
const PARKED := [
	["plane", Vector3(330.0, 0.1, 40.0), -PI / 2.0],
	["heli", Vector3(312.0, 0.1, -8.0), PI],
	["plane", Vector3(130.0, 0.1, 800.0), -PI / 2.0],
	["heli", Vector3(186.0, 0.1, 736.0), 0.0],
]


static func extend_graph(graph: RoadGraph) -> void:
	var shared := {}
	for z in ROWS:
		graph.add_row(z, COLS, shared)
	for x in COLS:
		graph.add_column(x, ROWS, shared)
	graph.refresh_ends()


static func build(wb: Node3D) -> void:
	_ground(wb)
	_roads(wb)
	_sky_central(wb)
	_minneapolis(wb)
	_msp(wb)


static func _slab(wb: Node3D, x0: float, z0: float, x1: float, z1: float, y: float, color: Color) -> void:
	wb._deco(Vector3((x0 + x1) * 0.5, y, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.04, z1 - z0), color)


static func _ground(wb: Node3D) -> void:
	wb._solid(Vector3(416.0, -0.5, 0.0), Vector3(304.0, 1.0, 260.0), SNOW, null, 1.0)
	wb._solid(Vector3(300.0, -0.5, 521.0), Vector3(536.0, 1.0, 782.0), SNOW, null, 1.0)


static func _sign(wb: Node3D, text: String, pos: Vector3, size: float, color := Color(0.96, 0.96, 0.9), yaw := 0.0, far := 220.0) -> void:
	var l: Label3D = wb._label(wb, text, pos, size, color, yaw)
	l.visibility_range_end = far


## A sign on two posts, readable from both sides.
static func _board(wb: Node3D, text: String, pos: Vector3, w: float, yaw := 0.0, back := Color(0.07, 0.28, 0.18)) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	wb.add_child(root)
	wb._deco(Vector3(0, 3.6, 0), Vector3(w, 1.8, 0.18), back, root)
	for sx in [-1.0, 1.0]:
		wb._deco(Vector3(sx * w * 0.4, 1.35, 0), Vector3(0.18, 2.7, 0.18), Color(0.4, 0.42, 0.46), root)
	var size := minf(0.6, (w - 0.6) / maxf(1.0, text.length() * 0.62))
	for side in [1.0, -1.0]:
		var l: Label3D = wb._label(root, text, Vector3(0, 3.6, 0.11 * side), size, Color(0.96, 0.96, 0.9), 0.0 if side > 0.0 else PI)
		l.visibility_range_end = 180.0


static func _roads(wb: Node3D) -> void:
	_slab(wb, HWY_X - 5.0, 60.0, HWY_X + 5.0, ROWS[0], 0.03, ASPHALT)
	_slab(wb, HWY_X - 0.12, 72.0, HWY_X + 0.12, ROWS[0] - 6.0, 0.06, GOLD)
	for z in ROWS:
		_slab(wb, COLS[0] - 5.0, z - 5.0, COLS[-1] + 5.0, z + 5.0, 0.031, ASPHALT)
	for x in COLS:
		_slab(wb, x - 5.0, ROWS[0], x + 5.0, ROWS[-1], 0.032, ASPHALT)
	_slab(wb, 275.0, ROWS[-1], 285.0, 690.0, 0.033, ASPHALT)          # airport road
	_slab(wb, 230.0, -5.0, 300.0, 5.0, 0.034, ASPHALT)                # road out to Sky Central
	_board(wb, "HWY 10 SOUTH  MINNEAPOLIS 65", Vector3(HWY_X + 9.0, 0, 78.0), 11.0)
	_board(wb, "SAUK RAPIDS  ST. CLOUD", Vector3(HWY_X - 9.0, 0, 270.0), 9.0)
	_board(wb, "MINNEAPOLIS  CITY OF LAKES", Vector3(HWY_X + 10.0, 0, 250.0), 10.0, 0.0, PURPLE)
	_board(wb, "SKY CENTRAL AIRPORT", Vector3(248.0, 0, -9.0), 8.0, -PI / 2.0)
	_board(wb, "AIRPORT  MSP TERMINAL", Vector3(290.0, 0, 540.0), 8.0, 0.0)


static func _runway(wb: Node3D, x0: float, x1: float, z: float) -> void:
	_slab(wb, x0, z - 10.0, x1, z + 10.0, 0.04, Color(0.13, 0.14, 0.17))
	var x := x0 + 14.0
	while x < x1 - 14.0:
		_slab(wb, x, z - 0.3, x + 7.0, z + 0.3, 0.07, Color(0.93, 0.93, 0.9))
		x += 14.0
	for end in [x0 + 4.0, x1 - 10.0]:
		for i in 6:
			_slab(wb, end, z - 8.0 + i * 3.0, end + 6.0, z - 6.8 + i * 3.0, 0.071, Color(0.93, 0.93, 0.9))
	x = x0
	while x <= x1:
		for side in [-11.0, 11.0]:
			CharacterBuilder.mesh(wb, CharacterBuilder.box(Vector3(0.25, 0.35, 0.25)), Vector3(x, 0.18, z + side), CharacterBuilder.mat(Color(0.3, 0.6, 1.0), 0.4, 2.0)).visibility_range_end = 200.0
		x += 16.0


static func _hangar(wb: Node3D, pos: Vector3, w: float, text: String) -> void:
	var metal := Color(0.48, 0.53, 0.6)
	wb._solid(pos + Vector3(0, 4.0, -7.0), Vector3(w, 8.0, 0.5), metal)
	for sx in [-1.0, 1.0]:
		wb._solid(pos + Vector3(sx * w * 0.5, 4.0, 0), Vector3(0.5, 8.0, 14.0), metal)
	wb._deco(pos + Vector3(0, 8.3, 0), Vector3(w + 1.0, 0.6, 15.0), Color(0.3, 0.34, 0.42))
	_sign(wb, text, pos + Vector3(0, 7.2, 7.4), 0.9)


static func _terminal(wb: Node3D, pos: Vector3, w: float, name_text: String, sub: String) -> void:
	wb._solid(pos + Vector3(0, 3.5, 0), Vector3(w, 7.0, 12.0), Color(0.7, 0.72, 0.75))
	wb._deco(pos + Vector3(0, 2.6, 6.05), Vector3(w - 3.0, 3.6, 0.15), Color(0.28, 0.5, 0.66), null, 0.15, 0.25)
	wb._deco(pos + Vector3(0, 7.2, 0.5), Vector3(w + 2.0, 0.5, 14.0), Color(0.25, 0.28, 0.34))
	_sign(wb, name_text, pos + Vector3(0, 6.0, 6.2), 1.2)
	_sign(wb, sub, pos + Vector3(0, 4.9, 6.2), 0.55, GOLD)
	var tower := pos + Vector3(w * 0.5 + 8.0, 0, 0)
	wb._solid(tower + Vector3(0, 9.0, 0), Vector3(3.6, 18.0, 3.6), CONCRETE)
	wb._deco(tower + Vector3(0, 19.3, 0), Vector3(6.4, 2.6, 6.4), Color(0.2, 0.42, 0.55), null, 0.1, 0.3)
	wb._deco(tower + Vector3(0, 21.0, 0), Vector3(7.0, 0.8, 7.0), Color(0.25, 0.28, 0.34))
	CharacterBuilder.mesh(wb, CharacterBuilder.box(Vector3(0.5, 0.5, 0.5)), tower + Vector3(0, 22.0, 0), CharacterBuilder.mat(Color(1, 0.2, 0.15), 0.3, 3.0))


static func _sky_central(wb: Node3D) -> void:
	_slab(wb, 296.0, -34.0, 372.0, 24.0, 0.035, CONCRETE)          # apron
	_slab(wb, 312.0, 24.0, 324.0, 32.0, 0.036, CONCRETE)           # taxiway
	_runway(wb, 296.0, 548.0, 40.0)
	_terminal(wb, Vector3(334.0, 0, -44.0), 34.0, "SKY CENTRAL", "ST. CLOUD REGIONAL  STC")
	_hangar(wb, Vector3(402.0, 0, -20.0), 20.0, "PETE'S FLYING SERVICE")
	_hangar(wb, Vector3(428.0, 0, -20.0), 20.0, "NORTHSTAR AIR")


static func _msp(wb: Node3D) -> void:
	_slab(wb, 110.0, 690.0, 440.0, 790.0, 0.035, CONCRETE)
	_runway(wb, 90.0, 540.0, 804.0)
	_runway(wb, 90.0, 540.0, 854.0)
	_terminal(wb, Vector3(280.0, 0, 704.0), 90.0, "MINNEAPOLIS-ST. PAUL", "TERMINAL 1  MSP")
	_hangar(wb, Vector3(140.0, 0, 710.0), 26.0, "SUN COUNTY CARGO")
	_hangar(wb, Vector3(420.0, 0, 710.0), 26.0, "LOON AIR")


static func _windows(tint: Color) -> StandardMaterial3D:
	var img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	img.fill(tint)
	for y in range(3, 12):
		for x in range(3, 13):
			if x != 7 and x != 8:
				img.set_pixel(x, y, tint.darkened(0.55).lerp(Color(0.45, 0.62, 0.8), 0.45))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.28, 0.28, 0.28)
	m.roughness = 0.6
	return m


static func _towers(wb: Node3D) -> void:
	var tints := [Color(0.5, 0.55, 0.66), Color(0.62, 0.42, 0.34), Color(0.74, 0.7, 0.6), Color(0.3, 0.4, 0.55)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 612   # the area code
	var lots := [[], [], [], []]
	for i in COLS.size() - 1:
		for j in ROWS.size() - 1:
			var block := Rect2(COLS[i] + 9.0, ROWS[j] + 9.0, COLS[i + 1] - COLS[i] - 18.0, ROWS[j + 1] - ROWS[j] - 18.0)
			if (i == 3 and j == 1) or (i == 1 and j == 1) or j == 0 and i == 0:
				continue   # stadium, plaza and the side-story block
			var downtown := 1.0 if (i == 1 or i == 2) else 0.45
			for k in 2:
				var w := block.size.x * 0.5 - 3.0
				var h := rng.randf_range(8.0, 16.0) + rng.randf_range(10.0, 40.0) * downtown
				var d := block.size.y - rng.randf_range(2.0, 14.0)
				var c := Vector3(block.position.x + block.size.x * (0.25 + 0.5 * k), h * 0.5, block.get_center().y)
				lots[rng.randi_range(0, 3)].append(Transform3D(Basis.from_scale(Vector3(w, h, d)), c))
				wb._collider(c, Vector3(w, h, d))
	for t in 4:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = BoxMesh.new()
		mm.instance_count = lots[t].size()
		for n in lots[t].size():
			mm.set_instance_transform(n, lots[t][n])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _windows(tints[t])
		mi.name = "Towers%d" % t
		wb.add_child(mi)


static func _minneapolis(wb: Node3D) -> void:
	_towers(wb)
	# the landmark tower with the lit crown
	var c := Vector3(233.0, 0, 408.0)
	wb._collider(c + Vector3(0, 32.0, 0), Vector3(20.0, 64.0, 20.0))
	var glass := CharacterBuilder.mesh(wb, BoxMesh.new(), c + Vector3(0, 32.0, 0), _windows(Color(0.22, 0.34, 0.55)))
	glass.scale = Vector3(20.0, 64.0, 20.0)
	for step in 3:
		wb._deco(c + Vector3(0, 65.0 + step * 2.0, 0), Vector3(16.0 - step * 4.0, 2.0, 16.0 - step * 4.0), Color(0.75, 0.88, 1.0), null, 0.2, 1.2)
	_sign(wb, "NORTHSTAR CENTER", c + Vector3(0, 5.0, 26.0), 1.0, GOLD)

	# the football stadium: a purple glass ship's prow
	var s := Vector3(424.0, 0, 408.0)
	wb._solid(s + Vector3(0, 8.0, 0), Vector3(64.0, 16.0, 48.0), Color(0.19, 0.14, 0.26))
	var roof := PrismMesh.new()
	roof.size = Vector3(48.0, 20.0, 64.0)
	roof.left_to_right = 0.3
	CharacterBuilder.mesh(wb, roof, s + Vector3(0, 26.0, 0), CharacterBuilder.mat(PURPLE, 0.15), Vector3(0, PI / 2.0, 0))
	for sx in [-1.0, 1.0]:
		wb._deco(s + Vector3(sx * 32.1, 7.0, 0), Vector3(0.2, 9.0, 30.0), Color(0.35, 0.55, 0.75), null, 0.1, 0.3)
		wb._deco(s + Vector3(sx * 32.2, 13.2, 0), Vector3(0.3, 1.2, 48.0), GOLD, null, 0.4, 0.5)
		_sign(wb, "SKOL STADIUM\nHOME OF THE VIKINGS", s + Vector3(sx * 32.5, 10.0, 0), 2.0, GOLD, sx * PI / 2.0, 260.0)
		_sign(wb, "SKOL", s + Vector3(sx * 32.5, 3.5, 0), 3.0, Color(1, 1, 1), sx * PI / 2.0, 260.0)
	# the giant horn out front
	var horn := s + Vector3(-42.0, 0, 26.0)
	for i in 9:
		var t := i / 8.0
		var seg := CharacterBuilder.cyl(1.5 * (1.0 - t) + 0.12, 1.5 * (1.0 - (i - 1) / 8.0) + 0.12, 1.5, 10)
		var bend := t * 1.5
		CharacterBuilder.mesh(wb, seg, horn + Vector3(sin(bend) * 5.0 * t, 1.0 + i * 1.15, 0), CharacterBuilder.mat(GOLD if i == 2 or i == 5 else Color(0.93, 0.9, 0.8), 0.45), Vector3(0, 0, -bend))
	_board(wb, "SKOL  SUNDAY  WE MEAN IT THIS YEAR", horn + Vector3(0, 0, 9.0), 12.0, 0.0, PURPLE)

	# plaza: the walleye on a fork, and a coffee counter
	var p := Vector3(233.0, 0, 478.0)
	wb._solid(p + Vector3(0, 0.4, 0), Vector3(8.0, 0.8, 8.0), CONCRETE)
	wb._deco(p + Vector3(0, 4.0, 0), Vector3(0.6, 7.0, 0.6), Color(0.75, 0.77, 0.82), null, 0.25)
	for i in [-1.0, 0.0, 1.0]:
		wb._deco(p + Vector3(i * 0.9, 8.6, 0), Vector3(0.35, 2.4, 0.35), Color(0.75, 0.77, 0.82), null, 0.25)
	var fish := CharacterBuilder.mesh(wb, CharacterBuilder.sphere(1.0), p + Vector3(0, 10.4, 0), CharacterBuilder.mat(Color(0.55, 0.52, 0.24), 0.35))
	fish.scale = Vector3(3.6, 1.2, 0.8)
	wb._deco(p + Vector3(4.0, 10.4, 0), Vector3(1.4, 2.2, 0.25), Color(0.5, 0.44, 0.2))
	_sign(wb, "WALLEYE, ON A FORK\n(the city paid for this)", p + Vector3(0, 2.2, 4.2), 0.5)
	wb._solid(Vector3(205.0, 2.0, 458.0), Vector3(9.0, 4.0, 7.0), Color(0.62, 0.3, 0.22))
	_sign(wb, "HODAN'S COFFEE\nSAMBUSAS HOT ALL DAY", Vector3(205.0, 3.0, 461.7), 0.6, GOLD)
