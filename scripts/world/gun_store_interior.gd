extends RefCounted
## Walleye Arms interior: a self-contained room built far outside the playable district and
## reached through the front door (see Game._enter_building). Local frame: the door is on the
## +Z wall, the counter and gun wall face it, so a player who walks in faces -Z, into the shop.
## Everything solid is on collision layer 1 like the rest of the world.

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
	# wainscot along the walls
	for sx in [-1, 1]:
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.1, 1.1, D)), Vector3(sx * (W * 0.5 - 0.05), 0.55, 0), wood)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(W, 1.1, 0.1)), Vector3(0, 0.55, -D * 0.5 + 0.05), wood)
	# counter (solid) with a lighter top
	_slab(root, body, Vector3(0, 0.5, -2.7), Vector3(6.4, 1.0, 0.9), wood)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(6.6, 0.08, 1.1)), Vector3(0, 1.04, -2.7), CharacterBuilder.mat(Color(0.75, 0.6, 0.4), 0.5))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.5, 0.35, 0.4)), Vector3(2.4, 1.26, -2.7), CharacterBuilder.mat(Color(0.2, 0.22, 0.25), 0.4))  # till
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
		var x := -4.0 + i * 8.0 / maxf(1.0, guns.size() - 1.0)   # spread along the wall
		var d: Dictionary = Weapons.DEFS[id]
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.75, 1.0, 0.08)), Vector3(x, 2.1, -D * 0.5 + 0.1), CharacterBuilder.mat(Color(0.14, 0.12, 0.1), 0.7))
		var gun := Node3D.new()
		gun.position = Vector3(x, 2.1, -D * 0.5 + 0.2)
		root.add_child(gun)
		var col: Color = d["color"]
		CharacterBuilder.mesh(gun, CharacterBuilder.box(Vector3(1.4, 0.18, 0.14)), Vector3(0, 0.12, 0), CharacterBuilder.mat(col, 0.5))
		CharacterBuilder.mesh(gun, CharacterBuilder.box(Vector3(0.22, 0.4, 0.14)), Vector3(-0.5, -0.12, 0), CharacterBuilder.mat(col.darkened(0.4), 0.6))
		CharacterBuilder.label(root, "%s  $%d" % [d["name"], int(d["price"])], Vector3(x, 1.45, -D * 0.5 + 0.18), 0.32, Color(1.0, 0.9, 0.55))
	# shop sign above the gun wall
	CharacterBuilder.label(root, "WALLEYE ARMS", Vector3(0, 3.05, -D * 0.5 + 0.2), 0.8, Color(1.0, 0.86, 0.45))
	# ammo shelves along the east wall
	for k in 3:
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.5, 0.06, 3.2)), Vector3(W * 0.5 - 0.35, 0.9 + k * 0.6, 0.6), wood)
		for j in 5:
			CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.3, 0.22, 0.4)), Vector3(W * 0.5 - 0.35, 1.04 + k * 0.6, -0.8 + j * 0.62),
				CharacterBuilder.mat(Color.from_hsv(0.08 + 0.12 * ((j + k) % 3), 0.6, 0.7), 0.7))
	# door on the +Z wall: frame, glass, a lit EXIT sign and a mat
	var frame := CharacterBuilder.mat(Color(0.2, 0.12, 0.08), 0.7)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.2, 2.6, 0.1)), Vector3(0, 1.3, D * 0.5 - 0.06), CharacterBuilder.mat(Color(0.55, 0.75, 0.9), 0.2, true))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.2, 2.7, 0.14)), Vector3(-1.2, 1.35, D * 0.5 - 0.08), frame)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.2, 2.7, 0.14)), Vector3(1.2, 1.35, D * 0.5 - 0.08), frame)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.6, 0.2, 0.14)), Vector3(0, 2.7, D * 0.5 - 0.08), frame)
	CharacterBuilder.label(root, "EXIT", Vector3(0, 3.05, D * 0.5 - 0.14), 0.45, Color(0.4, 1.0, 0.5), true)
	SignFit.apply(root)   # sign text fits its board
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.0, 0.03, 1.0)), Vector3(0, 0.015, D * 0.5 - 0.8), CharacterBuilder.mat(Color(0.2, 0.2, 0.22), 1.0))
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


static func _slab(root: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3, material: Material) -> void:
	CharacterBuilder.mesh(root, CharacterBuilder.box(size), pos, material)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)
