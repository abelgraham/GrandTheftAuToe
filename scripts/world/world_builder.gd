class_name WorldBuilder
extends Node3D
## Builds the compact fictional St. Cloud district procedurally:
## snowy roads, blocks, brick buildings, props, river, boundaries, road graph, navmesh.

const X_LINES := [-60.0, 0.0, 60.0]
const Z_LINES := [-60.0, 0.0, 60.0]
const ROAD_W := 10.0
const Z_NORTH := -90.0
const Z_SOUTH := 65.0
const X_EDGE := 90.0

var graph := RoadGraph.new()
var statics: NavigationRegion3D
var nav_map: RID
var sun: DirectionalLight3D

var _mats := {}
var _lit: Array[Transform3D] = []
var _unlit: Array[Transform3D] = []
var _sills: Array[Transform3D] = []
var _wframe := {"head": [], "mull_v": [], "mull_h": [], "jamb": []}   # window frame parts, one MultiMesh each
var _rng := RandomNumberGenerator.new()
static var story_bank := false   # story game only: the credit union is a hollow walk-in (online/server keep the solid box)
var _extra_nodes := {}  # named nodes game code wants (envelope crate etc.)
static var story_interiors := false   # story game only: every building is walk-in (see Interiors)
var interiors: Interiors
var env_buildings := []   # [ground centre, size, front normal, sign] for Dressing
var env_houses := []      # [pos, yaw, garage side] for Dressing


func build(with_navigation := true) -> void:
	_rng.seed = 1450
	statics = NavigationRegion3D.new()
	statics.name = "Statics"
	add_child(statics)
	if story_interiors:
		interiors = Interiors.new()
		interiors.name = "Interiors"
		interiors.statics = statics
		add_child(interiors)
	_environment()
	_ground_and_roads()
	_blocks()
	_buildings()
	if story_interiors:   # before Dressing and the nav bake, so both see Aaron's walls
		var home: WalkInBuilding = load("res://scripts/world/aaron_home.gd").build_shell(self)
		_extra_nodes["aaron_home"] = home
		preload("res://scripts/world/home_exterior.gd").dress(home)
	_props()
	MapDetail.build(self)
	_river()
	TownRoads.build(self)
	RockvilleRoads.build(self)
	TownLandmarks.build(self)
	RockvilleTown.build(self)
	_boundaries()
	_flush_windows()
	StreetDecals.build(self)
	_flush_sills()
	_flush_frames()
	ZFix.apply(self)
	Dressing.build(self)
	graph.build(X_LINES, Z_LINES, -X_EDGE + 5.0, X_EDGE - 5.0, Z_NORTH + 5.0, Z_SOUTH)
	TownRoads.extend_graph(graph)
	RockvilleRoads.extend_graph(graph)
	SouthMetro.extend_graph(graph)
	if with_navigation:
		_bake_nav()
	Destructibles.build(self)   # breakable roadside props (no colliders); before StaticMerge so it sees meshes
	SignFit.apply(self)   # sign text fits its board; before StaticMerge (needs the BoxMesh boards)
	StaticMerge.apply(self)   # draw-call batching; remove this line to disable
	SouthMetro.build(self)   # after the bake and the merge: distant, self-batched, outside the navmesh


func get_extra(key: String) -> Node:
	return _extra_nodes.get(key)


# ------------------------------------------------------------------ helpers
## Ground colours the town code already uses get a baked, world-tiled texture (shared material, no extra draws).
func _textured_for(c: Color, rough: float) -> StandardMaterial3D:
	var h := c.to_html(false)
	match h:
		"2b303b":   # road asphalt
			return TextureKit.world("asphalt", Color(0.5, 0.54, 0.66), 5.0, 0.95)
		"9ea8b8", "99a3b3":   # kerb / sidewalk slabs (0.62,0.66,0.72) and (0.6,0.64,0.7)
			return TextureKit.world("sidewalk", Color(0.9, 0.95, 1.0), 4.0, 0.95)
		"e6edfa", "e0e8f5", "edf5ff", "ebf2ff":
			return TextureKit.world("snow", Color(1.0, 1.0, 1.0), 6.0, 0.95)
	return null


func _mat(c: Color, rough := 0.9, emissive := 0.0) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [c.to_html(true), rough, emissive]
	if _mats.has(key):
		return _mats[key]
	if emissive <= 0.0:
		var tm := _textured_for(c, rough)
		if tm != null:
			_mats[key] = tm
			return tm
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emissive > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emissive
	_mats[key] = m
	return m


func _solid(center: Vector3, size: Vector3, color: Color, parent: Node = null, rough := 0.9) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	(parent if parent else statics).add_child(body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	CharacterBuilder.mesh(body, CharacterBuilder.box(size), Vector3.ZERO, _mat(color, rough))
	return body


func _collider(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	statics.add_child(body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	return body


func _deco(center: Vector3, size: Vector3, color: Color, parent: Node3D = null, rough := 0.9, emissive := 0.0) -> MeshInstance3D:
	return CharacterBuilder.mesh(parent if parent else self, CharacterBuilder.box(size), center, _mat(color, rough, emissive))


func _label(parent: Node3D, text: String, pos: Vector3, size: float, color := Color(0.95, 0.95, 0.9), yaw := 0.0) -> Label3D:
	var l := CharacterBuilder.label(parent, text, pos, size, color)
	l.rotation.y = yaw
	return l


# -------------------------------------------------------------- environment
func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = SkyDome.make_sky()   # graded winter sky shader (see sky_dome.gd)
	add_child(SkyDome.new())       # tree-line silhouette ring
	# Late winter afternoon: a low amber sun against cool blue fill, so snow shadows go blue and lit windows read warm.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.64, 0.90)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.60, 0.62, 0.78)
	env.fog_density = 0.0055
	env.fog_sky_affect = 0.12   # keep the graded sky; fog only softens the distance
	env.fog_sun_scatter = 0.18
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	RetroLook.apply(we, get_viewport())
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.72, 0.46)
	sun.light_energy = 1.35
	sun.rotation_degrees = Vector3(-32, -62, 0)   # low-ish west-southwest sun (any lower draws many more shadow casters)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55.0
	# two splits instead of four: each caster is drawn once per split, so this saves ~1000 draw calls downtown
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.22
	sun.shadow_blur = 1.6
	sun.shadow_opacity = 0.75
	add_child(sun)


func _ground_and_roads() -> void:
	var gx0 := TownLayout.X_MIN - 8.0   # one continuous slab: no terrain gaps from Rockville to the east bank
	var gx1 := TownLayout.X_MAX + 8.0
	_solid(Vector3((gx0 + gx1) * 0.5, -0.5, 0), Vector3(gx1 - gx0, 1, 260), Color(0.9, 0.93, 0.98), null, 1.0)
	var road := Color(0.17, 0.19, 0.23)
	var len_v := Z_SOUTH - Z_NORTH
	for x: float in X_LINES:
		_deco(Vector3(x, 0.02, (Z_NORTH + Z_SOUTH) * 0.5), Vector3(ROAD_W, 0.04, len_v), road)
	for z: float in Z_LINES:
		_deco(Vector3(0, 0.025, z), Vector3(X_EDGE * 2.0, 0.04, ROAD_W), road)
	# lane dashes via MultiMesh
	var xf: Array[Transform3D] = []
	var s := Z_NORTH + 3.0
	while s < Z_SOUTH - 2.0:
		if not _near(s, Z_LINES, 8.0):
			for x: float in X_LINES:
				xf.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.06, s)))
		s += 6.0
	s = -X_EDGE + 3.0
	while s < X_EDGE - 2.0:
		if not _near(s, X_LINES, 8.0):
			for z: float in Z_LINES:
				xf.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(s, 0.065, z)))
		s += 6.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = CharacterBuilder.box(Vector3(0.22, 0.02, 2.6))
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat(Color(0.9, 0.75, 0.2), 0.8)
	add_child(mmi)


