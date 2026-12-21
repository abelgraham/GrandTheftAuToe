class_name TownModelsEast
extends RefCounted
## East St. Cloud (x 92..118): railway line, workshops, fenced lots, vehicle yard and the radio
## mast skyline cue on the east bank. Rails are flat visual strips, so the road crossings stay open.

const STEEL := Color(0.3, 0.32, 0.38)
const SNOW := Color(0.93, 0.96, 1.0)
const FENCE := Color(0.42, 0.44, 0.5)
const ASPHALT := Color(0.2, 0.22, 0.26)


static func build(wb: Node3D) -> void:
	_rails(wb)
	_workshops(wb)
	_yard(wb)
	_lots(wb)
	_mast(wb)


## Rail spans along z, broken for the two roads (10 m road + 2 m shoulder each side).
static func _rails(wb: Node3D) -> void:
	var x: float = TownLayout.RAIL_X
	var gaps: Array = []
	for z: float in TownLayout.EAST_ROAD_Z:
		gaps.append([z - 6.0, z + 6.0])
	gaps.sort_custom(func(a, b): return a[0] < b[0])
	var spans: Array = []
	var cur: float = TownLayout.Z_MIN + 1.0
	for g in gaps:
		spans.append([cur, g[0]])
		cur = g[1]
	spans.append([cur, TownLayout.SOUTH_RIVER_Z - 3.0])
	var ties: Array[Transform3D] = []
	for sp in spans:
		var z0: float = sp[0]
		var z1: float = sp[1]
		var zc := (z0 + z1) * 0.5
		var len := z1 - z0
		wb._deco(Vector3(x, 0.05, zc), Vector3(3.4, 0.06, len), Color(0.55, 0.57, 0.6), wb)       # ballast
		for dx in [-0.72, 0.72]:
			wb._deco(Vector3(x + dx, 0.13, zc), Vector3(0.1, 0.1, len), Color(0.38, 0.36, 0.36), wb, 0.4)
		var t := z0 + 0.5
		while t < z1:
			ties.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.09, t)))
			t += 0.9
		# bumper post where the line stops at a crossing
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = CharacterBuilder.box(Vector3(2.4, 0.07, 0.25))
	mm.instance_count = ties.size()
	for i in ties.size():
		mm.set_instance_transform(i, ties[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = wb._mat(Color(0.3, 0.22, 0.17), 0.95)
	wb.add_child(mmi)
	# crossbucks beyond the kerb pads at each crossing
	for z: float in TownLayout.EAST_ROAD_Z:
		for s in [-1.0, 1.0]:
			var zz: float = z + s * 9.6
			wb._solid(Vector3(x + 3.2, 1.3, zz), Vector3(0.14, 2.6, 0.14), Color(0.85, 0.85, 0.88))
			var cross: MeshInstance3D = wb._deco(Vector3(x + 3.2, 2.5, zz), Vector3(1.4, 0.2, 0.05), Color(0.9, 0.9, 0.92), wb, 0.5, 0.15)
			cross.rotation.z = 0.6
			var cross2: MeshInstance3D = wb._deco(Vector3(x + 3.2, 2.5, zz), Vector3(1.4, 0.2, 0.05), Color(0.9, 0.9, 0.92), wb, 0.5, 0.15)
			cross2.rotation.z = -0.6
			wb._deco(Vector3(x + 3.2, 3.1, zz), Vector3(0.18, 0.18, 0.12), Color(1, 0.1, 0.1), wb, 0.3, 2.5)
	wb._deco(Vector3(x + 3.2, 3.6, -9.6), Vector3(1.6, 0.8, 0.06), Color(0.15, 0.15, 0.18), wb)
	wb._label(wb, "RAILROAD\nCROSSING", Vector3(x + 3.2, 3.6, -9.55), 0.26, Color(1, 1, 0.9), 0.0)


static func _workshops(wb: Node3D) -> void:
	# east of the line, fronts toward the tracks (face "w"); depth along z kept clear of both roads
	var east := [
		[-80.0, 12.0, 7.0, 5.5, Color(0.5, 0.36, 0.3), "SKI-DOO\nSERVICE"],
		[-34.0, 14.0, 7.0, 5.0, Color(0.38, 0.42, 0.45), "RIVERSIDE\nWELDING"],
		[20.0, 14.0, 7.0, 5.5, Color(0.55, 0.45, 0.32), "NORTHERN\nTIRE"],
		[46.0, 12.0, 7.0, 5.0, Color(0.42, 0.34, 0.34), "CHAIN & SPROCKET"],
	]
	for e in east:
		wb._building(113.6, e[0], e[2], e[3], e[1], e[4], e[5], "w")
	# west of the line: bigger sheds that face east toward the tracks
	var west := [
		[-84.0, 12.0, 9.0, 6.0, Color(0.4, 0.45, 0.4), "EAST SIDE\nPALLET CO."],
		[56.0, 10.0, 9.0, 6.0, Color(0.46, 0.4, 0.36), "TRI-COUNTY\nTOWING"],
	]
	for e in west:
		wb._building(97.5, e[0], e[2], e[3], e[1], e[4], e[5], "e")


## Vehicle pickup / drop-off yard: fenced asphalt apron south of the Veterans crossing, open to the north.
static func _yard(wb: Node3D) -> void:
	var x0 := 93.5
	var x1 := 102.5
	var z0 := 14.0
	var z1 := 42.0
	wb._deco(Vector3((x0 + x1) * 0.5, 0.045, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.03, z1 - z0), ASPHALT, wb)
	# apron joining the road shoulder so cars can drive in
	wb._deco(Vector3((x0 + x1) * 0.5, 0.045, 9.5), Vector3(x1 - x0, 0.03, 9.0), ASPHALT, wb)
	# bay lines (cars park along the west fence, nose east)
	var z := z0 + 2.0
	while z < z1 - 1.0:
		wb._deco(Vector3((x0 + x1) * 0.5 - 0.6, 0.065, z), Vector3(5.2, 0.01, 0.15), Color(0.9, 0.9, 0.5), wb)
		z += 5.0
	wb._deco(Vector3(x1 - 1.0, 0.065, (z0 + z1) * 0.5), Vector3(0.15, 0.01, z1 - z0), Color(0.9, 0.9, 0.5), wb)
	# fence: west, south and east sides
	_fence_z(wb, x0 - 0.3, z0 + 5.0, z1)
	_fence_z(wb, x1 + 0.3, z0 + 5.0, z1)
	_fence_x(wb, z1, x0 - 0.3, x1 + 0.3)
	# gate posts, lit arch sign
	for gx in [x0 - 0.3, x1 + 0.3]:
		wb._solid(Vector3(gx, 1.5, z0 + 5.0), Vector3(0.35, 3.0, 0.35), Color(0.35, 0.37, 0.42))
	var board: MeshInstance3D = wb._deco(Vector3((x0 + x1) * 0.5, 3.4, z0 + 5.0), Vector3(10.0, 1.0, 0.2), Color(0.1, 0.12, 0.2), wb, 0.5)
	board.name = "YardArch"
	wb._label(wb, "VEHICLE PICKUP / DROP-OFF", Vector3((x0 + x1) * 0.5, 3.4, z0 + 5.0 - 0.13), 0.38, Color(1.0, 0.85, 0.4), PI)
	wb._label(wb, "VEHICLE PICKUP / DROP-OFF", Vector3((x0 + x1) * 0.5, 3.4, z0 + 5.0 + 0.13), 0.38, Color(1.0, 0.85, 0.4), 0.0)
	# office hut at the south end
	wb._building(98.0, 40.0, 5.0, 3.2, 3.2, Color(0.5, 0.45, 0.35), "OFFICE", "n")
	wb._deco(Vector3(98.0, 4.5, z0 + 5.0), Vector3(0.2, 0.2, 0.2), Color(1, 0.9, 0.6), wb, 0.3, 2.5)
	var o := OmniLight3D.new()
	o.light_color = Color(1.0, 0.85, 0.6)
	o.light_energy = 1.0
	o.omni_range = 14.0
	o.position = Vector3(98.0, 5.0, 28.0)
	wb.add_child(o)


## Two fenced storage lots on the west side of the line, north of the Veterans crossing.
static func _lots(wb: Node3D) -> void:
	_lot(wb, 94.0, 102.5, -50.0, -14.0, Color(0.5, 0.35, 0.2))   # stacked pallets and containers
	_lot(wb, 94.0, 102.5, -76.0, -66.0, Color(0.3, 0.38, 0.5))
	# one container in the big lot
	wb._solid(Vector3(98.2, 1.3, -32.0), Vector3(2.5, 2.6, 6.0), Color(0.55, 0.22, 0.18))
	wb._solid(Vector3(98.2, 1.3, -24.0), Vector3(2.5, 2.6, 6.0), Color(0.2, 0.35, 0.5))
	for p in [Vector3(96.0, 0.5, -44.0), Vector3(99.0, 0.5, -44.5), Vector3(96.5, 0.5, -18.0)]:
		wb._solid(p, Vector3(1.4, 1.0, 1.4), Color(0.5, 0.38, 0.24))


static func _lot(wb: Node3D, x0: float, x1: float, z0: float, z1: float, tint: Color) -> void:
	wb._deco(Vector3((x0 + x1) * 0.5, 0.045, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.03, z1 - z0), tint.darkened(0.7), wb)
	_fence_z(wb, x0 - 0.3, z0, z1)
	_fence_z(wb, x1 + 0.3, z0, z1)
	_fence_x(wb, z0, x0 - 0.3, x1 + 0.3)
	_fence_x(wb, z1, x0 - 0.3, x1 + 0.3)


static func _fence_z(wb: Node3D, x: float, z0: float, z1: float) -> void:
	wb._collider(Vector3(x, 0.9, (z0 + z1) * 0.5), Vector3(0.12, 1.8, z1 - z0))
	wb._deco(Vector3(x, 1.4, (z0 + z1) * 0.5), Vector3(0.03, 0.9, z1 - z0), FENCE, wb, 0.6)
	wb._deco(Vector3(x, 1.85, (z0 + z1) * 0.5), Vector3(0.08, 0.08, z1 - z0), STEEL, wb)
	var z := z0
	while z <= z1 + 0.01:
		wb._deco(Vector3(x, 0.95, z), Vector3(0.1, 1.9, 0.1), STEEL, wb)
		z += 4.0


static func _fence_x(wb: Node3D, z: float, x0: float, x1: float) -> void:
	wb._collider(Vector3((x0 + x1) * 0.5, 0.9, z), Vector3(x1 - x0, 1.8, 0.12))
	wb._deco(Vector3((x0 + x1) * 0.5, 1.4, z), Vector3(x1 - x0, 0.9, 0.03), FENCE, wb, 0.6)
	wb._deco(Vector3((x0 + x1) * 0.5, 1.85, z), Vector3(x1 - x0, 0.08, 0.08), STEEL, wb)
	var x := x0
	while x <= x1 + 0.01:
		wb._deco(Vector3(x, 0.95, z), Vector3(0.1, 1.9, 0.1), STEEL, wb)
		x += 4.0


## Lattice radio mast with red beacons, behind the storefront row: the "navigate home" cue.
static func _mast(wb: Node3D) -> void:
	var p := Vector3(216.0, 0.0, -36.0)
	var h := 46.0
	wb._solid(Vector3(p.x, 0.5, p.z), Vector3(2.4, 1.0, 2.4), Color(0.5, 0.52, 0.56))
	var seg := 8.0
	var y := 1.0
	while y < h:
		var w := lerpf(1.6, 0.4, y / h)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				wb._deco(Vector3(p.x + sx * w * 0.5, y + seg * 0.5, p.z + sz * w * 0.5), Vector3(0.12, seg, 0.12), STEEL, wb)
		for a in [0.0, seg * 0.5]:
			wb._deco(Vector3(p.x, y + a, p.z + w * 0.5), Vector3(w, 0.08, 0.08), STEEL, wb)
			wb._deco(Vector3(p.x, y + a, p.z - w * 0.5), Vector3(w, 0.08, 0.08), STEEL, wb)
			wb._deco(Vector3(p.x + w * 0.5, y + a, p.z), Vector3(0.08, 0.08, w), STEEL, wb)
			wb._deco(Vector3(p.x - w * 0.5, y + a, p.z), Vector3(0.08, 0.08, w), STEEL, wb)
		y += seg
	for by in [16.0, 32.0, h]:
		var b: MeshInstance3D = wb._deco(Vector3(p.x, by, p.z), Vector3(0.7, 0.7, 0.7), Color(1.0, 0.1, 0.1), wb, 0.3, 3.5)
		b.name = "MastBeacon"
	SignFit.back(wb._label(wb, "KSRP 99.3", Vector3(p.x, 6.0, p.z + 1.3), 0.6, Color(1.0, 0.9, 0.5), 0.0))
