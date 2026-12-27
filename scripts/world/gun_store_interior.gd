extends RefCounted
## Walleye Arms interior: a self-contained room built far outside the playable district and
## reached through the front door (see Game._enter_building). Local frame: the door is on the
## +Z wall, the counter and gun wall face it, so a player who walks in faces -Z, into the shop.
## Everything solid is on collision layer 1 like the rest of the world.

const Kit := preload("res://scripts/gfx/furniture_kit.gd")
const W := 12.0   # x extent
const D := 10.0   # z extent
const H := 3.6
const T := 0.3    # wall thickness
const EXIT_LOCAL := Vector3(0, 0, 4.3)
const COUNTER_LOCAL := Vector3(0, 0, -1.4)


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "GunStoreInterior"
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	var wood := CharacterBuilder.mat(Color(0.36, 0.24, 0.15), 0.8)
	var wall := CharacterBuilder.mat(Color(0.52, 0.42, 0.3), 0.95)
	var floor_m := CharacterBuilder.mat(Color(0.3, 0.27, 0.24), 0.9)
	var ceil_m := CharacterBuilder.mat(Color(0.82, 0.8, 0.74), 1.0)
	# floor, ceiling, four walls (slabs: visible from inside, solid for the camera ray too)
	_slab(root, body, Vector3(0, -0.15, 0), Vector3(W + 2 * T, 0.3, D + 2 * T), floor_m)
	_slab(root, body, Vector3(0, H + 0.15, 0), Vector3(W + 2 * T, 0.3, D + 2 * T), ceil_m)
	_slab(root, body, Vector3(0, H * 0.5, -D * 0.5 - T * 0.5), Vector3(W + 2 * T, H, T), wall)
	_slab(root, body, Vector3(0, H * 0.5, D * 0.5 + T * 0.5), Vector3(W + 2 * T, H, T), wall)
	_slab(root, body, Vector3(-W * 0.5 - T * 0.5, H * 0.5, 0), Vector3(T, H, D), wall)
	_slab(root, body, Vector3(W * 0.5 + T * 0.5, H * 0.5, 0), Vector3(T, H, D), wall)
	# a floor covering clear of the ground and of the street slabs the metro lays out here (top 0.04)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(W, 0.05, D)), Vector3(0, 0.025, 0), floor_m)
	# wainscot along the walls
	for sx in [-1, 1]:
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.1, 1.1, D)), Vector3(sx * (W * 0.5 - 0.05), 0.55, 0), wood)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(W - 0.2, 1.1, 0.1)), Vector3(0, 0.55, -D * 0.5 + 0.05), wood)
	var f := Kit.new()
	# counter (solid): a glass-fronted display case, with the till on it
	_block(body, Vector3(0, 0.5, -2.7), Vector3(6.4, 1.0, 0.9))
	for i in 6:
		f.put("gun_case", Vector3(-3.2 + (i + 0.5) * 6.4 / 6.0, 0, -2.7), 0.0, Vector3(6.4 / 6.0, 1, 1))
	f.put("register", Vector3(2.4, 1.01, -2.72))
	# the clerk stands behind the counter, facing the door
	var clerk := CharacterBuilder.build_person(Color(0.7, 0.25, 0.15), Color(0.2, 0.22, 0.3), Color(0.15, 0.4, 0.2))
	clerk.name = "Clerk"
	clerk.position = Vector3(-0.8, 0, -3.5)
	clerk.rotation.y = PI
	root.add_child(clerk)
	preload("res://scripts/gfx/anim_life.gd").give(clerk, "clerk")
	# gun wall: one mounted example per gun, labelled with its price
	var guns: Array = []
	for id in Weapons.ORDER:
		if Weapons.is_gun(id):
			guns.append(id)
	for i in guns.size():
		var id: String = guns[i]
		var x := -4.2 + i * 8.4 / maxf(1.0, guns.size() - 1.0)   # spread along the wall
		var d: Dictionary = Weapons.DEFS[id]
		f.put("gun_board", Vector3(x, 2.15, -D * 0.5 + 0.13))
		var gun := WeaponBuilder.build(id)   # the real model, side on, muzzle to the left
		if gun.mesh != null:
			var turn := Basis(Vector3.UP, PI / 2.0) * Basis.from_scale(Vector3.ONE * (1.5 if id == "mitten_popper" else 0.95))
			gun.transform = Transform3D(turn, Vector3(x, 2.17, -D * 0.5 + 0.3) - turn * gun.mesh.get_aabb().get_center())
		root.add_child(gun)
		CharacterBuilder.label(root, "%s\n$%d" % [d["name"], int(d["price"])], Vector3(x, 1.5, -D * 0.5 + 0.18), 0.17, Color(1.0, 0.9, 0.55))
	# shop sign above the gun wall
	CharacterBuilder.label(root, "WALLEYE ARMS", Vector3(0, 3.05, -D * 0.5 + 0.2), 0.8, Color(1.0, 0.86, 0.45))
	# ammo shelves along both side walls
	for sx in [-1.0, 1.0]:
		f.put("ammo_shelf", Vector3(sx * (W * 0.5 - 0.32), 0, 0.4), -sx * PI / 2.0)
	for k in 2:
		f.put("crate", Vector3(-W * 0.5 + 0.7, 0, -D * 0.5 + 0.7 + k * 1.15), 0.0, Vector3.ONE * (0.9 - k * 0.2))
	for x in [-3.2, 3.2]:
		for z in [-2.0, 1.8]:
			f.put("ceiling_light", Vector3(x, H - 0.01, z))
	f.commit(root)
	var lining := StandardMaterial3D.new()
	lining.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lining.albedo_color = Color(0.6, 0.55, 0.46)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(W, 0.006, D)), Vector3(0, H - 0.005, 0), lining)
	# door on the +Z wall: frame, glass, a lit EXIT sign and a mat
	var frame := CharacterBuilder.mat(Color(0.2, 0.12, 0.08), 0.7)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.2, 2.6, 0.1)), Vector3(0, 1.3, D * 0.5 - 0.06), CharacterBuilder.mat(Color(0.55, 0.75, 0.9), 0.2, true))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.2, 2.7, 0.14)), Vector3(-1.2, 1.35, D * 0.5 - 0.08), frame)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.2, 2.7, 0.14)), Vector3(1.2, 1.35, D * 0.5 - 0.08), frame)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.6, 0.2, 0.14)), Vector3(0, 2.7, D * 0.5 - 0.08), frame)
	CharacterBuilder.label(root, "EXIT", Vector3(0, 3.05, D * 0.5 - 0.14), 0.45, Color(0.4, 1.0, 0.5), true)
	SignFit.apply(root)   # sign text fits its board
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.0, 0.015, 1.0)), Vector3(0, 0.056, D * 0.5 - 0.8), CharacterBuilder.mat(Color(0.2, 0.2, 0.22), 1.0))
	# warm lights (no shadows: this room is cheap on purpose)
	for p in [Vector3(-3.2, 3.1, -1.0), Vector3(3.2, 3.1, -1.0), Vector3(0, 3.1, 2.8)]:
		var l := OmniLight3D.new()
		l.position = p
		l.omni_range = 9.0
		l.light_energy = 1.6
		l.light_color = Color(1.0, 0.92, 0.75)
		l.shadow_enabled = false
		root.add_child(l)
	return root


static func _block(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)


static func _slab(root: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3, material: Material) -> void:
	CharacterBuilder.mesh(root, CharacterBuilder.box(size), pos, material)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)