func _near(v: float, lines: Array, d: float) -> bool:
	for l: float in lines:
		if absf(v - l) < d:
			return true
	return false


func _blocks() -> void:
	var xs := [-80.0, -30.0, 30.0, 80.0]
	var ws := [30.0, 50.0, 50.0, 30.0]
	var zs := [-80.0, -30.0, 30.0]
	var ds := [30.0, 50.0, 50.0]
	for i in xs.size():
		for j in zs.size():
			var c := Vector3(xs[i], 0.04, zs[j])
			_deco(c, Vector3(ws[i], 0.08, ds[j]), Color(0.6, 0.64, 0.7))
			_deco(c + Vector3(0, 0.03, 0), Vector3(ws[i] - 8.0, 0.08, ds[j] - 8.0), Color(0.92, 0.95, 1.0))
	# river bank walk
	_deco(Vector3(0, 0.04, 66.5), Vector3(190, 0.08, 4.0), Color(0.6, 0.64, 0.7))


# ---------------------------------------------------------------- buildings
func _buildings() -> void:
	var brick := Color(0.45, 0.2, 0.17)
	# Block A: radio station, bank, diner
	var station := _building(-30, -14, 24, 12, 10, brick, "WHMH-FM 101.7\nROCKIN' 101", "s")
	var mast := CharacterBuilder.cyl(0.12, 0.2, 24.0, 6)
	CharacterBuilder.mesh(station, mast, Vector3(-9, 18, 0), _mat(Color(0.6, 0.6, 0.65), 0.4))
	CharacterBuilder.mesh(station, CharacterBuilder.sphere(0.3), Vector3(-9, 30.2, 0), _mat(Color(1, 0.1, 0.1), 0.3, 3.0))
	if story_bank:
		_story_bank()
	else:
		_building(-45, -41, 20, 9, 22, Color(0.55, 0.45, 0.35), "GRANITE CITY BANK", "s")
	_building(-14, -38, 16, 8, 20, Color(0.35, 0.38, 0.45), "HOTDISH HUT", "s")
	# Block B: safehouse garage, bait shop, bingo hall
	var garage := _building(30, -14, 22, 8, 9, Color(0.42, 0.45, 0.5), "BIG ED'S AUTO\n(CLOSED)", "s", true, false)
	CharacterBuilder.mesh(garage, CharacterBuilder.box(Vector3(6, 4.2, 0.2)), Vector3(-4, -1.9, 4.55), _mat(Color(0.2, 0.22, 0.26)))
	CharacterBuilder.mesh(garage, CharacterBuilder.box(Vector3(6, 4.2, 0.2)), Vector3(4.5, -1.9, 4.55), _mat(Color(0.2, 0.22, 0.26)))
	_building(15, -42, 16, 10, 22, Color(0.6, 0.35, 0.25), "BAIT & TACKLE", "s")
	_building(44, -42, 18, 9, 20, Color(0.7, 0.65, 0.55), "LUTHERAN\nBINGO NITE", "s")
	# Block C: pawn shop (faces north to the main street), cheese curds, ice fishing
	_building(-30, 13, 18, 9, 10, Color(0.5, 0.25, 0.2), "LUCKY LOOP PAWN\nWE BUY GOLD & REGRETS", "n")
	_building(-13, 32, 14, 10, 30, Color(0.7, 0.55, 0.3), "CHEESE CURD\nEMPORIUM", "n")
	_building(-34, 44, 26, 8, 16, Color(0.4, 0.5, 0.45), "WALLEYE ARMS\nGUNS & AMMO", "n")
	# Block D: Johnny's accessible home, hotel, laundromat
	var home := _building(30, 14, 14, 7, 10, Color(0.8, 0.75, 0.6), "", "n")
	_solid(Vector3(27, 0.225, 6.3), Vector3(2.2, 0.15, 2.5), Color(0.55, 0.55, 0.58), statics).rotation.x = -0.128
	_solid(Vector3(27, 0.225, 8.25), Vector3(6, 0.45, 1.5), Color(0.55, 0.55, 0.58))
	_label(home, "JOHNNY'S", Vector3(-3, 2.2, -5.05), 0.5, Color(0.2, 0.2, 0.25), PI)
	if interiors:
		interiors.set_type(Vector3(30, 0, 14), "house", "JOHNNY'S")
	_building(45, 38, 18, 11, 22, Color(0.5, 0.5, 0.55), "HOTEL GRANITE", "n")
	_building(16, 40, 14, 8, 18, Color(0.55, 0.4, 0.4), "LAUNDRO-MAT", "n")
	# Outer scenery blocks hint at a bigger city
	var scenery := [
		[-80, -80, 22, 12, 22], [-80, -30, 20, 9, 30], [-80, 30, 22, 10, 24],
		[-30, -80, 30, 10, 20], [30, -80, 26, 14, 20], [80, -80, 22, 11, 22],
		[80, -30, 20, 10, 30], [80, 30, 22, 12, 24],
	]
	for b in scenery:
		var col := Color.from_hsv(_rng.randf_range(0.0, 0.1), 0.45, _rng.randf_range(0.35, 0.55))
		_building(b[0], b[1], b[2], b[3], b[4], col, "", "s")
	# Distant skyline beyond the walls (no collision)
	for i in 14:
		var a := TAU * i / 14.0
		var r := 118.0
		if cos(a) * r > 80.0:
			continue   # the east side is the real town now
		# the west side is Hwy 23 now (the z=0 road runs straight through x=-118): build and discard so the
		# seeded random sequence of everything after it stays the same
		var west := cos(a) * r < -80.0
		var n_lit := _lit.size()
		var n_unlit := _unlit.size()
		var sk := _building(cos(a) * r, sin(a) * r, 16, _rng.randf_range(20, 42), 16, Color(0.25, 0.3, 0.4), "", "s", false)
		if west:
			sk.free()   # now, not later: the mesh merge would otherwise bake this ghost tower into the road
			_lit.resize(n_lit)
			_unlit.resize(n_unlit)


