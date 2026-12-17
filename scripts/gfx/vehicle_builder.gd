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


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var k := "b%.3f,%.3f,%.3f" % [x, y, z]
	if not _mesh_cache.has(k):
		_mesh_cache[k] = CharacterBuilder.box(Vector3(x, y, z))
	return _mesh_cache[k]


static func _cyl(r: float, h: float, seg := 16) -> CylinderMesh:
	var k := "c%.3f,%.3f,%d" % [r, h, seg]
	if not _mesh_cache.has(k):
		_mesh_cache[k] = CharacterBuilder.cyl(r, r, h, seg)
	return _mesh_cache[k]


static func _add(parent: Node3D, x: float, y: float, z: float, mesh: Mesh, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return CharacterBuilder.mesh(parent, mesh, Vector3(x, y, z), mat, rot)



## Body styles share one footprint (1.9 x 4.7 m), roof height and seat positions, so handling,
## seating and the cabin checks are identical. Only the silhouette and details differ.
const STYLES := ["sedan", "buick", "cutlass", "wagon"]
## Multiplayer car slot -> style, so the same car looks the same on every client.
const FREE_ROAM_STYLES := ["buick", "cutlass", "sedan", "wagon", "sedan", "buick", "wagon", "cutlass"]


static func style_for_slot(slot: int) -> String:
	return FREE_ROAM_STYLES[slot % FREE_ROAM_STYLES.size()]


## Kept for older call sites: the generic sedan.
static func build_sedan(body_color: Color, police := false) -> Node3D:
	return build("sedan", body_color, police)


## Faces -Z. style: sedan, buick (formal four-door), cutlass (two-door fastback), wagon.
static func build(style: String, body_color: Color, police := false) -> Node3D:
	if not STYLES.has(style):
		style = "sedan"
	var root := Node3D.new()
	var key := "%s%s%s" % [body_color.to_html(), "p" if police else "", style]
	var m := {
		"body": _mc("body" + key, body_color, 0.4, 0.3),
		"trim": _mc("trim" + key, body_color.darkened(0.35), 0.55, 0.2),
		"vinyl": _mc("vinyl" + key, body_color.darkened(0.45), 0.85),
		"glass": _mc("glass", Color(0.1, 0.14, 0.2, 0.5), 0.1, 0.0, 0.0, true),
		"chrome": _mc("chrome", Color(0.85, 0.87, 0.9), 0.2, 0.8),
		"rubber": _mc("rubber", Color(0.05, 0.05, 0.05), 0.9),
		"dark": _mc("dark", Color(0.03, 0.03, 0.035), 0.8),
		"lens": _mc("headlens", Color(1.0, 0.95, 0.7), 0.15, 0.0, 0.6),
		"amber": _mc("amber", Color(1.0, 0.55, 0.1), 0.3, 0.0, 0.4),
		"tail": _mc("tail", Color(0.8, 0.05, 0.05), 0.3, 0.0, 0.6),
		"plate": _mc("plate", Color(0.9, 0.9, 0.8), 0.6),
		"wood": _mc("wood", Color(0.42, 0.27, 0.14), 0.7),
		"stripe": _mc("stripe", Color(0.93, 0.9, 0.8), 0.5),
	}
	_base(root, m, style)
	match style:
		"buick":
			_buick(root, m)
		"cutlass":
			_cutlass(root, m)
		"wagon":
			_wagon(root, m)
		_:
			_sedan(root, m)
	_wheels(root, m, style)
	_interior(root, police)
	if police:
		_police_kit(root, m)
	return root


# ----------------------------------------------------------------- shared parts
static func _base(root: Node3D, m: Dictionary, style: String) -> void:
	var body: Material = m["body"]
	var dark: Material = m["dark"]
	var chrome: Material = m["chrome"]
	var rubber: Material = m["rubber"]
	var plate: Material = m["plate"]
	_add(root, 0, 0.55, 0, _box(1.88, 0.42, 4.6), body)
	_add(root, 0, 0.32, 0, _box(1.84, 0.1, 3.5), dark)
	_add(root, 0, 0.84, -0.1, _box(1.86, 0.14, 4.4), body)
	# bumpers, plates, exhaust (the Buick wears heavier chrome, the Cutlass a body-colour nose)
	var heavy := style == "buick"
	_add(root, 0, 0.42, -2.38, _box(1.96, 0.2 if heavy else 0.16, 0.16 if heavy else 0.14), chrome)
	_add(root, 0, 0.42, 2.38, _box(1.96, 0.2 if heavy else 0.16, 0.16 if heavy else 0.14), chrome)
	_add(root, 0, 0.3, -2.4, _box(1.7, 0.06, 0.06), rubber)
	_add(root, 0, 0.3, 2.4, _box(1.7, 0.06, 0.06), rubber)
	_add(root, 0, 0.52, -2.4, _box(0.46, 0.12, 0.02), plate)
	_add(root, 0, 0.6, 2.4, _box(0.46, 0.12, 0.02), plate)
	_add(root, 0.5, 0.26, 2.42, _cyl(0.04, 0.2, 8), chrome, Vector3(PI / 2.0, 0, 0))
	for sx in [-1, 1]:
		_add(root, sx * 0.945, 0.72, 0.1, _box(0.012, 0.035, 3.6), chrome)
		_add(root, sx * 1.0, 1.02, -0.7, _box(0.1, 0.1, 0.16), m["trim"])
		_add(root, sx * 0.93, 1.0, -0.68, _box(0.12, 0.03, 0.03), dark)
		_add(root, sx * 0.84, 0.5, -2.34, _box(0.12, 0.08, 0.04), m["amber"])


static func _wheels(root: Node3D, m: Dictionary, style: String) -> void:
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	var sporty := style == "cutlass"
	for sx in [-1, 1]:
		for sz in [-1.4, 1.5]:
			_add(root, sx * 0.935, 0.38, sz, _cyl(0.38, 0.03), dark, Vector3(0, 0, PI / 2.0))
			var w := Node3D.new()
			w.name = "Wheel"
			w.position = Vector3(sx * 0.93, 0.34, sz)
			root.add_child(w)
			_add(w, 0, 0, 0, _cyl(0.34, 0.24, 18), m["rubber"], Vector3(0, 0, PI / 2.0))
			if sporty:
				# rally wheel: chrome rim, dark face, small centre cap
				_add(w, sx * 0.125, 0, 0, _cyl(0.24, 0.03, 14), chrome, Vector3(0, 0, PI / 2.0))
				_add(w, sx * 0.14, 0, 0, _cyl(0.19, 0.03, 14), dark, Vector3(0, 0, PI / 2.0))
				_add(w, sx * 0.155, 0, 0, _cyl(0.06, 0.03, 8), chrome, Vector3(0, 0, PI / 2.0))
			else:
				_add(w, sx * 0.125, 0, 0, _cyl(0.2, 0.03, 12), chrome, Vector3(0, 0, PI / 2.0))
				_add(w, sx * 0.14, 0, 0, _cyl(0.05, 0.03, 8), dark, Vector3(0, 0, PI / 2.0))


## Door handles, door seams and the side glass pillar details differ per body, see styles.
static func _handles(root: Node3D, m: Dictionary, zs: Array) -> void:
	for sx in [-1, 1]:
		for z in zs:
			_add(root, sx * 0.955, 0.86, z, _box(0.02, 0.04, 0.16), m["chrome"])


static func _seams(root: Node3D, m: Dictionary, zs: Array) -> void:
	for sx in [-1, 1]:
		for z in zs:
			_add(root, sx * 0.945, 0.7, z, _box(0.012, 0.42, 0.02), m["dark"])


# ------------------------------------------------------------------ generic sedan
static func _sedan(root: Node3D, m: Dictionary) -> void:
	var body: Material = m["body"]
	var glass: Material = m["glass"]
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	_add(root, 0, 0.92, -1.6, _box(1.7, 0.06, 1.5), body)
	_add(root, 0, 0.94, 1.85, _box(1.7, 0.06, 1.0), body)
	_add(root, 0, 1.2, -0.75, _box(1.6, 0.7, 0.05), glass, Vector3(0.6, 0, 0))
	_add(root, 0, 1.2, 1.5, _box(1.5, 0.7, 0.05), glass, Vector3(-0.62, 0, 0))
	_add(root, 0, 1.5, 0.35, _box(1.66, 0.06, 1.8), body)
	for sx in [-1, 1]:
		_add(root, sx * 0.84, 1.18, 0.55, _box(0.04, 0.5, 1.5), glass)
		_add(root, sx * 0.84, 1.18, -0.32, _box(0.04, 0.5, 0.6), glass)
		_add(root, sx * 0.84, 1.2, 0.06, _box(0.07, 0.56, 0.1), m["trim"])
		_add(root, sx * 0.84, 1.2, 1.35, _box(0.07, 0.56, 0.22), body, Vector3(0.5, 0, 0))
		_add(root, sx * 0.82, 1.2, -0.62, _box(0.07, 0.6, 0.07), m["trim"], Vector3(0.6, 0, 0))
		_add(root, sx * 0.66, 0.68, -2.31, _box(0.38, 0.24, 0.07), chrome)
		_add(root, sx * 0.66, 0.68, -2.35, _box(0.3, 0.17, 0.04), m["lens"])
		_add(root, sx * 0.62, 0.76, 2.31, _box(0.52, 0.16, 0.06), m["tail"])
		_add(root, sx * 0.9, 0.76, 2.3, _box(0.08, 0.14, 0.06), m["tail"])
	_add(root, 0, 0.64, -2.33, _box(0.9, 0.2, 0.04), chrome)
	_add(root, 0, 0.64, -2.35, _box(0.8, 0.13, 0.03), dark)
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
	_add(root, 0, 0.93, -1.45, _box(1.76, 0.07, 1.7), body)  # long hood
	_add(root, 0, 0.95, 1.8, _box(1.76, 0.07, 1.15), body)  # long flat trunk
	_add(root, 0, 1.18, -0.8, _box(1.6, 0.66, 0.05), glass, Vector3(0.5, 0, 0))
	_add(root, 0, 1.2, 1.62, _box(1.5, 0.62, 0.05), glass, Vector3(-0.3, 0, 0))  # near-upright rear glass
	_add(root, 0, 1.5, 0.4, _box(1.68, 0.06, 1.92), vinyl)  # padded vinyl roof
	for sx in [-1, 1]:
		_add(root, sx * 0.84, 1.18, 0.62, _box(0.04, 0.46, 1.2), glass)
		_add(root, sx * 0.84, 1.18, -0.32, _box(0.04, 0.46, 0.6), glass)
		_add(root, sx * 0.84, 1.2, 0.0, _box(0.08, 0.54, 0.12), vinyl)  # B pillar
		_add(root, sx * 0.85, 1.2, 1.4, _box(0.08, 0.56, 0.4), vinyl)  # wide formal C pillar
		_add(root, sx * 0.85, 1.22, 1.4, _box(0.03, 0.14, 0.14), glass)  # small opera window
		_add(root, sx * 0.82, 1.2, -0.64, _box(0.07, 0.6, 0.07), vinyl, Vector3(0.5, 0, 0))
		# stacked rectangular headlights
		_add(root, sx * 0.7, 0.8, -2.3, _box(0.32, 0.12, 0.07), chrome)
		_add(root, sx * 0.7, 0.8, -2.34, _box(0.26, 0.08, 0.04), m["lens"])
		_add(root, sx * 0.7, 0.62, -2.3, _box(0.32, 0.12, 0.07), chrome)
		_add(root, sx * 0.7, 0.62, -2.34, _box(0.26, 0.08, 0.04), m["lens"])
		_add(root, sx * 0.8, 0.77, 2.28, _box(0.38, 0.2, 0.06), m["tail"])
		_add(root, sx * 0.945, 0.9, 0.1, _box(0.012, 0.06, 3.8), chrome)  # second chrome strip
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
	_add(root, 0, 0.93, -1.48, _box(1.74, 0.07, 1.75), body)  # long sloping hood
	_add(root, 0, 0.95, 2.1, _box(1.74, 0.07, 0.45), body)  # short deck
	_add(root, 0, 1.18, -0.8, _box(1.6, 0.68, 0.05), glass, Vector3(0.66, 0, 0))  # raked screen
	_add(root, 0, 1.2, 1.5, _box(1.5, 1.2, 0.05), glass, Vector3(-1.05, 0, 0))  # fastback glass
	_add(root, 0, 1.5, 0.15, _box(1.64, 0.06, 1.35), body)  # short roof
	for sx in [-1, 1]:
		_add(root, sx * 0.84, 1.18, 0.15, _box(0.04, 0.5, 1.5), glass)  # one long hardtop window
		_add(root, sx * 0.85, 1.22, 1.45, _box(0.08, 1.23, 0.1), body, Vector3(-1.1, 0, 0))  # sail edge follows the fastback
		_add(root, sx * 0.82, 1.2, -0.66, _box(0.07, 0.6, 0.07), m["trim"], Vector3(0.7, 0, 0))
		# four round headlights
		for off in [0.5, 0.82]:
			_add(root, sx * off, 0.7, -2.3, _cyl(0.11, 0.07, 14), chrome, Vector3(PI / 2.0, 0, 0))
			_add(root, sx * off, 0.7, -2.345, _cyl(0.08, 0.04, 14), m["lens"], Vector3(PI / 2.0, 0, 0))
		# triple tail lamps each side
		for k in 3:
			_add(root, sx * (0.38 + 0.26 * k), 0.78, 2.32, _box(0.22, 0.14, 0.05), m["tail"])
		# bonnet stripes
		_add(root, sx * 0.22, 0.97, -1.45, _box(0.14, 0.008, 1.6), stripe)
	_add(root, 0, 0.62, -2.33, _box(0.5, 0.2, 0.04), dark)  # narrow split grille
	_add(root, 0, 0.62, -2.31, _box(0.54, 0.24, 0.03), chrome)
	_add(root, 0, 0.95, -1.9, _box(0.5, 0.05, 0.4), dark)  # hood air intake
	_seams(root, m, [-0.62, 0.95])  # two doors: long, with no centre pillar
	_handles(root, m, [0.7])
	for sx in [-1, 1]:
		_add(root, sx * 0.945, 0.58, 0.15, _box(0.012, 0.035, 3.4), stripe)  # lower body stripe


# ----------------------------------------- Wagon: long roof, tailgate, rails, woodgrain
static func _wagon(root: Node3D, m: Dictionary) -> void:
	var body: Material = m["body"]
	var glass: Material = m["glass"]
	var chrome: Material = m["chrome"]
	var dark: Material = m["dark"]
	var wood: Material = m["wood"]
	_add(root, 0, 0.92, -1.62, _box(1.7, 0.06, 1.46), body)
	_add(root, 0, 1.2, -0.78, _box(1.6, 0.68, 0.05), glass, Vector3(0.58, 0, 0))
	_add(root, 0, 1.5, 0.72, _box(1.66, 0.06, 2.55), body)  # roof runs to the tail
	_add(root, 0, 1.18, 2.21, _box(1.5, 0.56, 0.04), glass, Vector3(-0.1, 0, 0))  # tailgate glass
	_add(root, 0, 0.95, 2.2, _box(1.72, 0.2, 0.18), body)  # vertical tailgate panel
	_add(root, 0, 1.5, 2.2, _box(1.66, 0.12, 0.2), body)  # rear header
	for sx in [-1, 1]:
		_add(root, sx * 0.84, 1.18, 0.65, _box(0.04, 0.5, 1.3), glass)
		_add(root, sx * 0.84, 1.18, 1.75, _box(0.04, 0.46, 0.8), glass)  # extra rear windows
		_add(root, sx * 0.84, 1.18, -0.32, _box(0.04, 0.5, 0.6), glass)
		_add(root, sx * 0.84, 1.2, 0.0, _box(0.07, 0.56, 0.1), m["trim"])
		_add(root, sx * 0.84, 1.2, 1.2, _box(0.07, 0.56, 0.1), m["trim"])
		_add(root, sx * 0.84, 1.2, 2.18, _box(0.07, 0.56, 0.1), body)  # D pillar
		_add(root, sx * 0.82, 1.2, -0.64, _box(0.07, 0.6, 0.07), m["trim"], Vector3(0.6, 0, 0))
		_add(root, sx * 0.66, 0.68, -2.31, _box(0.38, 0.24, 0.07), chrome)
		_add(root, sx * 0.66, 0.68, -2.35, _box(0.3, 0.17, 0.04), m["lens"])
		_add(root, sx * 0.93, 0.84, 2.3, _box(0.1, 0.42, 0.06), m["tail"])  # tall vertical tail lamps
		_add(root, sx * 0.6, 1.57, 0.7, _box(0.05, 0.06, 2.2), dark)  # roof rails
		_add(root, sx * 0.947, 0.66, 0.2, _box(0.012, 0.2, 3.2), wood)  # woodgrain side panel
		_add(root, sx * 0.946, 0.66, 0.2, _box(0.012, 0.03, 3.3), dark)
	_add(root, 0, 1.58, 0.2, _box(1.3, 0.04, 0.06), dark)  # roof rack crossbars
	_add(root, 0, 1.58, 1.4, _box(1.3, 0.04, 0.06), dark)
	_add(root, 0, 0.64, -2.33, _box(0.9, 0.2, 0.04), chrome)
	_add(root, 0, 0.64, -2.35, _box(0.8, 0.13, 0.03), dark)
	_seams(root, m, [-0.62, 0.0, 1.2])
	_handles(root, m, [-0.12, 0.88, 1.6])


# ------------------------------------------------------------------- police kit
static func _police_kit(root: Node3D, m: Dictionary) -> void:
	var white := _mc("white", Color(0.93, 0.93, 0.95), 0.5)
	var dark: Material = m["dark"]
	for sx in [-1, 1]:
		_add(root, sx * 0.955, 0.66, 0.5, _box(0.02, 0.36, 1.5), white)
		var tag := CharacterBuilder.label(root, "POLICE", Vector3(sx * 0.975, 0.66, 0.5), 0.2, Color(0.1, 0.12, 0.2))
		tag.rotation.y = sx * PI / 2.0
		tag.outline_size = 0
	_add(root, 0, 0.62, 2.0, _box(1.7, 0.04, 0.6), white)
	_add(root, 0, 0.5, -2.44, _box(1.3, 0.3, 0.05), dark)
	_add(root, 0, 1.54, 0.35, _box(1.1, 0.07, 0.34), dark)
	var red := _mc("lightred", Color(1, 0.1, 0.1), 0.3, 0.0, 2.0)
	var blue := _mc("lightblue", Color(0.1, 0.2, 1.0), 0.3, 0.0, 2.0)
	var r := _add(root, -0.3, 1.6, 0.35, _box(0.4, 0.14, 0.3), red)
	r.name = "LightRed"
	var b := _add(root, 0.3, 1.6, 0.35, _box(0.4, 0.14, 0.3), blue)
	b.name = "LightBlue"


## US layout: the driver sits on the LEFT (-X, the car faces -Z), the steering
## wheel is in front of that seat and the passenger seat is on the right.
## Adds seats, dash, a spinning wheel ("SteeringWheel") and the radio display.
static func _interior(root: Node3D, police: bool) -> void:
	var seat := _m(Color(0.22, 0.2, 0.2), 0.9)
	var dash := _m(Color(0.12, 0.12, 0.14), 0.8)
	for sx in [-0.45, 0.45]:
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.5, 0.12, 0.5)), Vector3(sx, 0.45, 0.25), seat)
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.5, 0.6, 0.12)), Vector3(sx, 0.75, 0.55), seat)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.6, 0.3, 0.4)), Vector3(0, 0.98, -0.72), dash)
	var radio := CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.34, 0.1, 0.04)), Vector3(0.05, 1.0, -0.51), _m(Color(0.2, 0.9, 0.5), 0.3))
	radio.name = "RadioDisplay"
	var lab := CharacterBuilder.label(root, "101.7", Vector3(0.05, 1.0, -0.485), 0.1, Color(0, 0.15, 0.05))
	lab.outline_size = 0
	lab.name = "RadioLabel"
	# floor, door panels, headrests, rear bench, rear-view mirror, steering column
	var cloth := _mc("seatcloth", Color(0.22, 0.2, 0.2), 0.9)
	var panel := _mc("doorpanel", Color(0.16, 0.15, 0.16), 0.85)
	_add(root, 0, 0.36, 0.5, _box(1.6, 0.04, 2.7), _mc("floor", Color(0.08, 0.08, 0.09), 0.95))
	for sx in [-1, 1]:
		_add(root, sx * 0.8, 0.72, 0.4, _box(0.04, 0.4, 1.9), panel)
	for sx in [-0.45, 0.45]:
		_add(root, sx, 1.1, 0.57, _box(0.3, 0.16, 0.08), cloth)
	_add(root, 0, 0.45, 1.15, _box(1.5, 0.12, 0.5), cloth)
	_add(root, 0, 0.8, 1.45, _box(1.5, 0.6, 0.1), cloth)
	_add(root, 0, 0.55, 0.1, _box(0.2, 0.18, 0.7), dash)  # centre console
	_add(root, 0, 1.38, -0.55, _box(0.22, 0.06, 0.04), dash)  # rear-view mirror
	_add(root, -0.45, 0.92, -0.45, _cyl(0.02, 0.3, 6), dash, Vector3(0.9, 0, 0))
	var pivot := Node3D.new()
	pivot.name = "SteeringWheel"
	pivot.position = Vector3(-0.45, 1.0, -0.38)
	pivot.rotation.x = -0.45
	root.add_child(pivot)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.13
	rim.outer_radius = 0.18
	CharacterBuilder.mesh(pivot, rim, Vector3.ZERO, _m(Color(0.08, 0.08, 0.08), 0.6), Vector3(PI / 2.0, 0, 0))
	CharacterBuilder.mesh(pivot, CharacterBuilder.box(Vector3(0.3, 0.03, 0.03)), Vector3.ZERO, _m(Color(0.6, 0.6, 0.65), 0.4))
	CharacterBuilder.mesh(pivot, CharacterBuilder.box(Vector3(0.05, 0.05, 0.05)), Vector3(0, 0.15, 0), _m(Color(0.9, 0.2, 0.2), 0.4))  # top marker
