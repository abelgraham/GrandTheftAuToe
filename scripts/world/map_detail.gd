class_name MapDetail
extends RefCounted
## Service lane, parking lots, signs and landmarks near the new shops.
## Use the world collision builder so online and offline share solid street furniture.

static var _mats := {}


static func _m(c: Color, emissive := 0.0) -> StandardMaterial3D:
	var k := "%s_%s" % [c.to_html(true), emissive]
	if not _mats.has(k):
		var m := CharacterBuilder.mat(c, 0.85, emissive > 0.0)
		if emissive > 0.0:
			m.emission_energy_multiplier = emissive
		_mats[k] = m
	return _mats[k]


static func _flat(parent: Node3D, x: float, z: float, w: float, d: float, c: Color, y := 0.13) -> void:
	CharacterBuilder.mesh(parent, CharacterBuilder.box(Vector3(w, 0.02, d)), Vector3(x, y, z), _m(c))


static func _ground_text(parent: Node3D, text: String, x: float, z: float, size: float, c: Color, yaw := 0.0) -> void:
	var l := CharacterBuilder.label(parent, text, Vector3(x, 0.16, z), size, c)
	l.outline_size = 0
	l.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI / 2.0)


static func _sign(world: Node3D, parent: Node3D, text: String, x: float, z: float, yaw: float, col := Color(0.1, 0.35, 0.6)) -> void:
	world._collider(Vector3(x, 1.2, z), Vector3(0.08, 2.4, 0.08))
	var root := Node3D.new()
	root.position = Vector3(x, 0, z)
	root.rotation.y = yaw
	parent.add_child(root)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.08, 2.4, 0.08)), Vector3(0, 1.2, 0), _m(Color(0.3, 0.3, 0.33)))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(maxf(1.5, text.length() * 0.17 + 0.28), 0.55, 0.05)), Vector3(0, 2.3, 0), _m(col))
	for side in [-1.0, 1.0]:
		var l := CharacterBuilder.label(root, text, Vector3(0, 2.3, 0.04 * side), 0.2, Color(1, 1, 1))
		l.outline_size = 0
		l.rotation.y = 0.0 if side > 0 else PI


static func _lamp(world: Node3D, parent: Node3D, x: float, z: float) -> void:
	world._collider(Vector3(x, 2.0, z), Vector3(0.18, 4.0, 0.18))
	CharacterBuilder.mesh(parent, CharacterBuilder.cyl(0.06, 0.09, 4.0, 6), Vector3(x, 2.0, z), _m(Color(0.2, 0.2, 0.24)))
	CharacterBuilder.mesh(parent, CharacterBuilder.sphere(0.24), Vector3(x, 4.05, z), _m(Color(1.0, 0.85, 0.55), 2.0))


static func _bench(world: Node3D, parent: Node3D, x: float, z: float, yaw: float) -> void:
	world._collider(Vector3(x, 0.55, z), Vector3(1.6, 0.88, 0.5)).rotation.y = yaw
	var r := Node3D.new()
	r.position = Vector3(x, 0.11, z)
	r.rotation.y = yaw
	parent.add_child(r)
	var wood := _m(Color(0.45, 0.3, 0.18))
	CharacterBuilder.mesh(r, CharacterBuilder.box(Vector3(1.6, 0.08, 0.45)), Vector3(0, 0.5, 0), wood)
	CharacterBuilder.mesh(r, CharacterBuilder.box(Vector3(1.6, 0.4, 0.06)), Vector3(0, 0.75, 0.22), wood)
	for s in [-0.7, 0.7]:
		CharacterBuilder.mesh(r, CharacterBuilder.box(Vector3(0.06, 0.5, 0.4)), Vector3(s, 0.25, 0), _m(Color(0.2, 0.2, 0.22)))