## The original bank box is built and discarded so the seeded random sequence of every later building
## is unchanged, then the walk-in credit union takes its place (see BankInterior).
func _story_bank() -> void:
	var kids := get_children()
	var n_static := statics.get_child_count()
	var n_lit := _lit.size()
	var n_unlit := _unlit.size()
	var n_sill := _sills.size()
	var n_sites := interiors.sites.size() if interiors else 0
	var n_env := env_buildings.size()
	var n_fr := {}
	for k in _wframe:
		n_fr[k] = (_wframe[k] as Array).size()
	_building(-45, -41, 20, 9, 22, Color(0.55, 0.45, 0.35), "GRANITE CITY BANK", "s")
	for c in get_children():
		if not kids.has(c):
			c.free()
	while statics.get_child_count() > n_static:
		statics.get_child(statics.get_child_count() - 1).free()
	_lit.resize(n_lit)
	_unlit.resize(n_unlit)
	_sills.resize(n_sill)
	if interiors:
		interiors.sites.resize(n_sites)
	env_buildings.resize(n_env)
	for k in _wframe:
		(_wframe[k] as Array).resize(n_fr[k])
	BankInterior.build(self)


func _building(cx: float, cz: float, w: float, h: float, d: float, color: Color, sign_text := "", face := "s", collide := true, storefront_ok := true) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(cx, h * 0.5, cz)
	add_child(root)
	var walk_in := collide and interiors != null and not sign_text.contains("ROCKIN")   # the studio door stays locked
	if collide and not walk_in:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(w, h, d)
		cs.shape = sh
		body.add_child(cs)
		root.add_child(body)
		root.remove_child(body)
		body.position = root.position
		statics.add_child(body)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w, h, d)), Vector3.ZERO, BuildingSkins.body(color, cx, cz, sign_text != "") if collide else _mat(color, 0.95))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w + 0.4, 0.4, d + 0.4)), Vector3(0, h * 0.5 + 0.2, 0), _mat(Color(0.95, 0.97, 1.0), 1.0))  # snow cap
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w + 0.5, 0.25, d + 0.5)), Vector3(0, h * 0.5 - 0.05, 0), _mat(color.darkened(0.3), 0.95))
	# per-building variation: window size, spacing, floor height, trim style
	var win_sx := _rng.randf_range(0.85, 1.3)
	var win_sy := _rng.randf_range(0.9, 1.25)
	var step_x := _rng.randf_range(3.4, 4.8)
	var floor_h := _rng.randf_range(3.1, 3.8)
	var fn := {"s": Vector3(0, 0, 1), "n": Vector3(0, 0, -1), "e": Vector3(1, 0, 0), "w": Vector3(-1, 0, 0)}
	var nrm: Vector3 = fn[face]
	var storefront := sign_text != "" and collide and storefront_ok
	var faces := [
		[Vector3(0, 0, 1), Vector3(1, 0, 0), w, d],
		[Vector3(0, 0, -1), Vector3(1, 0, 0), w, d],
		[Vector3(1, 0, 0), Vector3(0, 0, 1), d, w],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), d, w],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var t: Vector3 = f[1]
		var span: float = f[2]
		var depth: float = f[3]
		var basis := Basis(Vector3.UP, atan2(n.x, n.z)).scaled(Vector3(win_sx, win_sy, 1.0))
		var x := -span * 0.5 + 2.4
		while x < span * 0.5 - 1.5:
			var y := 2.4
			while y < h - 1.2:
				var on_entrance := n.is_equal_approx(nrm) and y < 3.2
				var skip := on_entrance and (storefront or absf(x) < 2.0)
				if not skip:
					var pos := Vector3(cx, 0, cz) + n * (depth * 0.5 + 0.03) + t * x + Vector3(0, y, 0)
					if _rng.randf() < 0.45:
						_lit.append(Transform3D(basis, pos))
					else:
						_unlit.append(Transform3D(basis, pos))
					if collide:
						_sills.append(Transform3D(basis, pos + n * 0.09 - Vector3(0, 0.9 * win_sy, 0)))
						(_wframe["head"] as Array).append(Transform3D(basis, pos + n * 0.05 + Vector3(0, 0.9 * win_sy, 0)))
						(_wframe["mull_v"] as Array).append(Transform3D(basis, pos + n * 0.04))
						(_wframe["mull_h"] as Array).append(Transform3D(basis, pos + n * 0.04 + Vector3(0, 0.15 * win_sy, 0)))
						(_wframe["jamb"] as Array).append(Transform3D(basis, pos + n * 0.04 + t * 0.68 * win_sx))
						(_wframe["jamb"] as Array).append(Transform3D(basis, pos + n * 0.04 - t * 0.68 * win_sx))
				y += floor_h
			x += step_x
	var half := (d if nrm.z != 0.0 else w) * 0.5
	var yaw := atan2(nrm.x, nrm.z)
	var span_front := w if nrm.z != 0.0 else d
	if collide:
		_facade_detail(root, w, h, d, color, floor_h)
		_roof_detail(root, w, h, d)
	if collide:
		_entrance(root, nrm, half, span_front, h, color, sign_text, storefront)
	if collide:
		env_buildings.append([Vector3(cx, 0, cz), Vector3(w, h, d), nrm, sign_text, root])
	if walk_in:
		_register_interior(root, cx, cz, w, h, d, nrm, sign_text)
	if sign_text != "":
		# Keep the bottom edge clear of the canopy even on multi-line signs.
		var sign_height := 1.5 + sign_text.count("\n") * 0.9
		var center := Vector3(0, -h * 0.5 + 3.85 + sign_height * 0.5, 0)
		var bw := sign_board_width(sign_text, span_front)
		var panel := CharacterBuilder.box(Vector3(bw, sign_height, 0.2))
		var board := CharacterBuilder.mesh(root, panel, center + nrm * (half + 0.24), _mat(Color(0.1, 0.11, 0.14), 0.6))
		board.rotation.y = yaw
		var rim := CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(bw + 0.3, sign_height + 0.3, 0.12)), center + nrm * (half + 0.2), _mat(Color(0.8, 0.8, 0.82), 0.5))
		rim.rotation.y = yaw
		for lx in [-1.0, 1.0]:   # bulb strip ends
			var bulb := CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.14, sign_height + 0.3, 0.1)), center + nrm * (half + 0.35) + Vector3(nrm.z, 0, -nrm.x) * lx * (bw * 0.5 + 0.1), _mat(Color(1.0, 0.85, 0.4), 0.4, 1.5))
			bulb.rotation.y = yaw
		var lab := CharacterBuilder.label(root, sign_text, center + nrm * (half + 0.37), 0.9, Color(1.0, 0.86, 0.45))
		lab.rotation.y = yaw
		lab.outline_size = 10
	return root


