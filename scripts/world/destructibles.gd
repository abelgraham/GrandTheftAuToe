class_name Destructibles
extends Node3D
## Breakable roadside props (mailboxes, cans, hydrants, meters, signs, cones, news boxes, snowmen, fence
## sections, bus benches). Visual only: NO colliders, so the server footprint export is unaffected. Placement is
## seeded from the finished world, so everyone with the same world sees the same props. Breaking is local
## (not synchronised between online players). Cars break them; in the story game punches and shots do too.

const TYPES := ["mailbox", "trash", "hydrant", "meter", "sign", "cone", "newsbox", "snowman", "fence", "bench"]
const RADIUS := {"mailbox": 0.35, "trash": 0.4, "hydrant": 0.3, "meter": 0.2, "sign": 0.2, "cone": 0.25,
	"newsbox": 0.35, "snowman": 0.45, "fence": 1.1, "bench": 0.9}
const BITS := {"mailbox": Color(0.1, 0.25, 0.65), "trash": Color(0.3, 0.45, 0.35), "hydrant": Color(0.85, 0.15, 0.1),
	"meter": Color(0.4, 0.42, 0.48), "sign": Color(0.75, 0.77, 0.8), "cone": Color(1.0, 0.42, 0.05),
	"newsbox": Color(0.9, 0.7, 0.1), "snowman": Color(0.94, 0.97, 1.0), "fence": Color(0.55, 0.36, 0.2), "bench": Color(0.45, 0.28, 0.16)}
const BREAK_SPEED := 3.0
const MAX_DEBRIS := 24
const MAX_SPRAYS := 3
const RESPAWN_S := 180.0
const CHUNK := 120.0
const CELL := 8.0
## [along_x, fixed coordinate, from, to] road centre lines (all 10 m wide).
const ROADS := [
	[true, -60.0, -90.0, 90.0], [true, 0.0, -90.0, 90.0], [true, 60.0, -90.0, 90.0],
	[false, -60.0, -90.0, 65.0], [false, 0.0, -90.0, 65.0], [false, 60.0, -90.0, 65.0],
	[true, 0.0, 90.0, 235.0], [true, -60.0, 90.0, 235.0], [false, 186.0, -92.0, 62.0],
	[true, 0.0, -325.0, -90.0], [false, -320.0, 0.0, 24.0], [true, 24.0, -520.0, -315.0], [false, -440.0, -50.0, 58.0],
]
## [along_x, road coordinate, from, to, sidewalk offset, step, types to draw from]
const TOWN := ["meter", "meter", "trash", "hydrant", "newsbox", "sign", "mailbox", "bench", "cone"]
const HOMES := ["mailbox", "trash", "snowman", "fence", "fence", "hydrant", "sign", "cone"]
const LANES := [
	[true, -60.0, -84.0, 84.0, 5.8, 9.0, HOMES], [true, 0.0, -84.0, 84.0, 5.8, 7.0, TOWN], [true, 60.0, -84.0, 84.0, 5.8, 10.0, HOMES],
	[false, -60.0, -84.0, 56.0, 5.8, 9.0, HOMES], [false, 0.0, -84.0, 56.0, 5.8, 7.0, TOWN], [false, 60.0, -84.0, 56.0, 5.8, 9.0, TOWN],
	[true, 0.0, 158.0, 226.0, 5.9, 8.0, TOWN], [true, -60.0, 158.0, 226.0, 5.9, 8.0, HOMES], [false, 186.0, -86.0, 56.0, 6.0, 8.0, TOWN],
	[true, 0.0, -166.0, -94.0, 6.2, 9.0, TOWN], [true, 24.0, -512.0, -384.0, 6.0, 7.0, TOWN], [false, -440.0, -46.0, 54.0, 6.0, 8.0, HOMES],
]
## story-game car spawns and other spots that must stay clear (xz)
const KEEP_CLEAR := [Vector2(-42, -3), Vector2(18, 3), Vector2(-8, 3), Vector2(-3, -30), Vector2(3, 25), Vector2(57, -40)]

