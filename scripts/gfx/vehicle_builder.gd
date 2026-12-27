class_name VehicleBuilder
extends RefCounted
## Procedural older sedans (boxy, chrome, dated) and police cruisers. Faces -Z.

static func _m(c: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


## Materials and meshes are shared between every car so the fleet batches well on the web build.
static var _mat_cache := {}
static var _mesh_cache := {}


static func _mc(key: String, c: Color, rough := 0.5, metal := 0.0, glow := 0.0, alpha := false) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := _m(c, rough, metal)
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cache[key] = m
	return m


## Thin panels, glass and trim stay flat boxes. Anything with real thickness gets softly rounded
## edges (same bounds), so bumpers, bodies, lamps and the bed read as moulded parts, not blocks.
static func _glass2() -> StandardMaterial3D:
	if not _mat_cache.has("glass2"):
		var g := _mc("glass2tmp", Color(0.1, 0.16, 0.24, 0.62), 0.08, 0.4, 0.0, true)
		g.cull_mode = BaseMaterial3D.CULL_DISABLED
		g.metallic_specular = 0.9
		_mat_cache["glass2"] = g
	return _mat_cache["glass2"]


static func _box(x: float, y: float, z: float) -> Mesh:
	var k := "b%.3f,%.3f,%.3f" % [x, y, z]
	if not _mesh_cache.has(k):
		var thin := minf(x, minf(y, z))
		if thin >= 0.11 and maxf(x, maxf(y, z)) >= 0.28:
			_mesh_cache[k] = ShapeKit.rbox(x, y, z, minf(0.07, thin * 0.42), 1)
		else:
			_mesh_cache[k] = CharacterBuilder.box(Vector3(x, y, z))
	return _mesh_cache[k]


## Big moulded body masses: bigger radius, a second ring of segments for a smooth roll.
static func _rbox(x: float, y: float, z: float, r: float) -> Mesh:
	var k := "rb%.3f,%.3f,%.3f,%.3f" % [x, y, z, r]
	if not _mesh_cache.has(k):
		_mesh_cache[k] = ShapeKit.rbox(x, y, z, r, 2)
	return _mesh_cache[k]


## Fine paint grain on a body material (idempotent; the albedo texture multiplies the colour).
static func _painted(m: StandardMaterial3D) -> StandardMaterial3D:
	if m.albedo_texture == null:
		m.albedo_texture = ShapeKit.grain(0.07)
		m.uv1_scale = Vector3(3, 3, 3)
	return m


static func _cyl(r: float, h: float, seg := 16) -> CylinderMesh:
	var k := "c%.3f,%.3f,%d" % [r, h, seg]
	if not _mesh_cache.has(k):
		_mesh_cache[k] = CharacterBuilder.cyl(r, r, h, seg)
	return _mesh_cache[k]


static func _add(parent: Node3D, x: float, y: float, z: float, mesh: Mesh, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return CharacterBuilder.mesh(parent, mesh, Vector3(x, y, z), mat, rot)



## Body styles share one footprint (1.9 x 4.7 m), roof height and seat positions, so handling,
## seating and the cabin checks are identical. Only the silhouette and details differ.
const STYLES := ["sedan", "buick", "cutlass", "wagon", "pickup", "plow", "gt", "muscle",
	"metro", "regent", "pico", "taxi", "hauler", "rancher", "dune", "vespera", "halcyon", "apex", "summit", "nestor", "courier"]
## Ready-made mixes for the world and traffic spawners (the Blender-built cars are GlbCars.INFO).
const TRAFFIC_MIX := ["metro", "sedan", "summit", "taxi", "nestor", "hauler", "pico", "courier", "buick", "regent", "rancher", "wagon", "halcyon"]
const PARKED_MIX := ["metro", "buick", "hauler", "summit", "pico", "pickup", "nestor", "regent", "rancher", "sedan", "courier", "dune", "vespera", "apex", "taxi"]
## Multiplayer car slot -> style, so the same car looks the same on every client.
const FREE_ROAM_STYLES := ["buick", "cutlass", "sedan", "wagon", "sedan", "buick", "wagon", "cutlass"]


static func style_for_slot(slot: int) -> String:
	return FREE_ROAM_STYLES[slot % FREE_ROAM_STYLES.size()]


## Kept for older call sites: the generic sedan.
static func build_sedan(body_color: Color, police := false) -> Node3D:
	return build("sedan", body_color, police)


## Faces -Z. style: sedan, buick (formal four-door), cutlass (two-door fastback), wagon.
## interior=false skips seats/dash/steering wheel (far or parked cars); vehicle.gd needs it for driven cars.
## For the supercars interior=false is also the ambient LOD (no brake discs, louvres, seams).
static func build(style: String, body_color: Color, police := false, interior := true) -> Node3D:
	if not STYLES.has(style):
		style = "sedan"
	var root := Node3D.new()
	var key := "%s%s%s" % [body_color.to_html(), "p" if police else "", style]
	var m := {
		"body": TextureKit.paint(body_color),
		"trim": TextureKit.tex("car_paint", body_color.darkened(0.35), 2.0, 0.55, 0.2),
		"vinyl": TextureKit.tex("car_paint", body_color.darkened(0.45), 2.0, 0.85),
		"glass": TextureKit.glass(),
		"glass2": _glass2(),
		"chrome": TextureKit.chrome(),
		"rubber": TextureKit.tire(),
		"dark": _mc("dark", Color(0.03, 0.03, 0.035), 0.8),
		"lens": _mc("headlens", Color(1.0, 0.95, 0.7), 0.15, 0.0, 0.6),
		"amber": _mc("amber", Color(1.0, 0.55, 0.1), 0.3, 0.0, 0.4),
		"tail": _mc("tail", Color(0.8, 0.05, 0.05), 0.3, 0.0, 0.6),
		"plate": TextureKit.plate(),
		"wood": TextureKit.tex("wood", Color(0.75, 0.55, 0.38), 1.0, 0.7),
		"stripe": _mc("stripe", Color(0.93, 0.9, 0.8), 0.5),
		"snow": _mc("snow", Color(0.95, 0.97, 1.0), 0.95),
		"white": _mc("white", Color(0.93, 0.93, 0.95), 0.5),
	}
	if GlbCars.has(style):
		GlbCars.build(root, m, style, body_color, interior, police)
		if police:
			_police_kit(root, m)
		return root
	if SupercarKit.is_super(style):
		SupercarKit.build(root, m, style, body_color, interior)
		if police:
			_police_kit(root, m)
		return root
	var spec := CarBody.spec(style)
	m["spec"] = spec
	m["ribbons"] = []
	_base(root, m, style)
	match style:
		"buick":
			_buick(root, m)
		"cutlass":
			_cutlass(root, m)
		"wagon":
			_wagon(root, m)
		"pickup", "plow":
			_pickup(root, m, style == "plow")
		_:
			_sedan(root, m)
	_wheels(root, m, style)
	_details(root, m, style, police)
	_nuance(root, m, style, police, body_color)
	if police:
		_police_paint(m)
	CarBody.body(root, spec, m["body"], m["dark"], m["ribbons"], "body" + key)
	if interior:
		_interior(root, police, style, absi(hash(key)))
	if police:
		_police_kit(root, m)
	ZFix.apply(root)
	return root


# ----------------------------------------------------------------- shared parts
## Ribbons follow the lofted skin and are baked into its panels (see CarBody.body).
static func _side(m: Dictionary, z0: float, z1: float, y0: float, y1: float, mat: Material, off := 0.008, sides := [-1, 1]) -> void:
	(m["ribbons"] as Array).append({"t": "side", "z0": z0, "z1": z1, "y0": y0, "y1": y1, "mat": mat, "off": off, "s": sides})


static func _top(m: Dictionary, z0: float, z1: float, x0: float, x1: float, mat: Material, off := 0.012) -> void:
	(m["ribbons"] as Array).append({"t": "top", "z0": z0, "z1": z1, "x0": x0, "x1": x1, "mat": mat, "off": off})


static func _sx(m: Dictionary, z: float, y: float) -> float:
	return CarBody.side_x(m["spec"], z, y)


static func _base(root: Node3D, m: Dictionary, style: String) -> void:
	var dark: Material = m["dark"]
	var chrome: Material = m["chrome"]
	var rubber: Material = m["rubber"]
	var plate: Material = m["plate"]
	# rounded wrap-around bumpers, plates, exhaust (the Buick wears heavier chrome)
	var heavy := style == "buick"
	CarBody.bumper(root, -2.375, -1.0, 0.42, 0.16 if heavy else 0.14, 0.15, 0.955, chrome if heavy else m["body"], "BumperFront")
	CarBody.bumper(root, 2.375, 1.0, 0.42, 0.16 if heavy else 0.14, 0.15, 0.955, chrome if heavy else m["body"], "BumperRear")
	_add(root, 0, 0.3, -2.33, _box(1.5, 0.06, 0.06), rubber)
	_add(root, 0, 0.3, 2.33, _box(1.5, 0.06, 0.06), rubber)
	_add(root, 0, 0.47, -2.462, _box(0.46, 0.1, 0.02), plate)
	_add(root, 0, 0.6, 2.345, _box(0.46, 0.12, 0.02), plate)
	_add(root, 0.5, 0.26, 2.36, _cyl(0.04, 0.2, 8), chrome, Vector3(PI / 2.0, 0, 0))
	_add(root, 0.5, 0.26, 2.462, _cyl(0.027, 0.006, 8), dark, Vector3(PI / 2.0, 0, 0))  # hollow exhaust tip
	_side(m, -2.12, 2.12, 0.63, 0.66, chrome if heavy else rubber, 0.009)  # side rub strip
	(m["ribbons"] as Array).append({"t": "arch", "w": 0.045, "off": 0.007, "mat": m["trim"]})
	for sx in [-1, 1]:
		_add(root, sx * 1.0, 1.02, -0.7, _box(0.1, 0.1, 0.16), m["trim"])
		_add(root, sx * 0.91, 0.99, -0.68, _box(0.16, 0.03, 0.04), dark)  # stalk
		_add(root, sx * 1.0, 1.02, -0.615, _box(0.08, 0.08, 0.02), chrome)  # mirror glass
		_add(root, sx * 0.76, 0.5, -2.335, _box(0.12, 0.08, 0.04), m["amber"])


static func _wheels(root: Node3D, m: Dictionary, style: String) -> void:
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	var sporty := style == "cutlass"
	for sx in [-1, 1]:
		for sz in [-1.4, 1.5]:
			# a pivot per wheel so all four are literally named "Wheel" (they spin, offline and online) and the front pair steers
			var host := Node3D.new()
			host.name = ("SteerPivot" if sz < 0.0 else "RearPivot") + ("L" if sx < 0 else "R")
			host.position = Vector3(sx * 0.93, 0.34, sz)
			root.add_child(host)
			var w := Node3D.new()
			w.name = "Wheel"
			host.add_child(w)
			# moulded sidewall with rounded shoulders, and a textured tread band across the contact patch
			_add(w, 0, 0, 0, ShapeKit.tyre(0.335, 0.24), m["rubber"], Vector3(0, 0, PI / 2.0))
			_add(w, 0, 0, 0, _cyl(0.34, 0.17, 18), ShapeKit.tmat("tyre", Color(0.1, 0.1, 0.11), ShapeKit.tread(), Vector3(6, 1, 1), 0.92), Vector3(0, 0, PI / 2.0))
			if style == "buick":  # whitewall tyres
				_add(w, 0, 0, 0, _cyl(0.29, 0.244, 18), m["stripe"], Vector3(0, 0, PI / 2.0))
			var rr := 0.235 if style == "buick" else 0.255
			var spn := 5 if sporty else 7
			_add(w, sx * 0.108, 0, 0, _cyl(rr - 0.01, 0.034, 18), dark, Vector3(0, 0, PI / 2.0))  # dished well
			_add(w, sx * 0.14, 0, 0, SupercarKit.spokes(rr, spn, "s%d" % spn), _mc("alloy", Color(0.62, 0.63, 0.68), 0.3, 0.45), Vector3(0, 0 if sx > 0 else PI, 0))


## Door handles, door seams and the side glass pillar details differ per body, see styles.
static func _handles(root: Node3D, m: Dictionary, zs: Array) -> void:
	for sx in [-1, 1]:
		for z in zs:
			_add(root, sx * (_sx(m, z, 0.82) + 0.01), 0.82, z, _box(0.022, 0.035, 0.16), m["chrome"])


static func _seams(_root: Node3D, m: Dictionary, zs: Array) -> void:
	for z: float in zs:
		_side(m, z - 0.008, z + 0.008, 0.4, 0.88, m["dark"], 0.011)


# ------------------------------------------------------------------ generic sedan
static func _sedan(root: Node3D, m: Dictionary) -> void:
	var body: Material = m["body"]
	var glass: Material = m["glass"]
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	CarKit.greenhouse(root, m, {"belt": 0.93, "roof": 1.5, "hb": 0.84, "hr": 0.72, "fz0": -0.97, "fz1": -0.5, "rz1": 1.25, "rz0": 1.72, "bz": 0.06, "snow": [-0.3, 1.1]})
	for sx in [-1, 1]:
		_add(root, sx * 0.66, 0.68, -2.29, _rbox(0.38, 0.2, 0.08, 0.035), dark)
		_add(root, sx * 0.66, 0.68, -2.318, _box(0.32, 0.14, 0.035), m["lens"])
		_add(root, sx * 0.62, 0.74, 2.3, _box(0.44, 0.15, 0.04), dark)  # lamp bezel
		_add(root, sx * 0.62, 0.74, 2.308, _box(0.4, 0.11, 0.035), m["tail"])
	_add(root, 0, 0.64, -2.33, _box(0.9, 0.2, 0.04), chrome)
	_add(root, 0, 0.64, -2.35, _box(0.8, 0.13, 0.03), ShapeKit.tmat("grille", Color(0.06, 0.06, 0.07), ShapeKit.slats(), Vector3(1, 3, 1), 0.5, 0.4))
	_seams(root, m, [-0.62, 0.06, 1.05])
	_handles(root, m, [-0.1, 0.9])
	_add(root, 0.8, 1.3, 1.78, _cyl(0.008, 0.9, 5), chrome)


# --------------------------------------------------- Buick: long, formal, vinyl roof
static func _buick(root: Node3D, m: Dictionary) -> void:
	var body: Material = m["body"]
	var glass: Material = m["glass"]
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	var vinyl: Material = m["vinyl"]
	CarKit.greenhouse(root, m, {"belt": 0.93, "roof": 1.5, "hb": 0.85, "hr": 0.74, "fz0": -1.0, "fz1": -0.55, "rz1": 1.3, "rz0": 1.64, "bz": 0.0, "cwide": 0.006, "pillar": m["vinyl"], "roofmat": m["vinyl"], "snow": [-0.4, 1.2]})
	for sx in [-1, 1]:
		# stacked rectangular headlights
		_add(root, sx * 0.7, 0.8, -2.3, _rbox(0.32, 0.12, 0.09, 0.035), chrome)
		_add(root, sx * 0.7, 0.8, -2.34, _box(0.26, 0.08, 0.04), m["lens"])
		_add(root, sx * 0.7, 0.62, -2.3, _rbox(0.32, 0.12, 0.09, 0.035), chrome)
		_add(root, sx * 0.7, 0.62, -2.34, _box(0.26, 0.08, 0.04), m["lens"])
		_add(root, sx * 0.68, 0.76, 2.305, _box(0.36, 0.13, 0.04), m["tail"])
	_side(m, -2.15, 2.15, 0.84, 0.885, chrome, 0.009)  # second chrome strip
	# waterfall grille: chrome surround with vertical slats
	_add(root, 0, 0.72, -2.31, _box(0.62, 0.34, 0.05), chrome)
	for i in range(-3, 4):
		_add(root, i * 0.075, 0.72, -2.345, _box(0.03, 0.28, 0.03), dark)
	_add(root, 0, 0.77, 2.3, _box(0.2, 0.18, 0.05), chrome)  # trunk badge plate
	_seams(root, m, [-0.64, 0.0, 1.1])
	_handles(root, m, [-0.12, 0.85])
	_add(root, 0, 1.0, -2.2, _box(0.1, 0.07, 0.05), chrome)  # hood ornament


# ----------------------------------------- Cutlass: two-door coupe, fastback, stripe
static func _cutlass(root: Node3D, m: Dictionary) -> void:
	var body: Material = m["body"]
	var glass: Material = m["glass"]
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	var stripe: Material = m["stripe"]
	CarKit.greenhouse(root, m, {"belt": 0.93, "roof": 1.5, "hb": 0.85, "hr": 0.72, "fz0": -1.05, "fz1": -0.42, "rz1": 0.78, "rz0": 2.0, "snow": [-0.3, 0.65]})
	for sx in [-1, 1]:
		# four round headlights
		for off in [0.5, 0.82]:
			_add(root, sx * off, 0.7, -2.3, _cyl(0.11, 0.07, 14), chrome, Vector3(PI / 2.0, 0, 0))
			_add(root, sx * off, 0.7, -2.345, _cyl(0.08, 0.04, 14), m["lens"], Vector3(PI / 2.0, 0, 0))
		# triple tail lamps each side
		for k in 3:
			_add(root, sx * (0.36 + 0.21 * k), 0.76, 2.307, _box(0.19, 0.1, 0.035), m["tail"])
		# bonnet stripes
		_top(m, -2.24, -1.06, sx * 0.15, sx * 0.29, stripe, 0.014)
	_add(root, 0, 0.62, -2.33, _box(0.5, 0.2, 0.04), ShapeKit.tmat("grille", Color(0.06, 0.06, 0.07), ShapeKit.slats(), Vector3(1, 3, 1), 0.5, 0.4))  # narrow split grille
	_add(root, 0, 0.62, -2.31, _box(0.54, 0.24, 0.03), chrome)
	_add(root, 0, 0.935, -1.75, _rbox(0.5, 0.07, 0.4, 0.03), dark)  # hood air intake
	_seams(root, m, [-0.62, 0.95])  # two doors: long, with no centre pillar
	_handles(root, m, [0.7])
	_side(m, -2.1, 2.1, 0.56, 0.6, stripe, 0.009)  # lower body stripe


# ----------------------------------------- Wagon: long roof, tailgate, rails, woodgrain
static func _wagon(root: Node3D, m: Dictionary) -> void:
	var body: Material = m["body"]
	var glass: Material = m["glass"]
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	var wood: Material = m["wood"]
	CarKit.greenhouse(root, m, {"belt": 0.93, "roof": 1.5, "hb": 0.84, "hr": 0.72, "fz0": -0.97, "fz1": -0.55, "rz1": 2.1, "rz0": 2.24, "bz": 0.0, "bz2": 1.2, "snow": [-0.3, 2.0]})
	for sx in [-1, 1]:
		_add(root, sx * 0.66, 0.68, -2.29, _rbox(0.38, 0.2, 0.08, 0.035), dark)
		_add(root, sx * 0.66, 0.68, -2.318, _box(0.32, 0.14, 0.035), m["lens"])
		_add(root, sx * 0.79, 0.72, 2.305, _box(0.1, 0.3, 0.04), m["tail"])  # tall vertical tail lamps
		_add(root, sx * 0.6, 1.555, 0.7, _box(0.03, 0.035, 2.0), dark)  # roof rails

	_side(m, -1.9, 2.05, 0.55, 0.69, wood, 0.007)  # woodgrain side panel
	_add(root, 0, 1.575, 0.2, _box(1.2, 0.022, 0.04), dark)  # roof rack crossbars
	_add(root, 0, 1.575, 1.4, _box(1.2, 0.022, 0.04), dark)
	_add(root, 0, 0.64, -2.33, _box(0.9, 0.2, 0.04), chrome)
	_add(root, 0, 0.64, -2.35, _box(0.8, 0.13, 0.03), ShapeKit.tmat("grille", Color(0.06, 0.06, 0.07), ShapeKit.slats(), Vector3(1, 3, 1), 0.5, 0.4))
	_seams(root, m, [-0.62, 0.0, 1.2])
	_handles(root, m, [-0.12, 0.88, 1.6])


# ------------------------------------------------------- shared finishing touches
## Badges, mud flaps and bumper over-riders (roof snow is part of the greenhouse).
static func _details(root: Node3D, m: Dictionary, style: String, _police: bool) -> void:
	var snow: Material = m["snow"]
	var spec: Dictionary = m["spec"]
	var chrome: Material = m["chrome"]
	if style != "buick":  # nose badge sitting on the hood lip
		_add(root, 0, CarBody.top_y(spec, -2.18, 0.0) + 0.008, -2.18, _box(0.07, 0.014, 0.07), chrome)
	if style != "pickup" and style != "plow":
		_add(root, 0, 0.73, 2.332, _box(0.09, 0.035, 0.012), chrome)  # tail badge
	if style in ["pickup", "plow", "wagon"]:
		for sx in [-1, 1]:  # mud flaps behind the rear wheels
			_add(root, sx * 0.85, 0.29, 1.96, _box(0.2, 0.2, 0.02), m["rubber"])
	if style == "buick" or style == "wagon":
		for sx in [-1, 1]:  # chrome bumper over-riders
			_add(root, sx * 0.55, 0.45, -2.44, _rbox(0.1, 0.24, 0.1, 0.04), m["chrome"])
			_add(root, sx * 0.55, 0.45, 2.44, _rbox(0.1, 0.24, 0.1, 0.04), m["chrome"])


## Wear and character (<= ~25 instances): road-salt dirt on the lower body, rust, scratches,
## readable plates, reverse lamps, ornaments, racks, plow hydraulics. Every overlay sits >= 1.5 cm off its surface.
static func _nuance(root: Node3D, m: Dictionary, style: String, police: bool, col: Color) -> void:
	var h := absi(hash(col.to_html())) % 7
	var dirt := TextureKit.dirt(0.6)
	var rust := _mc("rustspot", Color(0.45, 0.2, 0.08), 0.95)
	var scratch := _mc("scratch", Color(0.75, 0.75, 0.78), 0.4, 0.3)
	var chrome: Material = m["chrome"]
	_side(m, -2.05, 2.05, 0.34, 0.47, dirt, 0.006)  # road-salt skirt
	if not police and h % 2 == 0:
		_side(m, -2.15, 2.15, 0.485, 0.545, _mc("twotone%d" % h, col.darkened(0.4), 0.5, 0.2), 0.007)  # two-tone rocker
	for sx in [-1, 1]:
		_add(root, sx * 0.35, 0.52, 2.34, _box(0.1, 0.05, 0.02), m["white"])  # reverse lamp
	if not police and h >= 3:
		_side(m, 1.95, 2.15, 0.45, 0.6, rust, 0.012, [1])  # rust bloom behind the rear arch
		_side(m, -0.95, -0.75, 0.44, 0.54, rust, 0.012, [-1])
	if h == 1 or h == 4 or police:
		_side(m, 0.1, 0.6, 0.8, 0.812, scratch, 0.012, [-1])  # key scratch
	var pl := CharacterBuilder.label(root, "GTX-%d%d%d" % [h, (h * 7) % 10, (h * 3) % 10], Vector3(0, 0.6, 2.36), 0.1, Color(0.1, 0.1, 0.3))
	pl.outline_size = 0
	var pf := CharacterBuilder.label(root, "NY 4%d1" % h, Vector3(0, 0.47, -2.475), 0.1, Color(0.1, 0.1, 0.3))
	pf.outline_size = 0
	pf.rotation.y = PI
	if style == "pickup":
		for sx in [-1, 1]:
			_add(root, sx * 0.55, 1.545, 0.2, _box(0.03, 0.025, 1.1), m["dark"])  # roof rails
	if style == "pickup":
		_add(root, 0, 1.12, 1.02, _box(1.5, 0.05, 0.05), chrome)  # headache bar
		_add(root, 0.6, 1.0, 1.0, _box(0.5, 0.2, 0.3), _mc("toolbox", Color(0.3, 0.3, 0.33), 0.5, 0.5))  # toolbox
	if style == "plow":
		for sx in [-1, 1]:
			_add(root, sx * 0.3, 0.55, -2.46, _cyl(0.03, 0.4, 8), chrome, Vector3(PI / 2.0, 0, 0))  # hydraulic ram
		_add(root, 0, 1.52, 0.3, _cyl(0.07, 0.06, 10), _mc("beaconlens", Color(1.0, 0.8, 0.2), 0.2, 0.0, 1.2))


# --------------------------------------------- Pickup / plow truck: tall hood, short cab, bed
static func _pickup(root: Node3D, m: Dictionary, plow: bool) -> void:
	var body: Material = m["body"]
	var glass: Material = m["glass"]
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	var trim: Material = m["trim"]
	CarKit.greenhouse(root, m, {"belt": 0.95, "roof": 1.5, "hb": 0.84, "hr": 0.72, "fz0": -1.0, "fz1": -0.62, "rz1": 0.96, "rz0": 1.02, "bz": -0.08, "snow": [-0.45, 0.85]})
	for sx in [-1, 1]:
		# bed: side walls, wheel humps, tail lamps
		_add(root, sx * 0.68, 0.99, 1.5, _rbox(0.24, 0.14, 0.8, 0.07), trim)
		_add(root, sx * 0.8, 0.8, 2.305, _box(0.11, 0.2, 0.04), m["tail"])
		_add(root, sx * 0.7, 0.68, -2.31, _cyl(0.12, 0.07, 14), chrome, Vector3(PI / 2.0, 0, 0))
		_add(root, sx * 0.7, 0.68, -2.345, _cyl(0.09, 0.04, 14), m["lens"], Vector3(PI / 2.0, 0, 0))
	_add(root, 0, 0.945, 1.67, _box(1.5, 0.02, 1.12), dark)  # bedliner
	_add(root, 0, 0.965, 1.5, _box(0.9, 0.025, 0.45), m["snow"])  # drift in the bed
	_add(root, 0, 1.03, 2.27, _rbox(1.7, 0.28, 0.09, 0.04), body)  # tailgate
	_add(root, 0, 1.03, 2.325, _box(0.5, 0.05, 0.03), chrome)
	_add(root, 0, 0.66, -2.31, _box(0.95, 0.3, 0.05), chrome)  # big chrome grille
	for i in range(-3, 4):
		_add(root, i * 0.12, 0.66, -2.345, _box(0.04, 0.24, 0.03), dark)
	_add(root, 0.75, 1.3, 1.1, _cyl(0.008, 0.9, 5), chrome)  # antenna
	_seams(root, m, [-0.08, 0.98])
	_handles(root, m, [-0.25, 0.75])
	if plow:
		var blade := _mc("plowblade", Color(0.95, 0.62, 0.08), 0.45, 0.2)
		_add(root, 0, 0.5, -2.46, _box(0.34, 0.22, 0.3), dark)  # push frame
		for sx in [-1, 1]:  # V-plow: two wings meeting at the nose
			_add(root, sx * 0.5, 0.5, -2.62, _box(1.05, 0.46, 0.07), blade, Vector3(0, sx * 0.28, 0))
			_add(root, sx * 0.5, 0.74, -2.62, _box(1.0, 0.025, 0.08), m["snow"], Vector3(0, sx * 0.28, 0))  # snow on the blade
			_add(root, sx * 0.5, 0.27, -2.63, _box(1.05, 0.035, 0.09), chrome, Vector3(0, sx * 0.28, 0))  # steel cutting edge
		var salt := _mc("saltbox", Color(0.35, 0.36, 0.4), 0.6, 0.4)
		_add(root, 0, 1.12, 1.82, _box(1.15, 0.3, 0.65), salt)  # salt spreader hopper in the bed
		_add(root, 0, 1.28, 1.82, _box(1.0, 0.025, 0.5), m["snow"])
		_add(root, 0, 0.98, 2.36, _box(0.5, 0.1, 0.12), dark)  # spinner chute
		var beacon := _mc("beacon", Color(1.0, 0.6, 0.05), 0.3, 0.0, 1.6)
		_add(root, 0, 1.6, 0.3, _box(0.34, 0.14, 0.26), beacon)  # amber roof beacon
		_add(root, 0, 1.55, 0.3, _box(0.4, 0.04, 0.3), dark)


# ------------------------------------------------------------------- police kit
## White doors, gold belt stripe and shields, white boot and roof-line panels, painted on the skin.
static func _police_paint(m: Dictionary) -> void:
	var white: Material = m["white"]
	var gold := _mc("gold", Color(0.95, 0.75, 0.2), 0.4, 0.3)
	_side(m, -0.62, 1.42, 0.42, 0.84, white, 0.013)
	_side(m, -1.9, 1.9, 0.75, 0.778, gold, 0.017)
	_side(m, -0.58, -0.46, 0.6, 0.72, gold, 0.018)
	_top(m, float(m["spec"]["rz0"]) + 0.05, 2.18, -0.5, 0.5, white, 0.016)


static func _police_kit(root: Node3D, m: Dictionary) -> void:
	var white: Material = m["white"]
	var dark: Material = m["dark"]
	var chrome: Material = m["chrome"]
	var spec: Dictionary = m.get("spec", CarBody.spec("sedan"))
	for sx in [-1, 1]:
		var tag := CharacterBuilder.label(root, "POLICE", Vector3(sx * (CarBody.side_x(spec, 0.4, 0.6) + 0.025), 0.59, 0.4), 0.2, Color(0.08, 0.1, 0.25))
		tag.rotation.y = sx * PI / 2.0
		tag.outline_size = 0
		_add(root, sx * 0.55, 0.45, -2.5, _box(0.05, 0.34, 0.05), dark)  # push-bar uprights
		_add(root, sx * 0.9, 1.2, -0.62, _cyl(0.025, 0.12, 6), chrome, Vector3(PI / 2.0, 0, 0))  # A-pillar spotlight
	_add(root, 0, 0.4, -2.5, _box(1.15, 0.045, 0.045), dark)  # push bar
	_add(root, 0, 0.57, -2.51, _box(1.15, 0.04, 0.04), chrome)
	_add(root, 0, 1.56, 0.35, _box(1.1, 0.05, 0.24), dark)  # light bar base
	var dim_r := _mc("lightdimr", Color(0.45, 0.04, 0.04), 0.3)
	var dim_b := _mc("lightdimb", Color(0.04, 0.08, 0.45), 0.3)
	_add(root, -0.29, 1.62, 0.35, _box(0.42, 0.09, 0.22), dim_r)
	_add(root, 0.29, 1.62, 0.35, _box(0.42, 0.09, 0.22), dim_b)
	_add(root, 0, 1.62, 0.35, _box(0.14, 0.08, 0.2), white)  # clear centre dome
	var red := _mc("lightred", Color(1, 0.1, 0.1), 0.3, 0.0, 2.0)
	var blue := _mc("lightblue", Color(0.1, 0.2, 1.0), 0.3, 0.0, 2.0)
	var r := _add(root, -0.29, 1.625, 0.35, _box(0.44, 0.105, 0.235), red)
	r.name = "LightRed"
	var b := _add(root, 0.29, 1.625, 0.35, _box(0.44, 0.105, 0.235), blue)
	b.name = "LightBlue"


## Interior parts are collected per material and baked into one shared mesh each, so detail is cheap.
## Primitives only (box / cylinder) so their vertex formats match when merged.
static func _part(bag: Dictionary, mat: Material, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	if not bag.has(mat):
		bag[mat] = []
	bag[mat].append([CharacterBuilder.box(size), Transform3D(Basis.from_euler(rot), pos)])


static func _rod(bag: Dictionary, mat: Material, r: float, h: float, pos: Vector3, rot := Vector3.ZERO) -> void:
	if not bag.has(mat):
		bag[mat] = []
	bag[mat].append([_cyl(r, h, 8), Transform3D(Basis.from_euler(rot), pos)])


static func _bake(parent: Node3D, bag: Dictionary, key: String) -> void:
	var n := 0
	for mat: Material in bag:
		var k := "int%s|%d" % [key, n]
		if not _mesh_cache.has(k):
			var st := SurfaceTool.new()
			for p: Array in bag[mat]:
				st.append_from(p[0], 0, p[1])
			_mesh_cache[k] = st.commit()
		CharacterBuilder.mesh(parent, _mesh_cache[k], Vector3.ZERO, mat).set_meta("crash_skip", true)   # cabin: never deforms
		n += 1


## US layout: the driver sits on the LEFT (-X, the car faces -Z), the steering
## wheel is in front of that seat and the passenger seat is on the right.
## Adds seats, dash, a spinning wheel ("SteeringWheel") and the radio display.
## seed picks the per-car extras (upholstery, dice, coffee, freshener).
static func _interior(root: Node3D, police: bool, style := "sedan", seed := 0) -> void:
	var tone := seed % 3
	var seat := ShapeKit.tmat("seat%d" % tone, [Color(0.26, 0.23, 0.22), Color(0.36, 0.11, 0.1), Color(0.45, 0.34, 0.22)][tone], ShapeKit.weave(), Vector3(6, 6, 6), 0.95)
	var seam := _mc("seam", Color(0.07, 0.06, 0.055), 0.9)
	var dash := _mc("intdash", Color(0.12, 0.12, 0.14), 0.8)
	var panel := ShapeKit.tmat("panel", Color(0.2, 0.19, 0.2), ShapeKit.weave(), Vector3(4, 4, 4), 0.85)
	var floorm := _mc("floor", Color(0.08, 0.08, 0.09), 0.95)
	var mat := _mc("floormat", Color(0.17, 0.05, 0.05), 1.0)
	var chrome := _mc("intchrome", Color(0.7, 0.7, 0.74), 0.25, 0.8)
	var lit := _mc("gauges", Color(0.9, 0.7, 0.3), 0.4, 0.0, 0.5)
	var needle := _mc("needle", Color(1.0, 0.15, 0.05), 0.4, 0.0, 1.6)
	var muscle := style == "muscle"
	var bench := style != "pickup" and style != "plow"  # a pickup has no rear bench: the bed sits there
	# the muscle car's screen is raked far back: dash and mirror move inboard to stay under the glass
	var dz := 0.12 if muscle else 0.0
	var dy := -0.05 if muscle else 0.0
	var dice := not police and seed % 4 == 0
	var coffee := police or (seed >> 3) % 3 == 0
	var bag := {}
	for sx in [-0.45, 0.45]:
		_part(bag, seat, Vector3(0.44, 0.12, 0.5), Vector3(sx, 0.45, 0.25))
		_part(bag, seat, Vector3(0.38, 0.56, 0.1), Vector3(sx, 0.75, 0.55))
		for e in [-1, 1]:
			_part(bag, seat, Vector3(0.07, 0.16, 0.5), Vector3(sx + e * 0.22, 0.47, 0.25))  # thigh bolsters
			_part(bag, seat, Vector3(0.08, 0.54, 0.16), Vector3(sx + e * 0.215, 0.74, 0.53))  # back bolsters
			_part(bag, seam, Vector3(0.012, 0.012, 0.46), Vector3(sx + e * 0.09, 0.515, 0.23))
			_part(bag, seam, Vector3(0.012, 0.46, 0.012), Vector3(sx + e * 0.09, 0.75, 0.606))  # stitched back, seen from behind
			_part(bag, chrome, Vector3(0.022, 0.08, 0.022), Vector3(sx + e * 0.07, 1.06, 0.57))  # headrest posts
		_part(bag, seat, Vector3(0.28, 0.14, 0.11), Vector3(sx, 1.14, 0.57))
		_part(bag, seam, Vector3(0.3, 0.012, 0.012), Vector3(sx, 0.98, 0.606))
		_part(bag, mat, Vector3(0.5, 0.012, 0.44), Vector3(sx, 0.389, -0.3))
	# dashboard: body, padded lip, vents, glovebox, gauge binnacle, radio stack
	_part(bag, dash, Vector3(1.54, 0.22, 0.34), Vector3(0, 0.88 + dy, -0.69 + dz))
	_part(bag, seam, Vector3(1.54, 0.035, 0.05), Vector3(0, 0.985 + dy, -0.53 + dz))
	for x in [-0.7, -0.16, 0.26, 0.7]:
		_part(bag, seam, Vector3(0.11, 0.05, 0.02), Vector3(x, 0.93 + dy, -0.512 + dz))
	_part(bag, chrome, Vector3(0.09, 0.014, 0.012), Vector3(0.48, 0.86 + dy, -0.51 + dz))
	_part(bag, dash, Vector3(0.36, 0.16, 0.09), Vector3(-0.45, 1.05 + dy, -0.585 + dz))
	_part(bag, lit, Vector3(0.3, 0.08, 0.02), Vector3(-0.45, 1.07 + dy, -0.532 + dz))
	for x in [-0.52, -0.38]:
		_rod(bag, seam, 0.036, 0.008, Vector3(x, 1.07 + dy, -0.507 + dz), Vector3(PI / 2.0, 0, 0))
		_part(bag, needle, Vector3(0.008, 0.038, 0.006), Vector3(x + 0.009, 1.08 + dy, -0.494 + dz), Vector3(0, 0, -0.8 if x < -0.45 else 0.6))
	for x in [-0.14, 0.24]:
		_rod(bag, chrome, 0.018, 0.035, Vector3(x, 1.0 + dy, -0.505 + dz), Vector3(PI / 2.0, 0, 0))  # radio knobs
	_part(bag, dash, Vector3(0.44, 0.1, 0.04), Vector3(0.05, 1.0 + dy, -0.535 + dz))
	_part(bag, dash, Vector3(0.24, 0.3, 0.18), Vector3(0, 0.68, -0.45))
	# centre console, shifter, cup holders, pedals, column
	_part(bag, dash, Vector3(0.22, 0.18, 0.74), Vector3(0, 0.55, 0.0))
	_part(bag, seat, Vector3(0.18, 0.06, 0.24), Vector3(0, 0.67, 0.36))  # lid / armrest
	_rod(bag, chrome, 0.016, 0.18, Vector3(0, 0.72, -0.16), Vector3(-0.25, 0, 0))
	_part(bag, seam, Vector3(0.06, 0.05, 0.06), Vector3(0, 0.82, -0.185))
	for x in [-0.56, -0.45, -0.33]:
		_part(bag, chrome, Vector3(0.06 if x < -0.5 else 0.075, 0.11, 0.02), Vector3(x, 0.47, -0.68), Vector3(-0.5, 0, 0))
	_rod(bag, dash, 0.025, 0.34, Vector3(-0.45, 0.93, -0.47), Vector3(1.2, 0, 0))
	if coffee:
		var cup := _mc("cup", Color(0.9, 0.87, 0.8), 0.7)
		_rod(bag, cup, 0.038, 0.11, Vector3(0, 0.695, 0.09))
		_rod(bag, seam, 0.041, 0.018, Vector3(0, 0.759, 0.09))
	# floor, door cards with armrests, handles and speakers
	_part(bag, floorm, Vector3(1.6, 0.04, 2.7), Vector3(0, 0.36, 0.5))
	for sx in [-1, 1]:
		_part(bag, panel, Vector3(0.04, 0.4, 1.9), Vector3(sx * 0.8, 0.72, 0.4))
		_part(bag, seat, Vector3(0.08, 0.07, 0.7), Vector3(sx * 0.745, 0.74, 0.2))
		_part(bag, chrome, Vector3(0.025, 0.025, 0.13), Vector3(sx * 0.768, 0.85, -0.12))
		_part(bag, seam, Vector3(0.02, 0.16, 0.22), Vector3(sx * 0.773, 0.63, -0.38))
		_part(bag, chrome, Vector3(0.02, 0.015, 1.7), Vector3(sx * 0.775, 0.915, 0.42))
	if bench:
		_part(bag, seat, Vector3(1.5, 0.12, 0.5), Vector3(0, 0.45, 1.15))
		_part(bag, seat, Vector3(1.5, 0.6, 0.1), Vector3(0, 0.8, 1.45))
		for x in [-0.25, 0.25]:
			_part(bag, seam, Vector3(0.014, 0.5, 0.012), Vector3(x, 0.82, 1.394))
		for x in [-0.48, 0.48]:
			_part(bag, seat, Vector3(0.24, 0.09, 0.09), Vector3(x, 1.12, 1.45))
		if style != "wagon":  # parcel shelf with speakers under the rear window
			_part(bag, panel, Vector3(1.2, 0.03, 0.16), Vector3(0, 0.972, 1.57))
			for x in [-0.4, 0.4]:
				_rod(bag, seam, 0.065, 0.014, Vector3(x, 0.996, 1.57))
	# rear-view mirror on its stalk, with dice or an air freshener
	var mz := -0.1 if muscle else -0.55
	var my := 1.33 if muscle else 1.38
	_part(bag, dash, Vector3(0.22, 0.06, 0.04), Vector3(0, my, mz))
	_part(bag, dash, Vector3(0.02, 0.05, 0.02), Vector3(0, my + 0.045, mz))
	_part(bag, chrome, Vector3(0.19, 0.04, 0.008), Vector3(0, my, mz + 0.026))
	if dice:
		var fuzz := _mc("dice", Color(0.95, 0.95, 0.92), 1.0)
		for e in [-1, 1]:
			var drop := 0.14 if e < 0 else 0.17
			var p := Vector3(e * 0.045, my - drop, mz + 0.04)
			_part(bag, seam, Vector3(0.006, drop - 0.03, 0.006), Vector3(p.x, my - drop * 0.5, p.z))
			_part(bag, fuzz, Vector3(0.055, 0.055, 0.055), p, Vector3(0, e * 0.4, e * 0.25))
			_part(bag, seam, Vector3(0.012, 0.012, 0.075), p, Vector3(0, e * 0.4, e * 0.25))  # pips front and back
	else:
		var fc := (seed >> 5) % 3
		var fresh := _mc("freshener%d" % fc, [Color(0.2, 0.8, 0.3), Color(0.95, 0.8, 0.1), Color(0.9, 0.3, 0.6)][fc], 0.6)
		_part(bag, seam, Vector3(0.006, 0.06, 0.006), Vector3(0.05, my - 0.05, mz + 0.035))
		_part(bag, fresh, Vector3(0.05, 0.09, 0.01), Vector3(0.05, my - 0.12, mz + 0.035))
	_bake(root, bag, "%s|%d|%s%s%s%d" % [style, tone, police, dice, coffee, (seed >> 5) % 3])
	if style == "muscle":
		dy += 0.07   # clear of the raked cowl so 101.7 stays readable
	var radio := _add(root, 0.05, 1.0 + dy, -0.51 + dz, _box(0.3, 0.08, 0.03), _mc("radioscreen", Color(0.2, 0.9, 0.5), 0.3, 0.0, 0.6))
	radio.name = "RadioDisplay"
	var lab := CharacterBuilder.label(root, "101.7", Vector3(0.05, 1.0 + dy, -0.484 + dz), 0.075, Color(0, 0.15, 0.05))
	lab.outline_size = 0
	lab.name = "RadioLabel"
	var pivot := Node3D.new()
	pivot.name = "SteeringWheel"
	pivot.position = Vector3(-0.45, 1.0, -0.38)
	pivot.rotation.x = -0.45
	root.add_child(pivot)
	if not _mesh_cache.has("wheelrim"):
		var rim := TorusMesh.new()
		rim.inner_radius = 0.135
		rim.outer_radius = 0.175
		rim.rings = 24
		rim.ring_segments = 8
		_mesh_cache["wheelrim"] = rim
	CharacterBuilder.mesh(pivot, _mesh_cache["wheelrim"], Vector3.ZERO, _mc("wheelrim", Color(0.08, 0.08, 0.08), 0.6), Vector3(PI / 2.0, 0, 0))
	var spk := {}
	for a in [PI / 2.0, -PI / 2.0, PI]:  # left, right and bottom spokes
		_part(spk, chrome, Vector3(0.028, 0.14, 0.018), Vector3(-sin(a) * 0.075, cos(a) * 0.075, 0), Vector3(0, 0, a))
	_rod(spk, dash, 0.05, 0.04, Vector3.ZERO, Vector3(PI / 2.0, 0, 0))  # horn pad
	_part(spk, needle, Vector3(0.04, 0.04, 0.046), Vector3(0, 0.154, 0))  # top marker
	_bake(pivot, spk, "spokes")