## Width of a shop sign board: the lettering plus a margin (lettering shrinks to the board height first).
static func sign_board_width(sign_text: String, span: float) -> float:
	var lines := sign_text.count("\n")
	var px := ThemeDB.fallback_font.get_multiline_string_size(sign_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 48)
	var text := (px + Vector2.ONE * 10.0) * (0.9 / 48.0)
	var fit := minf(1.0, (1.5 + lines * 0.9) * 0.9 / text.y)
	return clampf(text.x * fit / 0.9 + 1.1, 4.0, minf(span * 0.85, 14.0))


## Story mode: walls with a doorway instead of the solid box; Interiors swaps the far model for a hollow room.
func _register_interior(root: Node3D, cx: float, cz: float, w: float, h: float, d: float, nrm: Vector3, sign_text: String) -> void:
	var dw := 2.0 if sign_text != "" else 1.6
	var lat := w if nrm.z != 0.0 else d
	var depth := d if nrm.z != 0.0 else w
	var xf := Transform3D(Basis(Vector3.UP, atan2(nrm.x, nrm.z)), Vector3(cx, 0, cz))
	# Johnny's porch deck covers part of the middle of that wall: the door sits beside it
	var off := -1.1 if Vector2(cx - 30.0, cz - 14.0).length() < 0.1 else 0.0
	var ceil_h := clampf(h - 0.25, 2.8, 3.4)
	var hide: Array = []
	var slabs: Array = []
	for c in root.get_children():
		var mi := c as MeshInstance3D
		if mi and mi.mesh is BoxMesh:
			var sz := (mi.mesh as BoxMesh).size
			if sz.x >= w - 0.01 and sz.z >= d - 0.01 and mi.position.y - sz.y * 0.5 + h * 0.5 < ceil_h:
				slabs.append(mi)
				hide.append(mi)
		elif not mi and c is Node3D and c.get_child_count() > 3:   # the entrance: open the door leaves
			(c as Node3D).position += xf.basis.x * off
			for leaf in c.get_children():
				var lm := leaf as MeshInstance3D
				if lm and absf(lm.position.x) < dw * 0.5 and lm.position.y > 0.2 and lm.position.y < 2.45:
					hide.append(lm)
	var t := Interiors.T
	var side_a := lat * 0.5 + off - dw * 0.5
	var side_b := lat * 0.5 - off - dw * 0.5
	for wall in [[Vector3(0, 0, -depth * 0.5 + t * 0.5), Vector2(lat, t)],
			[Vector3(-lat * 0.5 + t * 0.5, 0, 0), Vector2(t, depth - 2.0 * t)],
			[Vector3(lat * 0.5 - t * 0.5, 0, 0), Vector2(t, depth - 2.0 * t)],
			[Vector3(-lat * 0.5 + side_a * 0.5, 0, depth * 0.5 - t * 0.5), Vector2(side_a, t)],
			[Vector3(lat * 0.5 - side_b * 0.5, 0, depth * 0.5 - t * 0.5), Vector2(side_b, t)]]:
		var c3: Vector3 = xf * (wall[0] as Vector3)
		var s2: Vector2 = wall[1]
		var turned := absf(nrm.x) > 0.5
		_collider(c3 + Vector3(0, h * 0.5, 0), Vector3(s2.y if turned else s2.x, h, s2.x if turned else s2.y))
	_collider(xf * Vector3(off, (Interiors.LINTEL + h) * 0.5, depth * 0.5 - t * 0.5), Vector3(t if absf(nrm.x) > 0.5 else dw, maxf(h - Interiors.LINTEL, 0.05), dw if absf(nrm.x) > 0.5 else t))
	interiors.add_site({"pos": Vector3(cx, 0, cz), "out": nrm, "lat": lat, "depth": depth, "ceil": ceil_h, "door_w": dw,
		"door_off": off, "door_h": Interiors.LINTEL, "type": Interiors.type_for(sign_text), "name": sign_text.replace("\n", " "),
		"hide": hide, "slabs": slabs})


