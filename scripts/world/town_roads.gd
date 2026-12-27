class_name TownRoads
extends RefCounted
## Roads, river, bridges and bank rails of the compressed St. Cloud / Sauk Rapids world, driven by
## TownLayout. Called by WorldBuilder.build() after the original district exists. Landmarks and
## storefronts live in TownLandmarks. Everything solid is on collision layer 1 through the
## WorldBuilder helpers, so the navmesh, the minimap export and the server footprints see it.

const ROAD := Color(0.17, 0.19, 0.23)
const WATER := Color(0.42, 0.58, 0.74)
const DARK_WATER := Color(0.13, 0.2, 0.3)
const STEEL := Color(0.3, 0.32, 0.38)
const RAIL_H := 1.2


static func build(wb: Node3D) -> void:
	_water(wb)
	_roads(wb)
	_banks(wb)
	for i in TownLayout.BRIDGE_Z.size():
		_bridge(wb, i)
	_road_signs(wb)


static func extend_graph(graph: RoadGraph) -> void:
	var shared := {}
	var rows: Array = TownLayout.EAST_ROAD_Z
	for z: float in rows:
		graph.extend_east(z, [TownLayout.RIVER_X0 - 20.0, (TownLayout.RIVER_X0 + TownLayout.RIVER_X1) * 0.5, TownLayout.BENTON_X, TownLayout.EAST_END_X], shared)
	var zs := [TownLayout.BENTON_Z0]
	for z: float in [-60.0, 0.0]:
		zs.append(z)
	zs.append(TownLayout.BENTON_Z1)
	graph.add_column(TownLayout.BENTON_X, zs, shared)


# ------------------------------------------------------------------ water
static func _water(wb: Node3D) -> void:
	var x0 := TownLayout.RIVER_X0
	var x1 := TownLayout.RIVER_X1
	# the river turns north: a slab for the N-S run and an extension of the old south strip to it
	wb._deco(Vector3((x0 + x1) * 0.5, 0.03, 0.0), Vector3(x1 - x0, 0.06, 200.0), WATER, wb, 0.3)
	wb._deco(Vector3((100.0 + x1) * 0.5, 0.045, 84.0), Vector3(x1 - 100.0, 0.06, 36.0), Color(0.62, 0.74, 0.84), wb, 0.3)
	# dark open water between snow-covered rocks along the rapids (visual only; the bank rail keeps people out)
	var z0: float = TownLayout.RAPIDS_ROCKS_Z[0]
	var z1: float = TownLayout.RAPIDS_ROCKS_Z[1]
	wb._deco(Vector3(x1 - 9.0, 0.07, (z0 + z1) * 0.5), Vector3(14.0, 0.03, z1 - z0), DARK_WATER, wb, 0.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7717
	for i in 16:
		var p := Vector3(rng.randf_range(x1 - 16.0, x1 - 1.5), 0.1, rng.randf_range(z0 + 1.0, z1 - 1.0))
		var rock := CharacterBuilder.mesh(wb, CharacterBuilder.sphere(rng.randf_range(0.5, 1.1)), p, wb._mat(Color(0.32, 0.34, 0.38), 0.9))
		rock.scale = Vector3(1.3, 0.6, 1.0)
		var cap := CharacterBuilder.mesh(wb, CharacterBuilder.sphere(0.5), p + Vector3(0, 0.25, 0), wb._mat(Color(0.92, 0.95, 1.0), 1.0))
		cap.scale = Vector3(1.2, 0.35, 0.9)
	# ice patches
	for i in 10:
		wb._deco(Vector3(rng.randf_range(x0 + 4.0, x1 - 4.0), 0.07, rng.randf_range(-92.0, 62.0)),
			Vector3(rng.randf_range(4, 10), 0.03, rng.randf_range(2, 6)), Color(0.85, 0.9, 0.95), wb)


# ------------------------------------------------------------------ roads
static func _roads(wb: Node3D) -> void:
	var xf: Array[Transform3D] = []
	for z: float in TownLayout.EAST_ROAD_Z:
		# old main streets run to x=90; continue to the river, then from the far bank to the dead end
		wb._deco(Vector3((90.0 + TownLayout.RIVER_X0) * 0.5, 0.025, z), Vector3(TownLayout.RIVER_X0 - 90.0, 0.04, wb.ROAD_W), ROAD, wb)
		var east0 := TownLayout.RIVER_X1
		wb._deco(Vector3((east0 + TownLayout.EAST_END_X + 5.0) * 0.5, 0.025, z), Vector3(TownLayout.EAST_END_X + 5.0 - east0, 0.04, wb.ROAD_W), ROAD, wb)
		var x := 94.0
		while x < TownLayout.EAST_END_X:
			var on_river := x > TownLayout.RIVER_X0 - 1.0 and x < TownLayout.RIVER_X1 + 1.0
			if not on_river and absf(x - TownLayout.BENTON_X) > 9.0:
				xf.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x, 0.065, z)))
			x += 6.0
	# Benton Drive
	var len_v := TownLayout.BENTON_Z1 - TownLayout.BENTON_Z0
	wb._deco(Vector3(TownLayout.BENTON_X, 0.025, (TownLayout.BENTON_Z0 + TownLayout.BENTON_Z1) * 0.5), Vector3(wb.ROAD_W, 0.04, len_v), ROAD, wb)
	var s := TownLayout.BENTON_Z0 + 3.0
	while s < TownLayout.BENTON_Z1 - 2.0:
		var near_cross := false
		for z: float in TownLayout.EAST_ROAD_Z:
			if absf(s - z) < 9.0:
				near_cross = true
		if not near_cross:
			xf.append(Transform3D(Basis.IDENTITY, Vector3(TownLayout.BENTON_X, 0.065, s)))
		s += 6.0
	# sidewalk pads beside Benton Drive (visual; the storefronts and park sit behind them)
	for side in [-1.0, 1.0]:
		wb._deco(Vector3(TownLayout.BENTON_X + side * 7.0, 0.03, (TownLayout.BENTON_Z0 + TownLayout.BENTON_Z1) * 0.5), Vector3(4.0, 0.06, len_v), Color(0.62, 0.66, 0.72), wb)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = CharacterBuilder.box(Vector3(0.22, 0.02, 2.6))
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = wb._mat(Color(0.9, 0.75, 0.2), 0.8)
	wb.add_child(mmi)
	# road-closed barriers at the new dead ends
	for z: float in TownLayout.EAST_ROAD_Z:
		wb._barrier(TownLayout.EAST_END_X + 3.0, z, PI / 2.0) if not is_zero_approx(z) else null   # z = 0 runs on to Sky Central
	wb._barrier(TownLayout.BENTON_X, TownLayout.BENTON_Z0 - 3.0, 0.0)
	# (the south end of Benton Drive carries on as Highway 10: see SouthMetro)