var props: Array[Dictionary] = []   # {type, pos, yaw, chunk: MultiMeshInstance3D, i, down, t}
var debris: Array[Dictionary] = []  # {node, t}
var sprays: Array[Dictionary] = []  # {node, t}
var _grid := {}                     # Vector2i -> Array of prop indices
var _down: Array[int] = []
var _meshes := {}
var _rng := RandomNumberGenerator.new()
var _punch_was := 0.0
var _ammo_was := 0


static func build(wb: Node3D) -> void:
	var d := Destructibles.new()
	d.name = "Destructibles"
	d._place(wb)
	wb.add_child(d)


# ------------------------------------------------------------------ placement
## Transform of `n` in world-builder space (works whether or not the tree is live yet).
static func _rel(n: Node3D, wb: Node) -> Transform3D:
	var x := n.transform
	var p := n.get_parent()
	while p != null and p != wb:
		if p is Node3D:
			x = (p as Node3D).transform * x
		p = p.get_parent()
	return x


## Ground-level footprints of everything already built (colliders and meshes), plus doorways.
func _obstacles(wb: Node3D) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for n in wb.find_children("*", "Node3D", true, false):
		var box: AABB
		if n is CollisionShape3D and (n as CollisionShape3D).shape != null:
			var shape := (n as CollisionShape3D).shape
			var local := AABB(-(shape as BoxShape3D).size * 0.5, (shape as BoxShape3D).size) if shape is BoxShape3D \
				else shape.get_debug_mesh().get_aabb()   # building a debug mesh per box cost most of a second
			box = _rel(n, wb) * local
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			box = _rel(n, wb) * (n as MeshInstance3D).get_aabb()
			if box.size.x > 14.0 or box.size.z > 14.0:
				continue   # merged dressing batches and ground slabs: their bounds say nothing about what is where
		else:
			continue
		if box.end.y < 0.25 or box.position.y > 1.8 or box.size.x > 60.0 or box.size.z > 60.0:
			continue
		out.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	var doors: Array[Vector3] = []
	for b: Array in wb.get("env_buildings"):   # [ground centre, size, front normal, sign]
		var nrm: Vector3 = b[2]
		var size: Vector3 = b[1]
		doors.append((b[0] as Vector3) + nrm * (absf(nrm.z) * size.z + absf(nrm.x) * size.x) * 0.5)
	var inter: Variant = wb.get("interiors")
	if inter != null:
		for s: Dictionary in inter.sites:
			doors.append(inter.door_point(s, 0.0))
	for p: Vector3 in [Vector3(-34, 0, 34.6), Vector3(-13, 0, 15.6), Vector3(-14, 0, -26.6)]:   # shop doors
		doors.append(p)
	for p in [GameConfig.loc("start"), GameConfig.loc("station_door"), GameConfig.loc("pawn_door"), GameConfig.loc("johnny_door"),
			GameConfig.loc("aaron_home"), GameConfig.loc("safehouse"), GameConfig.loc("cold_vendor"), GameConfig.loc("doris"),
			TownLayout.STONEYS_DOOR, TownLayout.ROCKVILLE_COOP_DOOR, TownLayout.BUS_STOP]:
		doors.append(p)
	for p: Vector3 in doors:
		out.append(Rect2(p.x - 2.2, p.z - 2.2, 4.4, 4.4))
	for p: Vector2 in KEEP_CLEAR:
		out.append(Rect2(p.x - 3.5, p.y - 3.5, 7.0, 7.0))
	return out


static func road_distance(p: Vector3) -> float:
	var best := INF
	for r: Array in ROADS:
		var a: float = p.x if r[0] else p.z
		var c: float = p.z if r[0] else p.x
		var da := maxf(maxf(float(r[2]) - a, a - float(r[3])), 0.0)
		best = minf(best, Vector2(da, c - float(r[1])).length())
	return best


