class_name VehicleBuilder
extends RefCounted
## Procedural older sedans (boxy, chrome, dated) and police cruisers. Faces -Z.

static func _m(c: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func build_sedan(body_color: Color, police := false) -> Node3D:
	var root := Node3D.new()
	var body := _m(body_color, 0.45, 0.3)
	var glass := _m(Color(0.1, 0.14, 0.2, 0.5), 0.1)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var chrome := _m(Color(0.85, 0.87, 0.9), 0.2, 0.8)
	var rubber := _m(Color(0.05, 0.05, 0.05), 0.9)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.9, 0.6, 4.7)), Vector3(0, 0.62, 0), body)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.66, 0.55, 2.3)), Vector3(0, 1.17, 0.35), glass)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.7, 0.08, 2.3)), Vector3(0, 1.47, 0.35), body)  # roof
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.96, 0.18, 0.2)), Vector3(0, 0.45, -2.35), chrome)
	CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.96, 0.18, 0.2)), Vector3(0, 0.45, 2.35), chrome)
	for sx in [-1, 1]:
		for sz in [-1.4, 1.5]:
			var w := CharacterBuilder.mesh(root, CharacterBuilder.cyl(0.34, 0.34, 0.24, 14), Vector3(sx * 0.95, 0.34, sz), rubber, Vector3(0, 0, PI / 2.0))
			w.name = "Wheel"
		CharacterBuilder.mesh(root, CharacterBuilder.sphere(0.14), Vector3(sx * 0.65, 0.7, -2.33), _m(Color(1, 0.95, 0.7), 0.2), Vector3.ZERO)
		var tl := _m(Color(0.8, 0.05, 0.05), 0.3)
		tl.emission_enabled = true
		tl.emission = Color(0.5, 0.0, 0.0)
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.4, 0.12, 0.05)), Vector3(sx * 0.65, 0.75, 2.36), tl)
	_interior(root, police)
	if police:
		var white := _m(Color(0.93, 0.93, 0.95), 0.5)
		CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(1.94, 0.35, 1.5)), Vector3(0, 0.6, 0.2), white)
		var red := _m(Color(1, 0.1, 0.1))
		red.emission_enabled = true
		red.emission = Color(1, 0, 0)
		red.emission_energy_multiplier = 2.0
		var blue := _m(Color(0.1, 0.2, 1.0))
		blue.emission_enabled = true
		blue.emission = Color(0.1, 0.2, 1.0)
		blue.emission_energy_multiplier = 2.0
		var r := CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.4, 0.14, 0.3)), Vector3(-0.3, 1.58, 0.35), red)
		r.name = "LightRed"
		var b := CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.4, 0.14, 0.3)), Vector3(0.3, 1.58, 0.35), blue)
		b.name = "LightBlue"
	return root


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