## Plinth, corner pilasters and optional belt courses so walls are not flat boxes.
func _facade_detail(root: Node3D, w: float, h: float, d: float, color: Color, floor_h: float) -> void:
	var base_y := -h * 0.5
	var trim := color.lightened(0.18)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w + 0.25, 0.9, d + 0.25)), Vector3(0, base_y + 0.45, 0), _mat(color.darkened(0.45), 0.95))
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.55, h - 0.06, 0.55)), Vector3(sx * (w * 0.5), -0.03, sz * (d * 0.5)), _mat(trim, 0.95))
	if _rng.randf() < 0.6:
		var yy := base_y + floor_h + 1.0
		while yy < h * 0.5 - 1.0:
			CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w + 0.2, 0.22, d + 0.2)), Vector3(0, yy, 0), _mat(trim.darkened(0.1), 0.95))
			yy += floor_h
	# cornice: projecting dark band + dentil blocks under the roof edge, parapet rail above it
	var cor := _mat(trim.darkened(0.25), 0.9)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w + 0.7, 0.35, d + 0.7)), Vector3(0, h * 0.5 - 0.35, 0), cor)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w + 0.5, 0.12, d + 0.5)), Vector3(0, h * 0.5 - 0.62, 0), _mat(color.darkened(0.2), 0.95))
	# brick banding: a darker course near the ground and a lighter stringcourse above the shopfront
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w + 0.12, 0.3, d + 0.12)), Vector3(0, base_y + 1.15, 0), _mat(trim.darkened(0.3), 0.95))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(w + 0.14, 0.14, d + 0.14)), Vector3(0, base_y + 4.7, 0), _mat(trim, 0.95))
	# a few downspouts break up long walls
	var dsp := _mat(Color(0.25, 0.26, 0.3), 0.5)
	for sx in [-1, 1]:
		CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.07, 0.07, h - 0.6, 6), Vector3(sx * (w * 0.5 - 1.2), -0.3, d * 0.5 + 0.12), dsp)


func _roof_detail(root: Node3D, w: float, h: float, d: float) -> void:
	var top := h * 0.5 + 0.4
	var metal := _mat(Color(0.55, 0.57, 0.6), 0.5)
	var brick := _mat(Color(0.4, 0.2, 0.17), 0.95)
	for i in _rng.randi_range(1, 3):
		var p := Vector3(_rng.randf_range(-w * 0.35, w * 0.35), top + 0.5, _rng.randf_range(-d * 0.3, d * 0.3))
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.6, 1.0, 1.2)), p, metal)  # rooftop AC unit
		CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.35, 0.35, 0.12, 10), p + Vector3(0, 0.55, 0), _mat(Color(0.2, 0.2, 0.22), 0.4))
	if _rng.randf() < 0.55:
		var cp := Vector3(_rng.randf_range(-w * 0.4, w * 0.4), top + 1.2, _rng.randf_range(-d * 0.35, d * 0.35))
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.9, 2.4, 0.9)), cp, brick)  # chimney
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.1, 0.2, 1.1)), cp + Vector3(0, 1.3, 0), _mat(Color(0.3, 0.3, 0.32)))
	# vent stacks, a skylight hatch and a parapet rail
	var vm := _mat(Color(0.3, 0.31, 0.34), 0.6)
	for i in 2:
		var vp := Vector3(_rng.randf_range(-w * 0.4, w * 0.4), top, _rng.randf_range(-d * 0.35, d * 0.35))
		CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.1, 0.1, 0.9, 6), vp + Vector3(0, 0.45, 0), vm)
		CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.0, 0.25, 0.2, 6), vp + Vector3(0, 1.0, 0), vm)
	var hp := Vector3(_rng.randf_range(-w * 0.3, w * 0.3), top + 0.2, _rng.randf_range(-d * 0.3, d * 0.3))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.0, 0.4, 1.0)), hp, _mat(Color(0.36, 0.38, 0.42), 0.7))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.1, 0.06, 1.1)), hp + Vector3(0, 0.22, 0), _mat(Color(0.7, 0.85, 0.9), 0.3))
	if h > 9.5 and _rng.randf() < 0.5:
		var tp := Vector3(_rng.randf_range(-w * 0.3, w * 0.3), top, _rng.randf_range(-d * 0.25, d * 0.25))
		CharacterBuilder.mesh(root, CharacterBuilder.cyl(1.1, 1.1, 2.0, 10), tp + Vector3(0, 2.4, 0), _mat(Color(0.5, 0.36, 0.25), 0.9))  # water tank
		CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.0, 1.2, 0.7, 10), tp + Vector3(0, 3.75, 0), _mat(Color(0.3, 0.3, 0.33), 0.8))
		for lx in [-0.8, 0.8]:
			CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.1, 1.4, 0.1)), tp + Vector3(lx, 0.7, 0), metal)