func _place(wb: Node3D) -> void:
	_rng.seed = 62041
	var blocked := _obstacles(wb)
	for lane: Array in LANES:
		for side in [-1.0, 1.0]:
			var a: float = lane[2]
			while a < float(lane[3]):
				var at := a + _rng.randf_range(-1.5, 1.5)
				var kind: String = (lane[6] as Array)[_rng.randi() % (lane[6] as Array).size()]
				var skip := _rng.randf() < 0.3
				a += float(lane[5])
				if skip:
					continue
				var c: float = float(lane[1]) + side * float(lane[4])
				var pos := Vector3(at, 0.07, c) if lane[0] else Vector3(c, 0.07, at)
				# the model faces +Z: turn it toward the road
				var yaw: float = (0.0 if side < 0.0 else PI) if lane[0] else (PI / 2.0 if side < 0.0 else -PI / 2.0)
				var r: float = RADIUS[kind]
				if road_distance(pos) < 5.5 or TownLayout.in_water(pos) or (pos.x > TownLayout.RIVER_X0 - 3.0 and pos.x < TownLayout.RIVER_X1 + 3.0):
					continue
				var foot := Rect2(pos.x - r, pos.z - r, r * 2.0, r * 2.0)
				if kind == "fence" or kind == "bench":   # long thin ones: footprint follows the road
					foot = Rect2(pos.x - r, pos.z - 0.35, r * 2.0, 0.7) if lane[0] else Rect2(pos.x - 0.35, pos.z - r, 0.7, r * 2.0)
				var test := foot.grow(0.45)
				var hit := -1
				for i in blocked.size():   # first hit is enough (a filter() lambda here ran millions of times)
					if blocked[i].intersects(test):
						hit = i
						break
				if hit >= 0:
					if OS.has_environment("PROPDBG"):
						print(kind, " ", pos, " blocked by ", blocked[hit])
					continue
				blocked.append(foot.grow(0.6))
				props.append({"type": kind, "pos": pos, "yaw": yaw, "down": false, "t": 0.0})
	_batches()


func _batches() -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.6
	var groups := {}
	for k in props.size():
		var p: Vector3 = props[k]["pos"]
		var key := "%s|%d|%d" % [props[k]["type"], floori(p.x / CHUNK), floori(p.z / CHUNK)]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(k)
		var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		if not _grid.has(cell):
			_grid[cell] = []
		_grid[cell].append(k)
	for key: String in groups:
		var kind := key.get_slice("|", 0)
		if not _meshes.has(kind):
			_meshes[kind] = _model(kind)
			(_meshes[kind] as ArrayMesh).surface_set_material(0, mat)
		var ids: Array = groups[key]
		var mid := Vector3.ZERO
		for k: int in ids:
			mid += props[k]["pos"] / ids.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _meshes[kind]
		mm.instance_count = ids.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Props_" + key.replace("|", "_")
		mmi.position = mid
		mmi.multimesh = mm
		mmi.visibility_range_end = 170.0
		for i in ids.size():
			var e: Dictionary = props[ids[i]]
			e["chunk"] = mmi
			e["i"] = i
			mm.set_instance_transform(i, _home(e, mid))
		add_child(mmi)


func _home(e: Dictionary, origin: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(e["yaw"])), (e["pos"] as Vector3) - origin)


# ------------------------------------------------------------------ models (one vertex-coloured surface each, +Z = front)
static func _part(st: SurfaceTool, m: PrimitiveMesh, at: Vector3, col: Color, rot := Vector3.ZERO, sc := Vector3.ONE) -> void:
	var a := m.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var basis := Basis.from_euler(rot) * Basis.from_scale(sc)
	var nb := basis.inverse().transposed()
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.set_color(col)
		st.set_normal((nb * n[i]).normalized())
		st.add_vertex(at + basis * v[i])


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