# ------------------------------------------------------------------ banks
## Rails along both river banks and the extended south bank. They stop only at the bridge decks, so
## the river cannot be walked or driven into anywhere else.
static func _banks(wb: Node3D) -> void:
	var gaps: Array = []
	for bz: float in TownLayout.BRIDGE_Z:
		gaps.append([bz - TownLayout.BRIDGE_HALF_W, bz + TownLayout.BRIDGE_HALF_W])
	gaps.sort_custom(func(a, b): return a[0] < b[0])
	var spans: Array = []
	var cursor := TownLayout.Z_MIN
	for g in gaps:
		spans.append([cursor, g[0]])
		cursor = g[1]
	spans.append([cursor, TownLayout.SOUTH_RIVER_Z + 0.6])
	for bank_x: float in [TownLayout.RIVER_X0 - 0.4, TownLayout.RIVER_X1 + 0.4]:
		for sp in spans:
			_rail_z(wb, bank_x, sp[0], sp[1])
	# the old south railing (z=68.6) stops at x=95: continue it to the east bank, then a snowbank to the wall
	_rail_x(wb, 95.0, TownLayout.RIVER_X1 + 0.4, TownLayout.SOUTH_RIVER_Z + 0.6)
	var berm_x0 := TownLayout.RIVER_X1 + 0.4
	for span: Vector2 in [Vector2(berm_x0, SouthMetro.HWY_X - 7.0), Vector2(SouthMetro.HWY_X + 7.0, TownLayout.X_MAX)]:   # Highway 10 passes between
		var berm: StaticBody3D = wb._solid(Vector3((span.x + span.y) * 0.5, 0.7, TownLayout.SOUTH_RIVER_Z + 0.6), Vector3(span.y - span.x, 1.4, 1.6), Color(0.85, 0.89, 0.95), null, 1.0)
		berm.name = "SouthBerm"


static func _rail_z(wb: Node3D, x: float, z0: float, z1: float) -> void:
	if z1 - z0 < 0.2:
		return
	wb._collider(Vector3(x, RAIL_H * 0.5, (z0 + z1) * 0.5), Vector3(0.3, RAIL_H, z1 - z0))
	wb._deco(Vector3(x, RAIL_H - 0.05, (z0 + z1) * 0.5), Vector3(0.12, 0.1, z1 - z0), STEEL, wb)
	var z := z0 + 1.0
	while z < z1:
		wb._deco(Vector3(x, RAIL_H * 0.5, z), Vector3(0.12, RAIL_H, 0.12), STEEL, wb)
		z += 4.0


static func _rail_x(wb: Node3D, x0: float, x1: float, z: float) -> void:
	wb._collider(Vector3((x0 + x1) * 0.5, RAIL_H * 0.5, z), Vector3(x1 - x0, RAIL_H, 0.3))
	wb._deco(Vector3((x0 + x1) * 0.5, RAIL_H - 0.05, z), Vector3(x1 - x0, 0.1, 0.12), STEEL, wb)
	var x := x0 + 1.0
	while x < x1:
		wb._deco(Vector3(x, RAIL_H * 0.5, z), Vector3(0.12, RAIL_H, 0.12), STEEL, wb)
		x += 4.0