## Door frame, glazed double doors, step, awning, wall light and (for shops)
## storefront windows. Built in a local frame: +Z is outward, +X lateral.
func _entrance(root: Node3D, nrm: Vector3, half: float, span: float, h: float, color: Color, sign_text: String, storefront: bool) -> void:
	var is_shop := sign_text != ""
	var art := ShopWindow.kind_for(sign_text)
	var always_lit := art == ShopWindow.RADIO   # the station never sleeps
	var e := Node3D.new()
	e.position = Vector3(0, -h * 0.5, 0) + nrm * half
	e.rotation.y = atan2(nrm.x, nrm.z)
	root.add_child(e)
	var frame := _mat(color.darkened(0.55), 0.7)
	var wood := _mat(Color(0.25, 0.14, 0.1), 0.7)
	var glass_lit := ShopWindow.material()
	var glass_dark := _mat(Color(0.07, 0.1, 0.17), 0.2)
	var glass := glass_lit if _rng.randf() < 0.6 or always_lit else glass_dark
	var dw := 2.0 if is_shop else 1.6
	# frame + lintel + transom
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.25, 2.7, 0.3)), Vector3(-dw * 0.5 - 0.1, 1.35, 0.06), frame)
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.25, 2.7, 0.3)), Vector3(dw * 0.5 + 0.1, 1.35, 0.06), frame)
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(dw + 0.6, 0.3, 0.32)), Vector3(0, 2.75, 0.07), frame)
	if is_shop:
		# double doors with glass and push bars
		for sx in [-1, 1]:
			CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(dw * 0.5 - 0.04, 2.4, 0.1)), Vector3(sx * dw * 0.25, 1.2, 0.04), wood)
			_pane(e, Vector2(dw * 0.5 - 0.36, 1.45), Vector3(sx * dw * 0.25, 1.4, 0.1), glass, art)
			CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.05, 0.5, 0.06)), Vector3(sx * 0.14, 1.1, 0.14), _mat(Color(0.8, 0.8, 0.85), 0.3))
	else:
		CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(dw, 2.4, 0.1)), Vector3(0, 1.2, 0.04), wood)
		CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.5, 0.7, 0.04)), Vector3(0, 1.75, 0.1), frame)  # door panel
		CharacterBuilder.mesh(e, CharacterBuilder.sphere(0.05), Vector3(0.6, 1.1, 0.12), _mat(Color(0.85, 0.7, 0.3), 0.3))  # knob
		# small porch roof
		CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(dw + 1.4, 0.12, 1.3)), Vector3(0, 3.0, 0.65), _mat(Color(0.3, 0.2, 0.18), 0.9), Vector3(0.12, 0, 0))
	_pane(e, Vector2(dw + 0.3, 0.45), Vector3(0, 2.55, 0.1), glass, art)  # transom
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.04, 0.45, 0.06)), Vector3(0, 2.55, 0.13), frame)    # transom bar
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(dw + 0.9, 0.1, 0.5)), Vector3(0, 0.16, 0.28), _mat(Color(0.5, 0.5, 0.53), 1.0))   # second step
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(dw + 0.5, 0.08, 0.2)), Vector3(0, 2.92, 0.12), _mat(Color(0.85, 0.85, 0.88), 0.9))  # lintel cap
	if is_shop:
		CharacterBuilder.mesh(e, CharacterBuilder.cyl(0.03, 0.03, 0.4, 6), Vector3(-0.16, 1.1, 0.16), _mat(Color(0.85, 0.85, 0.9), 0.3))   # pull handles
		CharacterBuilder.mesh(e, CharacterBuilder.cyl(0.03, 0.03, 0.4, 6), Vector3(0.16, 1.1, 0.16), _mat(Color(0.85, 0.85, 0.9), 0.3))
	# step / stoop
	if is_shop:
		CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(dw + 1.2, 0.14, 0.9)), Vector3(0, 0.07, 0.45), _mat(Color(0.55, 0.55, 0.58), 1.0))
	# wall light beside the door
	var lamp_x := dw * 0.5 + 0.7
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.18, 0.28, 0.18)), Vector3(lamp_x, 2.3, 0.15), _mat(Color(1.0, 0.9, 0.6), 0.3, 2.0))
	_label(e, str(100 + _rng.randi_range(0, 899)), Vector3(-dw * 0.5 - 0.7, 2.1, 0.12), 0.35, Color(0.95, 0.95, 0.9))
	if not is_shop:
		return
	# striped awning
	var pal := [Color(0.7, 0.15, 0.15), Color(0.15, 0.35, 0.55), Color(0.2, 0.5, 0.3), Color(0.8, 0.6, 0.15), Color(0.45, 0.2, 0.5)]
	var ac: Color = pal[_rng.randi() % pal.size()]
	var aw := minf(span * 0.5, 9.0)
	var stripes := int(aw / 0.6)
	for i in stripes:
		var sc := ac if i % 2 == 0 else Color(0.93, 0.92, 0.88)
		var sx_i := -aw * 0.5 + (i + 0.5) * aw / stripes
		CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(aw / stripes, 0.06, 1.5)), Vector3(sx_i, 3.02, 0.8), _mat(sc, 0.95), Vector3(0.28, 0, 0))
		# scalloped valance: a downward-pointing tooth on every stripe
		var tooth := PrismMesh.new()
		tooth.size = Vector3(aw / stripes, 0.3, 0.05)
		CharacterBuilder.mesh(e, tooth, Vector3(sx_i, 2.74, 1.5), _mat(sc, 0.95), Vector3(PI, 0, 0))
	# hanging blade sign on a wall bracket
	var bx := -aw * 0.5 - 0.4
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.9, 0.05, 0.05)), Vector3(bx, 3.5, 0.5), frame)
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.05, 0.6, 0.05)), Vector3(bx + 0.35, 3.2, 0.9), frame)
	CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.7, 0.5, 0.05)), Vector3(bx, 3.2, 0.9), _mat(ac.darkened(0.1), 0.6, 0.4))
	# display windows either side of the door
	if storefront and span > 11.0:
		var gw := minf((span - dw) * 0.5 - 2.4, 4.2)
		if gw > 1.4:
			for sx in [-1, 1]:
				var cx: float = sx * (dw * 0.5 + 1.2 + gw * 0.5)
				var gm := glass_lit if _rng.randf() < 0.7 or always_lit else glass_dark
				CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(gw + 0.3, 2.0, 0.14)), Vector3(cx, 1.55, 0.02), frame)
				_pane(e, Vector2(gw, 1.75), Vector3(cx, 1.55, 0.1), gm, art)
				CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(gw + 0.4, 0.5, 0.1)), Vector3(cx, 0.25, 0.04), frame)  # kick plate
				CharacterBuilder.mesh(e, CharacterBuilder.box(Vector3(0.06, 1.75, 0.07)), Vector3(cx, 1.55, 0.12), frame)  # mullion


## A door or display pane: lit ones are flat quads so the whole painted interior shows once per pane.
func _pane(parent: Node3D, size: Vector2, at: Vector3, glass: Material, art: int) -> void:
	if glass != ShopWindow.material():
		CharacterBuilder.mesh(parent, CharacterBuilder.box(Vector3(size.x, size.y, 0.05)), at, glass)
		return
	CharacterBuilder.mesh(parent, ShopWindow.quad(size, art), at + Vector3(0, 0, 0.027), glass)