static func _cyl(top: float, bottom: float, h: float, seg := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 0
	return c


static func _ball(r: float, hemi := false) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r if hemi else r * 2.0
	s.is_hemisphere = hemi
	s.radial_segments = 10
	s.rings = 4 if hemi else 6
	return s


static func _model(kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color(0.4, 0.42, 0.48)
	var dark := Color(0.16, 0.17, 0.2)
	var snow := Color(0.94, 0.97, 1.0)
	var wood := Color(0.55, 0.36, 0.2)
	var lie := Vector3(PI / 2.0, 0, 0)
	match kind:
		"mailbox":   # blue collection box with a domed lid
			var blue := Color(0.1, 0.25, 0.65)
			for x in [-0.22, 0.22]:
				for z in [-0.18, 0.18]:
					_part(st, _box(0.07, 0.3, 0.07), Vector3(x, 0.15, z), dark)
			_part(st, _box(0.6, 0.7, 0.5), Vector3(0, 0.65, 0), blue)
			_part(st, _cyl(0.25, 0.25, 0.6, 14), Vector3(0, 1.0, 0), blue, Vector3(0, 0, PI / 2.0))
			_part(st, _box(0.4, 0.06, 0.04), Vector3(0, 1.08, 0.25), dark)
			_part(st, _box(0.4, 0.16, 0.02), Vector3(0, 0.7, 0.26), snow)
		"trash":
			var green := Color(0.22, 0.42, 0.3)
			_part(st, _cyl(0.32, 0.27, 0.85, 12), Vector3(0, 0.43, 0), green)
			for y in [0.2, 0.68]:
				_part(st, _cyl(0.33, 0.33, 0.05, 12), Vector3(0, y, 0), steel)
			_part(st, _ball(0.35, true), Vector3(0, 0.86, 0), dark, Vector3.ZERO, Vector3(1, 0.5, 1))
			_part(st, _ball(0.06), Vector3(0, 1.05, 0), steel)
		"hydrant":
			var red := Color(0.85, 0.15, 0.1)
			var yellow := Color(0.95, 0.75, 0.1)
			_part(st, _cyl(0.22, 0.22, 0.08), Vector3(0, 0.04, 0), red)
			_part(st, _cyl(0.15, 0.17, 0.55), Vector3(0, 0.35, 0), red)
			_part(st, _cyl(0.2, 0.2, 0.07), Vector3(0, 0.62, 0), red)
			_part(st, _ball(0.17, true), Vector3(0, 0.65, 0), yellow)
			_part(st, _cyl(0.04, 0.05, 0.1, 6), Vector3(0, 0.84, 0), red)
			_part(st, _cyl(0.08, 0.08, 0.46, 8), Vector3(0, 0.42, 0), yellow, Vector3(0, 0, PI / 2.0))
			_part(st, _cyl(0.1, 0.1, 0.14, 8), Vector3(0, 0.38, 0.16), yellow, lie)
		"meter":
			_part(st, _cyl(0.04, 0.05, 1.05, 8), Vector3(0, 0.52, 0), steel)
			_part(st, _box(0.24, 0.22, 0.14), Vector3(0, 1.15, 0), dark)
			_part(st, _cyl(0.12, 0.12, 0.14, 12), Vector3(0, 1.26, 0), dark, lie)
			_part(st, _cyl(0.08, 0.08, 0.02, 12), Vector3(0, 1.26, 0.075), snow, lie)
			_part(st, _box(0.02, 0.07, 0.02), Vector3(0.02, 1.27, 0.09), Color(0.85, 0.1, 0.1))
		"sign":   # speed limit style: red-ringed round plate on a post
			_part(st, _cyl(0.035, 0.035, 2.1, 6), Vector3(0, 1.05, 0), steel)
			_part(st, _cyl(0.36, 0.36, 0.04, 16), Vector3(0, 2.2, 0), Color(0.8, 0.1, 0.08), lie)
			_part(st, _cyl(0.28, 0.28, 0.06, 16), Vector3(0, 2.2, 0), snow, lie)
			for x in [-0.09, 0.09]:
				_part(st, _box(0.1, 0.24, 0.02), Vector3(x, 2.2, 0.035), dark)
		"cone":
			var orange := Color(1.0, 0.42, 0.05)
			_part(st, _box(0.44, 0.05, 0.44), Vector3(0, 0.025, 0), dark)
			_part(st, _cyl(0.035, 0.17, 0.7, 12), Vector3(0, 0.4, 0), orange)
			_part(st, _cyl(0.085, 0.115, 0.15, 12), Vector3(0, 0.43, 0), snow)
		"newsbox":
			var gold := Color(0.92, 0.7, 0.08)
			_part(st, _box(0.1, 0.35, 0.1), Vector3(0, 0.17, 0), dark)
			_part(st, _box(0.52, 0.72, 0.42), Vector3(0, 0.7, 0), gold)
			_part(st, _cyl(0.21, 0.21, 0.52, 12), Vector3(0, 1.04, 0), gold, Vector3(0, 0, PI / 2.0), Vector3(0.45, 1, 1))
			_part(st, _box(0.38, 0.3, 0.02), Vector3(0, 0.82, 0.215), snow)
			_part(st, _box(0.32, 0.05, 0.02), Vector3(0, 0.9, 0.23), dark)
			_part(st, _box(0.3, 0.04, 0.05), Vector3(0, 0.6, 0.23), steel)
		"snowman":
			_part(st, _ball(0.42), Vector3(0, 0.34, 0), snow)
			_part(st, _ball(0.3), Vector3(0, 0.89, 0), snow)
			_part(st, _ball(0.21), Vector3(0, 1.3, 0), snow)
			_part(st, _cyl(0.24, 0.24, 0.07), Vector3(0, 1.12, 0), Color(0.8, 0.1, 0.15))
			_part(st, _cyl(0.0, 0.045, 0.22, 6), Vector3(0, 1.29, 0.3), Color(1.0, 0.45, 0.05), lie)
			for x in [-0.07, 0.07]:
				_part(st, _ball(0.028), Vector3(x, 1.36, 0.19), dark)
			for y in [0.82, 0.98]:
				_part(st, _ball(0.03), Vector3(0, y, 0.29), dark)
			_part(st, _cyl(0.22, 0.22, 0.03), Vector3(0, 1.46, 0), dark)
			_part(st, _cyl(0.14, 0.14, 0.2), Vector3(0, 1.56, 0), dark)
			for s in [-1.0, 1.0]:
				_part(st, _cyl(0.015, 0.025, 0.55, 5), Vector3(s * 0.5, 1.02, 0), wood, Vector3(0, 0, -s * 1.1))
		"fence":   # 2.2 m picket section with snow on the pickets
			for y in [0.3, 0.68]:
				_part(st, _box(2.2, 0.09, 0.05), Vector3(0, y, -0.04), wood)
			for i in 9:
				var x := -1.0 + i * 0.25
				_part(st, _box(0.12, 0.86, 0.04), Vector3(x, 0.45, 0), wood.lightened(0.08 * (i % 2)))
				_part(st, _ball(0.08, true), Vector3(x, 0.88, 0), snow, Vector3.ZERO, Vector3(1, 0.8, 0.6))
		"bench":
			for x in [-0.75, 0.75]:
				_part(st, _box(0.08, 0.45, 0.45), Vector3(x, 0.22, 0), dark)
				_part(st, _box(0.08, 0.55, 0.06), Vector3(x, 0.68, -0.2), dark)
			for z in [-0.13, 0.03, 0.19]:
				_part(st, _box(1.8, 0.06, 0.13), Vector3(0, 0.47, z), wood)
			_part(st, _box(1.8, 0.34, 0.06), Vector3(0, 0.79, -0.17), Color(0.12, 0.35, 0.3))
			_part(st, _box(1.0, 0.08, 0.02), Vector3(0, 0.82, -0.135), snow)
	return st.commit()


# ------------------------------------------------------------------ hits
func _physics_process(delta: float) -> void:
	var host := get_parent().get_parent() if get_parent() != null else null
	for group in ["vehicles", "police_cars"]:
		for n in get_tree().get_nodes_in_group(group):
			var car := n as Node3D
			if car != null and car.get("speed") != null:
				hit_by_car(car, float(car.get("speed")), host)
	if host != null and host.get("cars") is Dictionary:   # online cars are plain nodes with a "speed" meta
		for car: Node3D in (host.get("cars") as Dictionary).values():
			hit_by_car(car, float(car.get_meta("speed", 0.0)), host)
	_attacks()
	_age(delta)


func _near(p: Vector3, reach: float) -> Array[int]:
	var out: Array[int] = []
	for x in range(floori((p.x - reach) / CELL), floori((p.x + reach) / CELL) + 1):
		for z in range(floori((p.z - reach) / CELL), floori((p.z + reach) / CELL) + 1):
			for k: int in _grid.get(Vector2i(x, z), []):
				if not props[k]["down"]:
					out.append(k)
	return out


func hit_by_car(car: Node3D, speed: float, host: Node = null) -> void:
	if absf(speed) < BREAK_SPEED or not car.is_inside_tree():
		return
	var xf := car.global_transform
	for k in _near(xf.origin, 4.5):
		var e: Dictionary = props[k]
		var local := xf.affine_inverse() * (e["pos"] as Vector3)
		var r: float = minf(float(RADIUS[e["type"]]), 0.8)
		if absf(local.x) > 1.05 + r or absf(local.z) > 2.4 + r or absf(local.y) > 2.0:
			continue
		var vel := -xf.basis.z * speed
		smash(k, vel)
		if car.is_in_group("vehicles") or car.is_in_group("police_cars"):
			car.set("speed", float(car.get("speed")) * (0.8 if e["type"] in ["hydrant", "mailbox", "bench"] else 0.93))
			if car.get("player_driven") == true and host != null and host.get("cam_rig") != null:
				host.get("cam_rig").add_kick(0.012, 0.07)


## Aaron's punches and shots (story game). Reads the player's swing timer; no changes to the player.
func _attacks() -> void:
	var pl: Node = get_tree().get_first_node_in_group("player")
	if pl == null:
		return
	var swing: float = pl._punch_t
	var fired := swing > _punch_was + 0.01
	_punch_was = swing
	var gun := Weapons.is_gun(pl.weapon_id)
	var ammo: int = int(pl.call("ammo_of", pl.weapon_id)) if gun else 0
	var spent := ammo < _ammo_was
	_ammo_was = ammo
	if not fired or pl.in_vehicle != null or (gun and not spent):
		return
	var def: Dictionary = Weapons.DEFS[pl.weapon_id]
	var from: Vector3 = pl.global_position
	var dir: Vector3 = pl.call("facing_forward")
	var reach := float(def["range"])
	if gun:
		var aim: Vector3 = pl.call("_aim_info", reach)["point"]
		reach = minf(Vector2(aim.x - from.x, aim.z - from.z).length() + 0.6, reach)
		dir = Vector3(aim.x - from.x, 0, aim.z - from.z).normalized()
	var best := -1
	var best_d := INF
	for k in (_near(from, reach + 1.0) if not gun else range(props.size())):
		var e: Dictionary = props[k]
		if e["down"]:
			continue
		var to: Vector3 = (e["pos"] as Vector3) - from
		to.y = 0.0
		var along := to.dot(dir)
		var r: float = RADIUS[e["type"]]
		if along < 0.0 or along > reach + r or (to - dir * along).length() > r + (0.1 if gun else 0.45):
			continue
		if along < best_d:
			best = k
			best_d = along
	if best >= 0:
		smash(best, dir * (14.0 if gun else 5.0))


func smash(k: int, vel: Vector3) -> void:
	var e: Dictionary = props[k]
	if e["down"]:
		return
	e["down"] = true
	e["t"] = 0.0
	_down.append(k)
	var mmi: MultiMeshInstance3D = e["chunk"]
	mmi.multimesh.set_instance_transform(e["i"], Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -50, 0)))
	var kind: String = e["type"]
	var pos: Vector3 = e["pos"]
	var push := vel.limit_length(16.0) * 0.6 + Vector3(0, 3.5, 0)
	_piece(pos, float(e["yaw"]), _meshes[kind], null, Vector3(0.5, 0.6, 0.5), push)
	for i in 3:
		var chunk := _box(_rng.randf_range(0.08, 0.2), _rng.randf_range(0.06, 0.14), _rng.randf_range(0.1, 0.3))
		var m := StandardMaterial3D.new()
		m.albedo_color = BITS[kind]
		_piece(pos + Vector3(0, 0.6, 0), _rng.randf() * TAU, chunk, m, chunk.size,
			push * 0.7 + Vector3(_rng.randf_range(-3, 3), _rng.randf_range(0, 2), _rng.randf_range(-3, 3)))
	_noise(pos, kind)
	if kind == "hydrant":
		_spray(pos)