# ---------------------------------------------------------------- bridges
## Index 0 is the Veterans-style bridge (steel arches), 1 the north bridge (plain girders).
static func _bridge(wb: Node3D, index: int) -> void:
	var bz: float = TownLayout.BRIDGE_Z[index]
	var x0 := TownLayout.RIVER_X0 - 3.0
	var x1 := TownLayout.RIVER_X1 + 3.0
	var cx := (x0 + x1) * 0.5
	var hw := TownLayout.BRIDGE_HALF_W
	# continuous deck (flush with the road at both ends), kerbs and side rails with colliders
	wb._deco(Vector3(cx, 0.08, bz), Vector3(x1 - x0, 0.06, hw * 2.0), ROAD, wb)
	for side in [-1.0, 1.0]:
		wb._deco(Vector3(cx, 0.1, bz + side * (hw - 0.6)), Vector3(x1 - x0, 0.1, 1.0), Color(0.55, 0.57, 0.62), wb)
		_rail_x(wb, x0, x1, bz + side * (hw + 0.15))
	# dashes on the deck
	var x := x0 + 3.0
	while x < x1 - 2.0:
		wb._deco(Vector3(x, 0.115, bz), Vector3(2.6, 0.02, 0.22), Color(0.9, 0.75, 0.2), wb)
		x += 6.0
	# structure: arches for the Veterans bridge, trusses for the north bridge
	var n := 7
	for i in n:
		var px: float = lerpf(x0 + 4.0, x1 - 4.0, float(i) / float(n - 1))
		var rise: float = 5.0 * sin(PI * float(i) / float(n - 1)) if index == 0 else 3.2
		for side in [-1.0, 1.0]:
			var zz: float = bz + side * (hw + 0.15)
			wb._deco(Vector3(px, 0.6 + rise * 0.5, zz), Vector3(0.22, 1.2 + rise, 0.22), STEEL, wb)
			var lamp: MeshInstance3D = wb._deco(Vector3(px, 1.45 + rise, zz), Vector3(0.5, 0.35, 0.5), Color(1.0, 0.85, 0.55), wb, 0.3, 2.5)
			lamp.name = "BridgeLamp"
	for side in [-1.0, 1.0]:
		var zz: float = bz + side * (hw + 0.15)
		wb._deco(Vector3(cx, 1.0 + (5.0 if index == 0 else 3.2) * 0.8, zz), Vector3(x1 - x0 - 6.0, 0.25, 0.25), STEEL, wb)
	# a few real lights so the crossing reads at night
	for k in [0.25, 0.75]:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.82, 0.55)
		o.light_energy = 1.1
		o.omni_range = 18.0
		o.position = Vector3(lerpf(x0, x1, k), 5.5, bz)
		wb.add_child(o)
	SignFit.back(wb._label(wb, TownLayout.BRIDGE_NAMES[index], Vector3(cx, 2.6 + (5.0 if index == 0 else 3.2), bz - hw - 0.2), 0.9, Color(1, 0.9, 0.55), PI), Color(0.05, 0.3, 0.18))
	SignFit.back(wb._label(wb, TownLayout.BRIDGE_NAMES[index], Vector3(cx, 2.6 + (5.0 if index == 0 else 3.2), bz + hw + 0.2), 0.9, Color(1, 0.9, 0.55), 0.0), Color(0.05, 0.3, 0.18))


static func _road_signs(wb: Node3D) -> void:
	# approach signs: readable from the road, on pads beyond the kerb
	var signs := [
		[Vector3(88.0, 0.0, 7.5), "VETERANS BRIDGE\nSAUK RAPIDS  >", -PI / 2.0],
		[Vector3(88.0, 0.0, -52.5), "NORTH BRIDGE\nSAUK RAPIDS  >", -PI / 2.0],
		[Vector3(158.5, 0.0, 7.5), "<  ST. CLOUD", PI / 2.0],
		[Vector3(158.5, 0.0, -52.5), "<  ST. CLOUD", PI / 2.0],
		[Vector3(TownLayout.BENTON_X - 7.5, 0.0, 6.5), "BENTON DRIVE\nThe Clearing  ^", 0.0],
	]
	for s in signs:
		var p: Vector3 = s[0]
		wb._solid(Vector3(p.x, 1.3, p.z), Vector3(0.2, 2.6, 0.2), Color(0.3, 0.3, 0.34))
		var board: MeshInstance3D = wb._deco(Vector3(p.x, 2.6, p.z), Vector3(3.6, 1.1, 0.15), Color(0.05, 0.3, 0.18), wb)
		board.rotation.y = s[2]
		wb._label(wb, s[1], Vector3(p.x, 2.6, p.z) + Vector3(0, 0, 0), 0.34, Color(1, 1, 1), s[2])