static func _dumpster(world: Node3D, parent: Node3D, x: float, z: float, yaw: float) -> void:
	world._collider(Vector3(x, 0.7, z), Vector3(2.4, 1.2, 1.2)).rotation.y = yaw
	var r := Node3D.new()
	r.position = Vector3(x, 0, z)
	r.rotation.y = yaw
	parent.add_child(r)
	CharacterBuilder.mesh(r, CharacterBuilder.box(Vector3(2.4, 1.2, 1.2)), Vector3(0, 0.7, 0), _m(Color(0.12, 0.33, 0.2)))
	CharacterBuilder.mesh(r, CharacterBuilder.box(Vector3(2.5, 0.08, 1.3)), Vector3(0, 1.34, 0), _m(Color(0.08, 0.2, 0.13)))


## Parking bays: n bays of width bw starting at x0, from z0 to z1, with white stripes.
static func _bays(parent: Node3D, x0: float, n: int, bw: float, z0: float, z1: float) -> void:
	var white := Color(0.92, 0.92, 0.9)
	_flat(parent, x0 + n * bw * 0.5, (z0 + z1) * 0.5, n * bw + 0.4, z1 - z0 + 0.4, Color(0.2, 0.22, 0.27), 0.125)
	for i in n + 1:
		_flat(parent, x0 + i * bw, (z0 + z1) * 0.5, 0.12, z1 - z0, white)
	_flat(parent, x0 + n * bw * 0.5, z0, n * bw, 0.12, white)


static func build(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "MapDetail"
	parent.add_child(root)
	var asphalt := Color(0.17, 0.19, 0.23)
	var yellow := Color(0.9, 0.75, 0.2)
	var white := Color(0.92, 0.92, 0.9)
	# --- service lane z=24 between the pawn shop and Walleye Arms, joining the west road
	_flat(root, -38.25, 24.0, 34.5, 4.0, asphalt, 0.125)
	for x in range(-54, -22, 4):
		_flat(root, float(x) + 1.0, 24.0, 2.0, 0.14, yellow, 0.14)
	_flat(root, -38.25, 22.0, 34.5, 0.12, white, 0.14)
	_flat(root, -38.25, 26.0, 34.5, 0.12, white, 0.14)
	_ground_text(root, "SERVICE LANE", -44.0, 23.0, 0.9, white, 0.0)
	_ground_text(root, "->", -50.0, 25.0, 1.4, white)
	_ground_text(root, "->", -27.0, 25.0, 1.4, white)
	# footpath spur from the lane to the Walleye Arms door (ends well short of the door)
	_flat(root, -34.0, 29.0, 3.0, 5.0, Color(0.55, 0.57, 0.62), 0.125)
	for i in 4:
		_flat(root, -34.0, 26.8 + i * 1.0, 2.6, 0.35, white, 0.14)
	_ground_text(root, "GUNS", -34.0, 30.8, 0.65, Color(0.1, 0.13, 0.18), 0.0)
	_sign(parent, root, "SERVICE LANE", -52.8, 21.0, PI, Color(0.1, 0.45, 0.25))
	_sign(parent, root, "WALLEYE ARMS ->", -31.0, 27.5, 0.0)
	_lamp(parent, root, -28.0, 20.8)
	_lamp(parent, root, -44.0, 27.5)
	_dumpster(parent, root, -46.0, 28.5, 0.0)
	# loading zone hatching at the dead end by the Emporium side wall
	for i in 4:
		_flat(root, -22.6, 22.8 + i * 0.9, 1.6, 0.18, yellow, 0.14)
	_ground_text(root, "LOADING", -24.5, 24.0, 0.6, yellow)
	# --- Cheese Curd Emporium parking (door at -13, 15.6)
	_bays(root, -18.5, 4, 2.5, 7.5, 12.5)
	_sign(parent, root, "P  CURDS", -19.4, 6.6, PI, Color(0.7, 0.5, 0.1))
	_bench(parent, root, -8.5, 15.8, 0.0)
	_lamp(parent, root, -7.1, 13.8)
	# --- Hotdish Hut parking on the street side (door at -14, -26.6)
	_bays(root, -14.0, 3, 2.5, -20.5, -15.5)
	_sign(parent, root, "P  HOTDISH HUT", -15.9, -13.2, 0.0, Color(0.7, 0.2, 0.25))
	_lamp(parent, root, -7.4, -22.8)
	_bench(parent, root, -8.8, -26.3, PI)