func _piece(pos: Vector3, yaw: float, mesh: Mesh, mat: Material, size: Vector3, vel: Vector3) -> void:
	while debris.size() >= MAX_DEBRIS:
		(debris.pop_front()["node"] as Node).queue_free()
	var body := RigidBody3D.new()
	body.collision_layer = 0   # nothing ever bumps into debris
	body.collision_mask = 1
	body.mass = 2.0
	body.position = pos + Vector3(0, 0.1, 0)
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	body.linear_velocity = vel
	body.angular_velocity = Vector3(_rng.randf_range(-7, 7), _rng.randf_range(-4, 4), _rng.randf_range(-7, 7))
	add_child(body)
	debris.append({"node": body, "t": 0.0})


func _spray(pos: Vector3) -> void:
	while sprays.size() >= MAX_SPRAYS:
		(sprays.pop_front()["node"] as Node).queue_free()
	var p := CPUParticles3D.new()
	p.position = pos + Vector3(0, 0.2, 0)
	p.amount = 90
	p.lifetime = 1.1
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0, -11.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var drop := _ball(0.07)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.82, 1.0, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = m
	p.mesh = drop
	add_child(p)
	sprays.append({"node": p, "t": 0.0})


func _noise(pos: Vector3, kind: String) -> void:
	var a := AudioStreamPlayer3D.new()
	if kind in ["snowman", "cone", "fence", "bench", "trash"]:
		a.stream = AudioGen._burst("prop_crunch", 0.4, 0.3, 9.0, 90.0, 0.35, 1.2, 0.9)
	else:
		a.stream = AudioGen._burst("prop_clang", 0.6, 0.6, 7.0, 640.0, 0.6, 0.5)
	a.position = pos
	a.volume_db = -4.0
	a.max_distance = 60.0
	a.pitch_scale = _rng.randf_range(0.85, 1.15)
	a.finished.connect(a.queue_free)
	add_child(a)
	a.play()


func _age(delta: float) -> void:
	for i in range(debris.size() - 1, -1, -1):
		var d: Dictionary = debris[i]
		d["t"] += delta
		if d["t"] > 3.5 or (d["node"] as Node3D).position.y < -3.0:
			(d["node"] as Node).queue_free()
			debris.remove_at(i)
	for i in range(sprays.size() - 1, -1, -1):
		var s: Dictionary = sprays[i]
		s["t"] += delta
		if s["t"] > 6.0:
			(s["node"] as CPUParticles3D).emitting = false
		if s["t"] > 7.5:
			(s["node"] as Node).queue_free()
			sprays.remove_at(i)
	var cam := get_viewport().get_camera_3d()
	for i in range(_down.size() - 1, -1, -1):
		var e: Dictionary = props[_down[i]]
		e["t"] += delta
		if e["t"] < RESPAWN_S:
			continue
		var p: Vector3 = e["pos"]
		if cam != null and cam.global_position.distance_to(p) < 45.0:
			continue   # never pop back in while someone is looking from close by
		var mmi: MultiMeshInstance3D = e["chunk"]
		mmi.multimesh.set_instance_transform(e["i"], _home(e, mmi.position))
		e["down"] = false
		_down.remove_at(i)
