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
	var cork := _mat("cork", Color(0.8, 0.62, 0.38), 0.9)
	var red := _mat("mitred", Color(0.82, 0.16, 0.14), 0.7)
	var brass := _mat("brass", Color(0.85, 0.68, 0.25), 0.35, 0.6)
	match id:
		"mitten_popper":
			# cork pistol: slide, frame, guard, banded grip, pom-pom hammer, cork in the muzzle
			_b(root, Vector3(0.06, 0.11, 0.2), Vector3(0, -0.01, -0.04), dark)  # frame
			_b(root, Vector3(0.062, 0.15, 0.075), Vector3(0, -0.08, 0.035), grip, Vector3(0.2, 0, 0))  # grip
			for i in 3:  # mitten-stripe bands across the grip
				_b(root, Vector3(0.066, 0.014, 0.08), Vector3(0, -0.04 - i * 0.038, 0.027 + i * 0.013), body if i % 2 == 0 else knit, Vector3(0.2, 0, 0))
			_b(root, Vector3(0.07, 0.03, 0.08), Vector3(0, -0.16, 0.06), knit)  # knit butt cap
			_b(root, Vector3(0.072, 0.012, 0.082), Vector3(0, -0.16, 0.06), red)
			_b(root, Vector3(0.07, 0.065, 0.34), Vector3(0, 0.055, -0.1), body)  # slide
			for i in 5:  # rear serrations
				_b(root, Vector3(0.074, 0.05, 0.008), Vector3(0, 0.055, 0.04 - i * 0.02), dark)
			_b(root, Vector3(0.02, 0.012, 0.2), Vector3(0, 0.092, -0.12), knit)  # top stripe
			_tube(root, 0.024, 0.08, Vector3(0, 0.05, -0.31), steel)  # barrel
			_tube(root, 0.034, 0.03, Vector3(0, 0.05, -0.285), dark)  # muzzle collar
			CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.026, 0.03, 0.05, 10), Vector3(0, 0.05, -0.37), cork, Vector3(PI / 2.0, 0, 0))  # cork
			_b(root, Vector3(0.012, 0.012, 0.012), Vector3(0, 0.1, -0.2), knit)  # sight
			_b(root, Vector3(0.025, 0.02, 0.012), Vector3(0, 0.1, 0.06), dark)  # rear sight
			_b(root, Vector3(0.012, 0.012, 0.1), Vector3(0, -0.07, -0.1), dark)  # guard bottom
			_b(root, Vector3(0.012, 0.045, 0.012), Vector3(0, -0.048, -0.145), dark)  # guard front
			_b(root, Vector3(0.012, 0.03, 0.012), Vector3(0, -0.04, -0.075), steel, Vector3(0.3, 0, 0))  # trigger
			CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.028), Vector3(0, 0.112, 0.06), knit)  # pom-pom hammer
			muzzle_z = -0.4
		"walleye_scattergun":
			# pump scattergun: wood stock with butt pad, receiver, twin-tube barrel+magazine, slide fore-end
			var pad := _mat("rubberpad", Color(0.12, 0.12, 0.13), 0.9)
			_b(root, Vector3(0.05, 0.12, 0.26), Vector3(0, -0.045, 0.31), wood, Vector3(0.12, 0, 0))  # stock
			_b(root, Vector3(0.045, 0.08, 0.14), Vector3(0, 0.0, 0.14), wood)  # wrist
			_b(root, Vector3(0.056, 0.15, 0.03), Vector3(0, -0.06, 0.445), pad, Vector3(0.12, 0, 0))  # butt pad
			_b(root, Vector3(0.075, 0.1, 0.24), Vector3(0, 0.03, -0.0), body)  # receiver
			_b(root, Vector3(0.012, 0.03, 0.1), Vector3(0, -0.04, 0.0), dark)  # trigger guard base
			_b(root, Vector3(0.012, 0.04, 0.012), Vector3(0, -0.06, -0.06), dark)  # guard front
			_b(root, Vector3(0.012, 0.04, 0.012), Vector3(0, -0.06, 0.06), dark)  # guard rear
			_b(root, Vector3(0.012, 0.012, 0.13), Vector3(0, -0.08, 0.0), dark)
			_b(root, Vector3(0.082, 0.02, 0.09), Vector3(0, 0.085, -0.01), dark)  # ejection port cover
			_tube(root, 0.026, 0.6, Vector3(0, 0.055, -0.5), steel)  # barrel
			_tube(root, 0.021, 0.46, Vector3(0, 0.0, -0.43), steel)  # magazine tube
			_tube(root, 0.03, 0.02, Vector3(0, 0.0, -0.2), dark)  # tube cap
			_b(root, Vector3(0.012, 0.014, 0.58), Vector3(0, 0.086, -0.5), dark)  # rib
			_b(root, Vector3(0.07, 0.065, 0.2), Vector3(0, 0.0, -0.36), wood)  # pump fore-end
			for i in 4:  # fore-end grooves
				_b(root, Vector3(0.074, 0.02, 0.008), Vector3(0, -0.03, -0.3 - i * 0.04), dark)
			CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.012), Vector3(0, 0.096, -0.79), brass)  # bead sight
			for sx in [-1, 1]:  # walleye: ringed gold eye on both receiver sides
				CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.03, 0.03, 0.01, 14), Vector3(sx * 0.039, 0.03, -0.01), knit, Vector3(0, 0, PI / 2.0))
				CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.021, 0.021, 0.014, 14), Vector3(sx * 0.04, 0.03, -0.01), brass, Vector3(0, 0, PI / 2.0))
				CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.01, 0.01, 0.018, 10), Vector3(sx * 0.041, 0.03, -0.01), dark, Vector3(0, 0, PI / 2.0))
			muzzle_z = -0.8
		"hotdish_hose":
			# casserole-dish hopper with a lid-handle, feed tube to a flared nozzle, strap, steam
			var dish := _mat("dish", Color(0.95, 0.9, 0.78), 0.5)
			var cheese := _mat("cheese", Color(0.95, 0.72, 0.15), 0.6)
			var hose := _mat("hosegrey", Color(0.22, 0.22, 0.26), 0.8)
			var tots := _mat("tots", Color(0.78, 0.5, 0.18), 0.85)
			var steam := _mat("steam", Color(1, 1, 1, 0.45), 1.0)
			steam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_b(root, Vector3(0.07, 0.15, 0.08), Vector3(0, -0.07, 0.04), ShapeKit.tmat("wmitt", base, ShapeKit.weave(), Vector3(8, 8, 8), 0.9), Vector3(0.15, 0, 0))  # quilted oven-mitt grip
			_b(root, Vector3(0.075, 0.04, 0.085), Vector3(0, -0.15, 0.05), knit)
			_b(root, Vector3(0.09, 0.09, 0.3), Vector3(0, 0.03, -0.1), body)  # pump body
			_b(root, Vector3(0.012, 0.03, 0.1), Vector3(0, -0.04, -0.06), dark)  # trigger guard
			_b(root, Vector3(0.1, 0.02, 0.07), Vector3(0, 0.095, -0.09), steel)  # feed neck
			_b(root, Vector3(0.2, 0.07, 0.26), Vector3(0, 0.14, -0.08), dish)  # casserole dish
			_b(root, Vector3(0.204, 0.012, 0.264), Vector3(0, 0.16, -0.08), red)  # dish stripe
			_b(root, Vector3(0.17, 0.02, 0.23), Vector3(0, 0.185, -0.08), cheese)  # cheesy top
			for k in 6:  # tater tots
				CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.02, 0.02, 0.035, 8), Vector3(-0.05 + (k % 3) * 0.05, 0.205, -0.15 + (k / 3) * 0.1), tots)
			for sx in [-1, 1]:
				_b(root, Vector3(0.05, 0.03, 0.05), Vector3(sx * 0.125, 0.15, -0.08), dish)  # dish handles
			_b(root, Vector3(0.012, 0.012, 0.3), Vector3(-0.047, 0.05, -0.1), knit)  # carry-strap stripe
			_tube(root, 0.03, 0.2, Vector3(0, 0.0, -0.35), hose)
			for z in [-0.3, -0.36, -0.42]:
				_tube(root, 0.034, 0.012, Vector3(0, 0.0, z), dark)  # hose ribs
			CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.058, 0.035, 0.1, 12), Vector3(0, 0.0, -0.55), steel, Vector3(PI / 2.0, 0, 0))  # flared nozzle
			_tube(root, 0.06, 0.02, Vector3(0, 0.0, -0.61), dark)
			for k in 2:  # steam puffs
				CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.035 - k * 0.008), Vector3(-0.02 + k * 0.04, 0.25 + k * 0.05, -0.06 - k * 0.04), steam)
			muzzle_z = -0.64
		_:
			_b(root, Vector3(0.08, 0.1, 0.34), Vector3(0, 0, -0.16), body)
	var mk := Marker3D.new()
	mk.name = "Muzzle"
	mk.position = Vector3(0, 0.04, muzzle_z)
	root.add_child(mk)
	return root
