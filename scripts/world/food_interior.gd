extends RefCounted
## Interiors for the food businesses: the Cheese Curd Emporium ("curd_shop") and the Hotdish Hut
## ("diner"). Same room layout and anchor points as the gun store (door on +Z, counter and clerk
## facing it) so entering, leaving and robbing work identically; the dressing differs.
## Solid things are on collision layer 1.

const Kit := preload("res://scripts/gfx/furniture_kit.gd")
const W := 12.0
const D := 10.0
const H := 3.6
const T := 0.3
const EXIT_LOCAL := Vector3(0, 0, 4.3)
const COUNTER_LOCAL := Vector3(0, 0, -1.4)
const TILL_LOCAL := Vector3(2.4, 0, -2.0)
## Counter stools (local, facing the counter at -Z): sit on one with E and the waitress takes your order.
const STOOLS := [Vector3(-2.4, 0, -1.7), Vector3(-1.2, 0, -1.7), Vector3(0.0, 0, -1.7), Vector3(1.2, 0, -1.7)]   # the fifth, decorative, stool sits by the till


static func build(kind: String) -> Node3D:
	var curds := kind == "curd_shop"
	var root := Node3D.new()
	root.name = "Interior_" + kind
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	var wall := CharacterBuilder.mat(Color(0.93, 0.8, 0.45) if curds else Color(0.82, 0.3, 0.25), 0.95)
	var wood := CharacterBuilder.mat(Color(0.45, 0.28, 0.16), 0.8)
	var floor_a := CharacterBuilder.mat(Color(0.82, 0.78, 0.7) if curds else Color(0.15, 0.15, 0.17), 0.9)
	var floor_b := CharacterBuilder.mat(Color(0.6, 0.55, 0.45) if curds else Color(0.85, 0.85, 0.82), 0.9)
	var ceil_m := CharacterBuilder.mat(Color(0.9, 0.88, 0.82), 1.0)
	_slab(root, body, Vector3(0, -0.15, 0), Vector3(W + 2 * T, 0.3, D + 2 * T), floor_a)
	# a covering clear of the ground and of the street slabs the metro lays out here (top 0.04)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(W, 0.048, D)), Vector3(0, 0.024, 0), floor_a)
	# checker floor: alternating tiles drawn over the slab
	for ix in 6:
		for iz in 5:
			if (ix + iz) % 2 == 0:
				CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.0, 0.008, 2.0)), Vector3(-5.0 + ix * 2.0, 0.051, -4.0 + iz * 2.0), floor_b)
	_slab(root, body, Vector3(0, H + 0.15, 0), Vector3(W + 2 * T, 0.3, D + 2 * T), ceil_m)
	_slab(root, body, Vector3(0, H * 0.5, -D * 0.5 - T * 0.5), Vector3(W + 2 * T, H, T), wall)
	_slab(root, body, Vector3(0, H * 0.5, D * 0.5 + T * 0.5), Vector3(W + 2 * T, H, T), wall)
	_slab(root, body, Vector3(-W * 0.5 - T * 0.5, H * 0.5, 0), Vector3(T, H, D), wall)
	_slab(root, body, Vector3(W * 0.5 + T * 0.5, H * 0.5, 0), Vector3(T, H, D), wall)
	var f := Kit.new()
	var seat := Color(0.3, 0.45, 0.65) if curds else Color(0.7, 0.14, 0.13)
	# counter (solid) and till
	_block(body, Vector3(0, 0.5, -2.7), Vector3(6.4, 1.0, 0.9))
	for i in 6:
		f.put("counter_body", Vector3(-3.2 + (i + 0.5) * 6.4 / 6.0, 0, -2.7), 0.0, Vector3(6.4 / 6.0, 1.0 / 1.1, 0.9 / 0.95), Color(0.5, 0.32, 0.18))
		f.put("counter_top", Vector3(-3.3 + (i + 0.5) * 1.1, 1.0, -2.7), 0.0, Vector3(1.1, 1.14, 1.0), Color(0.9, 0.85, 0.7))
	f.put("register", Vector3(TILL_LOCAL.x, 1.08, -2.72))
	# staff: an apron for the curd counter, a cook's hat for the diner
	var clerk := CharacterBuilder.build_person(Color(0.95, 0.95, 0.9) if curds else Color(0.9, 0.9, 0.92), Color(0.2, 0.2, 0.3),
		Color(0.9, 0.2, 0.2) if curds else Color(1, 1, 1))
	clerk.name = "Clerk"
	clerk.position = Vector3(-0.8, 0, -3.5)
	clerk.rotation.y = PI
	root.add_child(clerk)
	preload("res://scripts/gfx/anim_life.gd").give(clerk, "clerk")
	# the menu board on the back wall lists the real items and prices
	var items := FoodShop.catalog(kind)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(5.2, 1.5, 0.08)), Vector3(0, 1.95, -D * 0.5 + 0.1), CharacterBuilder.mat(Color(0.1, 0.1, 0.12), 0.6))
	var lines := ""
	for it in items:
		lines += "%s  $%d\n" % [it["name"], int(it["price"])]
	CharacterBuilder.label(root, lines.strip_edges(), Vector3(0, 1.95, -D * 0.5 + 0.18), 0.22, Color(1.0, 0.95, 0.7))
	CharacterBuilder.label(root, FoodShop.title(kind), Vector3(0, 3.1, -D * 0.5 + 0.2), 0.7, Color(1.0, 0.86, 0.45) if not curds else Color(0.7, 0.3, 0.05))
	if curds:
		# a cheese-wheel stack on the counter and bags of curds on the wall
		f.put("cheese_stack", Vector3(-2.5, 1.08, -2.72))
		for k in 3:
			f.put("curd_shelf", Vector3(-4.0, 1.25 + k * 0.5, -D * 0.5 + 0.17))
		f.put("fridge", Vector3(4.6, 0, -D * 0.5 + 0.34), 0.0, Vector3.ONE, Color(0.9, 0.9, 0.88))
	else:
		f.put("coffee_machine", Vector3(-2.3, 1.08, -2.8), PI)
		f.put("shelf_dishes", Vector3(-4.3, 0, -D * 0.5 + 0.26), 0.0, Vector3.ONE, Color(0.5, 0.32, 0.18))
		f.put("fridge", Vector3(4.6, 0, -D * 0.5 + 0.34), 0.0, Vector3.ONE, Color(0.9, 0.9, 0.88))
	for x in [-1.8, 0.6]:
		f.put("condiments", Vector3(x, 1.08, -2.4))
	# a row of counter stools along the front of the counter (both shops: you can sit and order)
	for j in 5:
		f.put("counter_stool", Vector3(-2.4 + j * 1.2, 0, -1.7), 0.0, Vector3.ONE, seat)
	# tables and chairs for sitting around (solid tables, you can walk between them)
	for spot in [Vector3(-4.2, 0, 0.6), Vector3(-4.2, 0, 2.8), Vector3(4.2, 0, 0.6), Vector3(4.2, 0, 2.8)]:
		_block(body, spot + Vector3(0, 0.38, 0), Vector3(1.1, 0.76, 1.1))
		f.put("table_diner", spot, 0.0, Vector3.ONE, Color(0.93, 0.9, 0.8))
		f.put("condiments", spot + Vector3(-0.04, 0.805, -0.2))
		for sx in [-1.0, 1.0]:
			f.put("diner_chair", spot + Vector3(sx * 0.95, 0, 0), -sx * PI / 2.0, Vector3.ONE, seat)
	for sx in [-1.0, 1.0]:
		f.put("plant", Vector3(sx * (W * 0.5 - 0.45), 0, D * 0.5 - 0.5))
	for x in [-3.2, 3.2]:
		for z in [-2.0, 1.8]:
			f.put("ceiling_light", Vector3(x, H - 0.01, z))
	f.commit(root)
	var lining := StandardMaterial3D.new()
	lining.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lining.albedo_color = Color(0.6, 0.55, 0.46)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(W, 0.006, D)), Vector3(0, H - 0.005, 0), lining)
	# door on the +Z wall
	var frame := CharacterBuilder.mat(Color(0.2, 0.12, 0.08), 0.7)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.2, 2.6, 0.1)), Vector3(0, 1.3, D * 0.5 - 0.06), CharacterBuilder.mat(Color(0.55, 0.75, 0.9), 0.2, true))
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.2, 2.7, 0.14)), Vector3(-1.2, 1.35, D * 0.5 - 0.08), frame)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.2, 2.7, 0.14)), Vector3(1.2, 1.35, D * 0.5 - 0.08), frame)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.6, 0.2, 0.14)), Vector3(0, 2.7, D * 0.5 - 0.08), frame)
	CharacterBuilder.label(root, "EXIT", Vector3(0, 3.05, D * 0.5 - 0.14), 0.45, Color(0.4, 1.0, 0.5), true)
	SignFit.apply(root)   # sign text fits its board
	for pos in [Vector3(-3.2, 3.1, -1.0), Vector3(3.2, 3.1, -1.0), Vector3(0, 3.1, 2.8)]:
		var l := OmniLight3D.new()
		l.position = pos
		l.omni_range = 9.0
		l.light_energy = 1.5
		l.light_color = Color(1.0, 0.93, 0.78)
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