func _flush_windows() -> void:
	BuildingSkins.flush_windows(self, _lit, _unlit)
	if true:
		return
	for pair in [[_lit, Color(1.0, 0.78, 0.4), 1.6], [_unlit, Color(0.12, 0.15, 0.22), 0.0]]:
		var arr: Array = pair[0]
		if arr.is_empty():
			continue
		var q := QuadMesh.new()
		q.size = Vector2(1.3, 1.7)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var m := StandardMaterial3D.new()
		m.albedo_color = pair[1]
		if float(pair[2]) > 0.0:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _flush_sills() -> void:
	if _sills.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = CharacterBuilder.box(Vector3(1.55, 0.13, 0.3))
	mm.instance_count = _sills.size()
	for i in _sills.size():
		mm.set_instance_transform(i, _sills[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat(Color(0.85, 0.86, 0.88), 0.95)
	add_child(mmi)


func _flush_frames() -> void:
	var specs := {
		"head": [Vector3(1.6, 0.16, 0.1), Color(0.86, 0.86, 0.88)],
		"mull_v": [Vector3(0.07, 1.7, 0.06), Color(0.9, 0.9, 0.92)],
		"mull_h": [Vector3(1.3, 0.07, 0.06), Color(0.9, 0.9, 0.92)],
		"jamb": [Vector3(0.09, 1.8, 0.07), Color(0.82, 0.83, 0.86)],
	}
	for k: String in specs:
		var arr: Array = _wframe[k]
		if arr.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = CharacterBuilder.box(specs[k][0])
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat(specs[k][1], 0.95)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


# -------------------------------------------------------------------- props
func _props() -> void:
	# trees in yards
	var trees := [
		Vector2(-52, -52), Vector2(-8, -52), Vector2(8, -52), Vector2(52, -52), Vector2(-52, 52), Vector2(-8, 52),
		Vector2(8, 52), Vector2(52, 52), Vector2(-26, -26), Vector2(26, -26), Vector2(-8, 20), Vector2(8, 24),
		Vector2(50, 20), Vector2(-50, 36), Vector2(-76, -50), Vector2(76, 10), Vector2(-76, 50), Vector2(76, -50),
	]
	for t in trees:
		_tree(t.x, t.y)
	# street lights (a few carry real lights)
	var lamps := [
		[-8, -6, true], [8, 6, true], [-52, 6, true], [22, -6, true], [-8, 54, false], [8, -54, false],
		[52, 6, false], [-52, -6, false], [-68, 6, false], [68, -6, false], [40, 6, false], [-22, 6, false],
	]
	for l in lamps:
		_lamp(l[0], l[1], l[2])
	# road-closed barriers at the ends of every road + beyond-the-map snowbanks
	for z: float in Z_LINES:
		if z != TownLayout.HWY_Z:   # Hwy 23 runs on west from here: no barrier on its road
			_barrier(-X_EDGE + 1.0, z, PI / 2.0)
		if not TownLayout.EAST_ROAD_Z.has(z):
			_barrier(X_EDGE - 1.0, z, PI / 2.0)   # the two east roads run on across the bridges
	for x: float in X_LINES:
		_barrier(x, Z_NORTH + 1.0, 0.0)
	# pawn-shop alley dressing + the envelope crate
	var lot := GameConfig.loc("envelope")
	var crate := _solid(Vector3(lot.x, 0.4, lot.z + 0.0), Vector3(1.1, 0.8, 1.1), Color(0.45, 0.32, 0.2))
	_extra_nodes["crate"] = crate
	_solid(Vector3(-50, 0.9, 12), Vector3(3.2, 1.8, 1.6), Color(0.15, 0.4, 0.25))
	_label(statics, "DUMPSTER", Vector3(-50, 1.2, 11.15), 0.3, Color(1, 1, 1), PI)
	_solid(Vector3(-47, 0.4, 8), Vector3(0.8, 0.8, 0.8), Color(0.5, 0.4, 0.3))
	# graffiti wall on the pawn shop's west face
	_label(self, "HOTDISH", Vector3(-39.1, 3.6, 12.5), 1.6, Color(0.9, 0.35, 0.55), -PI / 2.0)
	# snow piles (plow berms)
	for p in [Vector3(-41.3, 0, -10.5), Vector3(-10, 0, -11), Vector3(51, 0, -12),
			Vector3(15, 0, 17), Vector3(-50, 0, 32), Vector3(12, 0, -12)]:
		var pile := Node3D.new()   # its transform below shapes the pile; the drawn snow is crushable
		add_child(pile)
		pile.position = p + Vector3(0, 0.2, 0)
		(func() -> void: SnowPiles.of(self).add(Transform3D(pile.basis.scaled_local(Vector3.ONE * 3.2), pile.position), Color(0.82, 0.86, 0.92))).call_deferred()
		pile.scale = Vector3(1.4, 0.55, 1.0)
		pile.add_to_group("plow_berms")
	# billboard
	_solid(Vector3(-20, 2.5, 67.7), Vector3(0.4, 5.0, 0.4), Color(0.3, 0.3, 0.32))
	_solid(Vector3(-8, 2.5, 67.7), Vector3(0.4, 5.0, 0.4), Color(0.3, 0.3, 0.32))
	_deco(Vector3(-14, 5.2, 67.7), Vector3(14, 3.0, 0.3), Color(0.1, 0.2, 0.45), self)
	_label(self, "ST. CLOUD\nTHE GRANITE CITY\nUFF DA.", Vector3(-14, 5.2, 67.5), 1.1, Color(1, 1, 1), PI)
	_label(self, "ST. CLOUD\nTHE GRANITE CITY\nUFF DA.", Vector3(-14, 5.2, 67.9), 1.1, Color(1, 1, 1), 0.0)


func _tree(x: float, z: float) -> void:
	var h := _rng.randf_range(4.5, 6.5)
	var body := _collider(Vector3(x, 1.0, z), Vector3(0.5, 2.0, 0.5))
	var bark := _mat(Color(0.3, 0.2, 0.12))
	if _rng.randf() < 0.3:
		# bare deciduous tree: forked trunk, branches, snow on the forks
		CharacterBuilder.mesh(body, CharacterBuilder.cyl(0.14, 0.24, 3.4, 7), Vector3(0, 0.7, 0), bark)
		for i in 5:
			var a := i * TAU / 5.0 + _rng.randf() * 0.5
			CharacterBuilder.mesh(body, CharacterBuilder.cyl(0.03, 0.09, 2.4, 5), Vector3(cos(a) * 0.7, 2.9 + (i % 2) * 0.5, sin(a) * 0.7), bark, Vector3(sin(a) * 0.9, 0, -cos(a) * 0.9))
			CharacterBuilder.mesh(body, CharacterBuilder.sphere(0.2), Vector3(cos(a) * 1.3, 3.8 + (i % 2) * 0.5, sin(a) * 1.3), _mat(SNOW_C, 1.0)).scale = Vector3(1, 0.3, 1)
		return
	CharacterBuilder.mesh(body, CharacterBuilder.cyl(0.14, 0.25, 2.0, 7), Vector3.ZERO, bark)
	var needle := Color(0.1, 0.27, 0.18)
	for i in 5:
		var r := 2.0 - i * 0.38
		var yy := 0.9 + i * 0.95
		CharacterBuilder.mesh(body, CharacterBuilder.cyl(0.05, r, 1.5, 9), Vector3(0, yy, 0), _mat(needle.lerp(Color(0.2, 0.35, 0.25), i * 0.1)))
		var sn := CharacterBuilder.cyl(0.02, r * 0.78, 0.55, 9)
		CharacterBuilder.mesh(body, sn, Vector3(0, yy + 0.55, 0), _mat(SNOW_C, 1.0))
		# snow clump on the tier's lower lip
		if i < 3:
			CharacterBuilder.mesh(body, CharacterBuilder.sphere(0.28), Vector3(r * 0.55, yy - 0.5, r * 0.3), _mat(SNOW_C, 1.0)).scale = Vector3(1.2, 0.6, 1)


const SNOW_C := Color(0.93, 0.96, 1.0)


func _lamp(x: float, z: float, lit: bool) -> void:
	var body := _collider(Vector3(x, 3.0, z), Vector3(0.25, 6.0, 0.25))
	var pole := _mat(Color(0.2, 0.2, 0.24))
	CharacterBuilder.mesh(body, CharacterBuilder.cyl(0.07, 0.1, 6.0, 8), Vector3.ZERO, pole)
	CharacterBuilder.mesh(body, CharacterBuilder.cyl(0.16, 0.2, 0.7, 8), Vector3(0, -2.65, 0), pole)   # base
	CharacterBuilder.mesh(body, CharacterBuilder.cyl(0.14, 0.14, 0.12, 8), Vector3(0, -2.3, 0), pole)
	# arm toward the road with a cobra-head housing
	CharacterBuilder.mesh(body, CharacterBuilder.box(Vector3(1.0, 0.09, 0.09)), Vector3(0.45, 3.0, 0), pole)
	CharacterBuilder.mesh(body, CharacterBuilder.box(Vector3(0.7, 0.14, 0.3)), Vector3(0.95, 2.95, 0), _mat(Color(0.28, 0.29, 0.33), 0.5))
	CharacterBuilder.mesh(body, CharacterBuilder.box(Vector3(0.55, 0.05, 0.22)), Vector3(0.95, 2.86, 0), _mat(Color(1.0, 0.88, 0.58), 0.3, 2.5))
	CharacterBuilder.mesh(body, CharacterBuilder.box(Vector3(0.74, 0.05, 0.34)), Vector3(0.95, 3.06, 0), _mat(SNOW_C, 1.0))
	if lit:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.82, 0.55)
		o.light_energy = 1.3
		o.omni_range = 16.0
		o.position = Vector3(0, 3.0, 0)
		body.add_child(o)


## The road ends stay solid but unseen: no walls or barriers standing in view.
func _barrier(x: float, z: float, yaw: float) -> void:
	var body := _collider(Vector3(x, 0.8, z), Vector3(ROAD_W, 1.6, 0.6))
	body.rotation.y = yaw


func _river() -> void:
	_deco(Vector3(0, 0.03, 84), Vector3(200, 0.06, 36), Color(0.62, 0.74, 0.84), self, 0.3)
	for i in 8:
		_deco(Vector3(_rng.randf_range(-80, 80), 0.07, _rng.randf_range(72, 95)), Vector3(_rng.randf_range(6, 16), 0.04, _rng.randf_range(2, 6)), Color(0.85, 0.9, 0.95), self)
	# railing along the river road
	_collider(Vector3(0, 0.6, 68.6), Vector3(190, 1.2, 0.3))
	for x in range(-92, 93, 4):
		_deco(Vector3(x, 0.6, 68.6), Vector3(0.12, 1.2, 0.12), Color(0.3, 0.3, 0.34))
	_deco(Vector3(0, 1.15, 68.6), Vector3(190, 0.1, 0.12), Color(0.3, 0.3, 0.34))
	SignFit.back(_label(self, "MISSISSIPPI RIVER\n(FROZEN. PROBABLY.)", Vector3(34, 2.0, 67.9), 0.8, Color(0.95, 0.95, 0.7), PI), Color(0.05, 0.3, 0.18), true)
	_river_west()


## The south river strip runs on west under Hwy 23 and Rockville, with the same railing.
func _river_west() -> void:
	var x1 := -100.0
	var x0 := TownLayout.X_MIN - 6.0
	_deco(Vector3((x0 + x1) * 0.5, 0.03, 84), Vector3(x1 - x0, 0.06, 36), Color(0.62, 0.74, 0.84), self, 0.3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2301
	for i in 22:   # ice patches
		_deco(Vector3(rng.randf_range(x0 + 10.0, x1 - 6.0), 0.07, rng.randf_range(72, 95)), Vector3(rng.randf_range(6, 16), 0.04, rng.randf_range(2, 6)), Color(0.85, 0.9, 0.95), self)
	var rx0 := -95.0
	var rx1 := TownLayout.X_MIN - 3.0
	var rail := Color(0.3, 0.3, 0.34)
	_collider(Vector3((rx0 + rx1) * 0.5, 0.6, 68.6), Vector3(rx0 - rx1, 1.2, 0.3))
	_deco(Vector3((rx0 + rx1) * 0.5, 1.15, 68.6), Vector3(rx0 - rx1, 0.1, 0.12), rail)
	var xf: Array[Transform3D] = []
	var x := rx0
	while x > rx1:
		xf.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.6, 68.6)))
		x -= 4.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = CharacterBuilder.box(Vector3(0.12, 1.2, 0.12))
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat(rail)
	add_child(mmi)


