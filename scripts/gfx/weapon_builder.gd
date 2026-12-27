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


static var _meshes := {}


## Parts with real thickness are moulded (rounded edges, same bounds); slivers stay flat.
static func _b(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var key := "b%s" % size
	if not _meshes.has(key):
		var thin := minf(size.x, minf(size.y, size.z))
		_meshes[key] = ShapeKit.rbox(size.x, size.y, size.z, minf(0.02, thin * 0.4), 1) if thin >= 0.03 else CharacterBuilder.box(size)
	return CharacterBuilder.mesh(parent, _meshes[key], pos, mat, rot)


## Cylinder along Y unless rotated; `top` and `bot` radii.
static func _c(parent: Node3D, top: float, bot: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var key := "c%.4f/%.4f/%.4f" % [top, bot, h]
	if not _meshes.has(key):
		_meshes[key] = CharacterBuilder.cyl(top, bot, h, 10)
	return CharacterBuilder.mesh(parent, _meshes[key], pos, mat, rot)


## Barrel-style cylinder lying along Z.
static func _tube(parent: Node3D, r: float, len: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	return _c(parent, r, r, len, pos, mat, Vector3(PI / 2.0, 0, 0))


## Ring; faces down the barrel (Z axis) by default.
static func _ring(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material, rot := Vector3(PI / 2.0, 0, 0)) -> MeshInstance3D:
	var key := "t%.4f/%.4f" % [inner, outer]
	if not _meshes.has(key):
		var t := CharacterBuilder.torus(inner, outer)
		t.rings = 12
		t.ring_segments = 6
		_meshes[key] = t
	return CharacterBuilder.mesh(parent, _meshes[key], pos, mat, rot)


## Slotted screw head showing on both sides of a part `width` wide.
static func _screw(parent: Node3D, width: float, y: float, z: float, mat: Material, slot: Material) -> void:
	_c(parent, 0.007, 0.007, width + 0.006, Vector3(0, y, z), mat, Vector3(0, 0, PI / 2.0))
	_b(parent, Vector3(width + 0.008, 0.0025, 0.011), Vector3(0, y, z), slot, Vector3(0.6, 0, 0))


## Sling swivel hanging under a part whose underside is at `y`.
static func _swivel(parent: Node3D, y: float, z: float, mat: Material) -> void:
	_b(parent, Vector3(0.012, 0.016, 0.014), Vector3(0, y - 0.004, z), mat)
	_ring(parent, 0.01, 0.016, Vector3(0, y - 0.022, z), mat, Vector3(0, 0, PI / 2.0))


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
			_b(root, Vector3(0.06, 0.075, 0.2), Vector3(0, 0.0075, -0.04), dark)  # frame
			_b(root, Vector3(0.062, 0.15, 0.075), Vector3(0, -0.08, 0.035), grip, Vector3(-0.2, 0, 0))  # checkered grip
			for i in 3:  # mitten-stripe bands across the grip
				var by := -0.04 - i * 0.038
				_b(root, Vector3(0.066, 0.014, 0.08), Vector3(0, by, 0.035 - (by + 0.08) * 0.2), body if i % 2 == 0 else knit, Vector3(-0.2, 0, 0))
			for by in [-0.059, -0.097]:  # grip screws
				_screw(root, 0.062, by, 0.035 - (by + 0.08) * 0.2, brass, dark)
			_b(root, Vector3(0.07, 0.03, 0.08), Vector3(0, -0.16, 0.051), knit)  # knit butt cap
			_b(root, Vector3(0.072, 0.012, 0.082), Vector3(0, -0.16, 0.051), red)
			_b(root, Vector3(0.07, 0.065, 0.34), Vector3(0, 0.055, -0.1), body)  # slide
			for i in 5:  # rear serrations
				_b(root, Vector3(0.074, 0.05, 0.008), Vector3(0, 0.055, 0.04 - i * 0.02), dark)
			for i in 3:  # front serrations
				_b(root, Vector3(0.074, 0.05, 0.006), Vector3(0, 0.055, -0.2 - i * 0.016), dark)
			_b(root, Vector3(0.004, 0.026, 0.07), Vector3(0.0355, 0.062, -0.11), steel)  # ejection port
			_screw(root, 0.06, 0.015, -0.115, steel, dark)  # takedown pin
			_b(root, Vector3(0.02, 0.012, 0.2), Vector3(0, 0.092, -0.12), knit)  # top stripe
			_tube(root, 0.024, 0.08, Vector3(0, 0.05, -0.31), steel)  # barrel
			_tube(root, 0.034, 0.03, Vector3(0, 0.05, -0.285), dark)  # muzzle collar
			_ring(root, 0.019, 0.031, Vector3(0, 0.05, -0.35), steel)  # muzzle ring
			_c(root, 0.019, 0.023, 0.055, Vector3(0, 0.05, -0.37), cork, Vector3(PI / 2.0, 0, 0))  # cork in the barrel
			_b(root, Vector3(0.008, 0.018, 0.016), Vector3(0, 0.093, -0.242), red)  # front sight blade
			for sx in [-1, 1]:  # notched rear sight
				_b(root, Vector3(0.01, 0.022, 0.012), Vector3(sx * 0.011, 0.097, 0.022), dark)
			_b(root, Vector3(0.012, 0.012, 0.135), Vector3(0, -0.075, -0.067), dark)  # guard bottom
			_b(root, Vector3(0.012, 0.052, 0.012), Vector3(0, -0.052, -0.129), dark)  # guard front
			_b(root, Vector3(0.012, 0.036, 0.012), Vector3(0, -0.044, -0.055), steel, Vector3(0.3, 0, 0))  # trigger
			_b(root, Vector3(0.016, 0.05, 0.018), Vector3(0, 0.072, 0.074), steel, Vector3(0.35, 0, 0))  # hammer spur
			CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.028), Vector3(0, 0.112, 0.064), knit)  # pom-pom on the hammer
			muzzle_z = -0.4
		"walleye_scattergun":
			# pump scattergun: wood stock with butt pad, receiver, twin-tube barrel+magazine, slide fore-end
			var pad := _mat("rubberpad", Color(0.12, 0.12, 0.13), 0.9)
			_b(root, Vector3(0.05, 0.12, 0.26), Vector3(0, -0.045, 0.31), wood, Vector3(0.12, 0, 0))  # stock
			_b(root, Vector3(0.045, 0.08, 0.14), Vector3(0, 0.0, 0.14), wood)  # wrist
			_b(root, Vector3(0.056, 0.15, 0.03), Vector3(0, -0.06, 0.445), pad, Vector3(0.12, 0, 0))  # butt pad
			_b(root, Vector3(0.075, 0.1, 0.24), Vector3(0, 0.03, -0.0), body)  # receiver
			_b(root, Vector3(0.012, 0.03, 0.13), Vector3(0, -0.03, 0.0), dark)  # trigger guard base
			_b(root, Vector3(0.012, 0.032, 0.01), Vector3(0, -0.053, 0.008), steel, Vector3(0.3, 0, 0))  # trigger
			_b(root, Vector3(0.012, 0.04, 0.012), Vector3(0, -0.06, -0.06), dark)  # guard front
			_b(root, Vector3(0.012, 0.04, 0.012), Vector3(0, -0.06, 0.06), dark)  # guard rear
			_b(root, Vector3(0.012, 0.012, 0.13), Vector3(0, -0.08, 0.0), dark)
			_b(root, Vector3(0.082, 0.02, 0.09), Vector3(0, 0.085, -0.01), dark)  # ejection port cover
			_tube(root, 0.026, 0.7, Vector3(0, 0.055, -0.45), steel)  # barrel
			_tube(root, 0.021, 0.56, Vector3(0, 0.0, -0.38), steel)  # magazine tube
			_tube(root, 0.026, 0.03, Vector3(0, 0.0, -0.665), dark)  # magazine cap
			_b(root, Vector3(0.03, 0.09, 0.022), Vector3(0, 0.028, -0.62), dark)  # barrel band
			_b(root, Vector3(0.012, 0.014, 0.69), Vector3(0, 0.086, -0.445), dark)  # sight rib
			_ring(root, 0.019, 0.031, Vector3(0, 0.055, -0.8), dark)  # muzzle ring
			_c(root, 0.018, 0.021, 0.04, Vector3(0, 0.055, -0.797), cork, Vector3(PI / 2.0, 0, 0))  # cork in the barrel
			for sx in [-1, 1]:  # notched rear sight
				_b(root, Vector3(0.01, 0.018, 0.012), Vector3(sx * 0.011, 0.101, 0.02), dark)
			for z in [0.085, -0.09]:  # receiver screws
				_screw(root, 0.075, 0.005, z, brass, dark)
			_swivel(root, -0.114, 0.38, steel)
			_swivel(root, -0.018, -0.62, steel)
			# side-saddle shell holder on the stock's left side
			_b(root, Vector3(0.008, 0.028, 0.15), Vector3(-0.028, -0.045, 0.31), dark, Vector3(0.12, 0, 0))
			for i in 4:
				var sz := 0.256 + i * 0.036
				var sy := -0.045 - (sz - 0.31) * 0.12
				_c(root, 0.012, 0.012, 0.07, Vector3(-0.04, sy, sz), red, Vector3(0.12, 0, 0))
				_c(root, 0.0135, 0.0135, 0.016, Vector3(-0.04, sy - 0.032, sz - 0.004), brass, Vector3(0.12, 0, 0))
			_b(root, Vector3(0.07, 0.065, 0.2), Vector3(0, 0.0, -0.36), wood)  # pump fore-end
			var ribwood := _mat("ribwood", Color(0.24, 0.13, 0.06), 0.6)
			for i in 5:  # pump ribs: sides and belly
				var rz := -0.296 - i * 0.032
				_b(root, Vector3(0.076, 0.042, 0.012), Vector3(0, 0, rz), ribwood)
				_b(root, Vector3(0.044, 0.071, 0.012), Vector3(0, 0, rz), ribwood)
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
			_b(root, Vector3(0.012, 0.012, 0.1), Vector3(0, -0.07, -0.048), dark)  # guard bottom
			_b(root, Vector3(0.012, 0.062, 0.012), Vector3(0, -0.043, -0.095), dark)  # guard front
			_b(root, Vector3(0.012, 0.04, 0.012), Vector3(0, -0.03, -0.045), steel, Vector3(0.3, 0, 0))  # trigger
			# pressure gauge on the left side
			var gauge_rot := Vector3(0, 0, PI / 2.0)
			_c(root, 0.028, 0.028, 0.02, Vector3(-0.052, 0.012, -0.05), steel, gauge_rot)
			_c(root, 0.021, 0.021, 0.024, Vector3(-0.053, 0.012, -0.05), knit, gauge_rot)
			_b(root, Vector3(0.002, 0.022, 0.004), Vector3(-0.0655, 0.018, -0.055), red, Vector3(-0.7, 0, 0))  # needle
			for z in [0.02, -0.22]:
				_screw(root, 0.09, 0.0, z, brass, dark)
			_swivel(root, -0.015, -0.2, steel)
			_b(root, Vector3(0.1, 0.02, 0.07), Vector3(0, 0.095, -0.09), steel)  # feed neck
			_b(root, Vector3(0.2, 0.07, 0.26), Vector3(0, 0.14, -0.08), dish)  # casserole dish
			_b(root, Vector3(0.204, 0.012, 0.264), Vector3(0, 0.16, -0.08), red)  # dish stripe
			_b(root, Vector3(0.17, 0.02, 0.23), Vector3(0, 0.185, -0.08), cheese)  # cheesy top
			for k in 6:  # tater tots
				CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.02, 0.02, 0.035, 8), Vector3(-0.05 + (k % 3) * 0.05, 0.205, -0.15 + (k / 3) * 0.1), tots)
			for sx in [-1, 1]:
				_b(root, Vector3(0.05, 0.03, 0.05), Vector3(sx * 0.125, 0.15, -0.08), dish)  # dish handles
			_b(root, Vector3(0.012, 0.012, 0.3), Vector3(-0.047, 0.05, -0.1), knit)  # carry-strap stripe
			_tube(root, 0.03, 0.27, Vector3(0, 0.0, -0.385), hose)
			for i in 8:  # hose ribbing
				_ring(root, 0.027, 0.039, Vector3(0, 0.0, -0.272 - i * 0.03), dark)
			_c(root, 0.035, 0.058, 0.1, Vector3(0, 0.0, -0.55), steel, Vector3(PI / 2.0, 0, 0))  # flared nozzle
			_ring(root, 0.048, 0.064, Vector3(0, 0.0, -0.6), dark)  # muzzle ring
			_c(root, 0.038, 0.044, 0.05, Vector3(0, 0.0, -0.605), cork, Vector3(PI / 2.0, 0, 0))  # cork
			for k in 2:  # steam puffs
				CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.035 - k * 0.008), Vector3(-0.02 + k * 0.04, 0.25 + k * 0.05, -0.06 - k * 0.04), steam)
			muzzle_z = -0.64
		"hockey_stick":
			var tape := _mat("tape", Color(0.08, 0.08, 0.09), 0.9)
			_b(root, Vector3(0.03, 0.045, 1.1), Vector3(0, 0, -0.42), wood)              # shaft
			_b(root, Vector3(0.036, 0.052, 0.14), Vector3(0, 0, 0.06), knit)             # grip tape
			_b(root, Vector3(0.026, 0.12, 0.09), Vector3(0, -0.04, -0.98), wood, Vector3(0.5, 0, 0))   # heel
			_b(root, Vector3(0.022, 0.075, 0.3), Vector3(0, -0.09, -1.1), tape)           # taped blade
			_b(root, Vector3(0.032, 0.048, 0.05), Vector3(0, 0, -0.6), red)               # team stripe
			muzzle_z = -1.2
		"opener_rifle":
			_b(root, Vector3(0.055, 0.12, 0.32), Vector3(0, -0.04, 0.3), wood, Vector3(0.14, 0, 0))   # stock
			_b(root, Vector3(0.05, 0.075, 0.5), Vector3(0, 0.005, -0.08), wood)           # fore-end
			_b(root, Vector3(0.06, 0.07, 0.2), Vector3(0, 0.04, 0.0), dark)               # receiver
			_tube(root, 0.018, 0.82, Vector3(0, 0.055, -0.55), steel)                     # barrel
			_tube(root, 0.032, 0.24, Vector3(0, 0.13, -0.05), dark)                       # scope
			_ring(root, 0.026, 0.042, Vector3(0, 0.13, -0.18), dark)
			_ring(root, 0.022, 0.036, Vector3(0, 0.13, 0.08), dark)
			_b(root, Vector3(0.012, 0.035, 0.02), Vector3(0, 0.095, -0.05), dark)
			_b(root, Vector3(0.014, 0.05, 0.09), Vector3(0.04, 0.05, 0.06), steel)        # bolt handle
			_b(root, Vector3(0.058, 0.03, 0.06), Vector3(0, 0.02, -0.34), red)            # blaze-orange band
			_swivel(root, -0.08, 0.36, steel)
			_c(root, 0.018, 0.022, 0.05, Vector3(0, 0.055, -0.98), cork, Vector3(PI / 2.0, 0, 0))
			muzzle_z = -1.0
		"tot_mortar":
			var olive := body
			_tube(root, 0.085, 0.62, Vector3(0, 0.07, -0.22), olive)                      # fat tube
			_ring(root, 0.072, 0.105, Vector3(0, 0.07, -0.53), dark)
			_ring(root, 0.072, 0.1, Vector3(0, 0.07, 0.09), dark)
			_b(root, Vector3(0.06, 0.15, 0.07), Vector3(0, -0.08, 0.03), grip, Vector3(-0.2, 0, 0))
			_b(root, Vector3(0.05, 0.12, 0.05), Vector3(0, -0.05, -0.25), grip)           # front grip
			_b(root, Vector3(0.05, 0.09, 0.05), Vector3(0.11, 0.13, -0.12), dark)         # sight
			_b(root, Vector3(0.19, 0.03, 0.08), Vector3(0, 0.07, -0.12), red)             # warning stripe
			CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.06, 0.06, 0.08, 8), Vector3(0, 0.07, -0.55), ShapeKit.tmat("wtot", Color(0.78, 0.52, 0.2), ShapeKit.weave(), Vector3(6, 6, 6), 0.9), Vector3(PI / 2.0, 0, 0))
			muzzle_z = -0.6
		_:
			_b(root, Vector3(0.08, 0.1, 0.34), Vector3(0, 0, -0.16), body)
	var mk := Marker3D.new()
	mk.name = "Muzzle"
	mk.position = Vector3(0, 0.04, muzzle_z)
	root.add_child(mk)
	return root
