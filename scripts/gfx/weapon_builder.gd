class_name WeaponBuilder
extends RefCounted
## Held-weapon models for Aaron's right hand. Built in hand space: the grip is at the origin,
## the barrel points -Z (forward in the carry pose) and +Y is up. Meshes and materials are shared.
## player.gd parents the result to the right forearm at the hand and tilts it up to the aim
## direction while aiming. Visuals only.

static var _mats := {}


static func _mat(key: String, c: Color, rough := 0.6, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := CharacterBuilder.mat(c, rough)
		m.metallic = metal
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


## Parts with real thickness are moulded (rounded edges, same bounds); slivers stay flat.
static func _b(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var thin := minf(size.x, minf(size.y, size.z))
	if thin >= 0.03:
		return CharacterBuilder.mesh(parent, ShapeKit.rbox(size.x, size.y, size.z, minf(0.02, thin * 0.4), 1), pos, mat, rot)
	return CharacterBuilder.mesh(parent, CharacterBuilder.box(size), pos, mat, rot)


## Barrel-style cylinder lying along Z.
static func _tube(parent: Node3D, r: float, len: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	return CharacterBuilder.mesh(parent, CharacterBuilder.cyl(r, r, len, 10), pos, mat, Vector3(PI / 2.0, 0, 0))


## Returns the weapon root (an empty MeshInstance3D so it fits player.gd's `_held` slot).
static func build(id: String) -> MeshInstance3D:
	var root := MeshInstance3D.new()
	root.name = "Held_" + id
	var base: Color = Weapons.DEFS.get(id, {}).get("color", Color(0.5, 0.5, 0.5))
	var steel := ShapeKit.tmat("wsteel", Color(0.62, 0.65, 0.7), ShapeKit.brushed(), Vector3(2, 2, 2), 0.3, 0.7)
	var dark := _mat("gundark", Color(0.08, 0.08, 0.1), 0.6, 0.3)
	var wood := ShapeKit.tmat("wwood", Color(0.62, 0.4, 0.22), ShapeKit.wood(), Vector3(8, 8, 8), 0.65)
	var grip := ShapeKit.tmat("wgrip", Color(0.3, 0.2, 0.12), ShapeKit.checker(), Vector3(10, 10, 10), 0.8)
	var knit := _mat("knit", Color(0.93, 0.93, 0.96), 0.95)
	var body := _mat("gun" + base.to_html(), base, 0.5, 0.2)
	var muzzle_z := -0.3
	match id:
		"mitten_popper":
			# cork pistol with a knitted mitten cuff on the grip
			_b(root, Vector3(0.06, 0.15, 0.075), Vector3(0, -0.07, 0.03), grip, Vector3(0.2, 0, 0))   # checkered grip
			_b(root, Vector3(0.07, 0.1, 0.075), Vector3(0, -0.15, 0.06), knit)  # cuff
			_b(root, Vector3(0.072, 0.025, 0.077), Vector3(0, -0.15, 0.06), body)  # cuff stripe
			_b(root, Vector3(0.075, 0.1, 0.3), Vector3(0, 0.04, -0.09), body)  # slide
			_b(root, Vector3(0.02, 0.025, 0.1), Vector3(0, -0.025, -0.07), dark)  # trigger guard
			_tube(root, 0.03, 0.14, Vector3(0, 0.05, -0.31), steel)
			_tube(root, 0.036, 0.05, Vector3(0, 0.05, -0.4), _mat("cork", Color(0.8, 0.62, 0.38), 0.9))  # cork
			CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.03), Vector3(0, 0.11, 0.05), knit)  # pom-pom hammer
			_b(root, Vector3(0.012, 0.025, 0.012), Vector3(0, 0.1, -0.22), dark)  # sight
			muzzle_z = -0.43
		"walleye_scattergun":
			# long double-barrel, walnut stock and a walleye on the receiver
			var brass := _mat("brass", Color(0.85, 0.68, 0.25), 0.35, 0.6)
			_b(root, Vector3(0.06, 0.13, 0.3), Vector3(0, -0.03, 0.26), wood, Vector3(-0.15, 0, 0))  # stock
			_b(root, Vector3(0.07, 0.04, 0.07), Vector3(0, -0.09, 0.4), dark)  # butt plate
			_b(root, Vector3(0.09, 0.11, 0.22), Vector3(0, 0.02, -0.0), body)  # receiver
			_b(root, Vector3(0.025, 0.04, 0.16), Vector3(0, -0.07, -0.02), dark)  # trigger guard
			for sx in [-1, 1]:
				_tube(root, 0.028, 0.62, Vector3(sx * 0.03, 0.05, -0.43), steel)
			_b(root, Vector3(0.035, 0.02, 0.6), Vector3(0, 0.085, -0.43), dark)  # rib
			_b(root, Vector3(0.1, 0.07, 0.22), Vector3(0, -0.01, -0.28), wood)  # forend
			_tube(root, 0.014, 0.02, Vector3(0, 0.1, -0.72), brass)  # bead sight
			for sx in [-1, 1]:  # walleye: gold eye and dark pupil on both sides
				CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.028), Vector3(sx * 0.046, 0.03, -0.01), brass, Vector3.ZERO, Vector3(0.4, 1.0, 1.0))
				CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.014), Vector3(sx * 0.054, 0.03, -0.01), dark, Vector3.ZERO, Vector3(0.4, 1.0, 1.0))
			muzzle_z = -0.75
		"hotdish_hose":
			# casserole-dish hopper on top, oven-mitt grip and a hose nozzle
			var dish := _mat("dish", Color(0.95, 0.9, 0.78), 0.5)
			var cheese := _mat("cheese", Color(0.95, 0.72, 0.15), 0.6)
			var hose := _mat("hosegrey", Color(0.22, 0.22, 0.26), 0.8)
			_b(root, Vector3(0.07, 0.15, 0.08), Vector3(0, -0.07, 0.04), ShapeKit.tmat("wmitt", base, ShapeKit.weave(), Vector3(8, 8, 8), 0.9), Vector3(0.15, 0, 0))  # quilted oven-mitt grip
			_b(root, Vector3(0.075, 0.04, 0.085), Vector3(0, -0.15, 0.05), knit)
			_b(root, Vector3(0.1, 0.1, 0.3), Vector3(0, 0.03, -0.1), body)  # pump body
			_b(root, Vector3(0.2, 0.07, 0.24), Vector3(0, 0.14, -0.06), dish)  # casserole dish
			_b(root, Vector3(0.17, 0.03, 0.21), Vector3(0, 0.185, -0.06), cheese)  # cheesy top
			for sx in [-1, 1]:
				_b(root, Vector3(0.04, 0.03, 0.05), Vector3(sx * 0.12, 0.15, -0.06), dish)  # dish handles
			_tube(root, 0.03, 0.34, Vector3(0, 0.0, -0.4), hose)
			_tube(root, 0.045, 0.1, Vector3(0, 0.0, -0.63), steel)  # nozzle
			_tube(root, 0.052, 0.02, Vector3(0, 0.0, -0.69), dark)
			muzzle_z = -0.7
		_:
			_b(root, Vector3(0.08, 0.1, 0.34), Vector3(0, 0, -0.16), body)
	var mk := Marker3D.new()
	mk.name = "Muzzle"
	mk.position = Vector3(0, 0.04, muzzle_z)
	root.add_child(mk)
	return root