func _boundaries() -> void:
	# edge of the world, clockwise: the old town, the Sky Central field, then everything south
	var x0 := TownLayout.X_MIN - 3.0
	var x1 := SouthMetro.STC.end.x + 3.0
	var south := SouthMetro.METRO.end.y + 3.0
	var west := SouthMetro.METRO.position.x
	for spec in [
		[x0, -98.0, x1, -98.0], [x1, -98.0, x1, south], [west, south, x1, south],
		[west, 98.0, west, south], [x0, 98.0, west, 98.0], [x0, -98.0, x0, 98.0],
	]:
		var a := Vector2(spec[0], spec[1])
		var b := Vector2(spec[2], spec[3])
		var mid := (a + b) * 0.5
		_collider(Vector3(mid.x, 3, mid.y), Vector3(maxf(6.0, b.x - a.x), 6, maxf(6.0, b.y - a.y)))   # solid, never drawn


func _bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nm.geometry_collision_mask = 1
	nm.filter_baking_aabb = AABB(Vector3(TownLayout.X_MIN - 10.0, -3.0, -132.0), Vector3(TownLayout.X_MAX - TownLayout.X_MIN + 20.0, 14.0, 264.0))
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 45.0
	statics.navigation_mesh = nm
	statics.bake_navigation_mesh(false)
	nav_map = statics.get_navigation_map()
