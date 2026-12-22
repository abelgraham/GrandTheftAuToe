extends Node3D
## Things that move on their own: flags, chimney smoke, hanging signs, and small birds that take off when
## somebody gets close. Cosmetic only (no collision); far things are hidden and skipped.

const FLAG_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec4 tint : source_color;
void vertex() {
	float k = UV.x;   // 0 at the pole
	VERTEX.z += sin(k * 7.0 - TIME * 6.0 + NODE_POSITION_WORLD.x) * 0.13 * k;
	VERTEX.y += sin(k * 4.0 - TIME * 4.0) * 0.04 * k - 0.08 * k * k;
}
void fragment() {
	ALBEDO = tint.rgb * (UV.y > 0.4 && UV.y < 0.6 ? 1.6 : 1.0);
	ROUGHNESS = 0.9;
}"""
const FLOCKS := [Vector3(-23, 0, -7.6), Vector3(12, 0, 8.3), Vector3(-49, 0, 17), Vector3(166, 0, -24), Vector3(-6, 0, -7.6)]

var rooms: Object = null   # Interiors, when the town has them
var _signs: Array[Node3D] = []
var _smoke: Array[CPUParticles3D] = []
var _birds: Array[Dictionary] = []
var _t := 0.0
var _slow := 0.0
var _mats := {}
var _flag_shader: Shader


func _ready() -> void:
	name = "AmbientMotion"
	_flag_shader = Shader.new()
	_flag_shader.code = FLAG_SHADER
	var flags := 0
	var chimneys := 0
	for s: Dictionary in (rooms.get("sites") if rooms != null else []):
		var xf: Transform3D = s["xf"]
		var type := str(s.get("type", ""))
		var front := float(s["depth"]) * 0.5
		var lat := float(s["lat"])
		if type in ["house", "apartment", "garage", "barn", "church"]:
			if chimneys < 24:
				chimneys += 1
				_add_smoke(xf * Vector3(lat * 0.24, float(s["ceil"]) + 1.6, -1.0))
		elif _signs.size() < 30:
			_add_sign(xf * Transform3D(Basis.IDENTITY, Vector3(float(s["door_off"]) + float(s["door_w"]) * 0.5 + 0.55, 3.1, front + 0.5)), _signs.size())
			if flags < 8 and _signs.size() % 3 == 0:
				flags += 1
				_add_flag(xf * Vector3(-lat * 0.5 + 0.35, 0.0, front + 0.45), xf.basis.get_euler().y)
	_add_flag(Vector3(172.5, 0, -23.0), 0.0)
	_add_flag(Vector3(33.0, 0, 8.6), 0.0)
	for at: Vector3 in FLOCKS:
		for i in 4:
			_add_bird(at + Vector3(randf_range(-1.3, 1.3), 0.0, randf_range(-0.8, 0.8)))


func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		_mats[c] = m
	return _mats[c]


func _box(parent: Node3D, size: Vector3, at: Vector3, c: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = at
	mi.visibility_range_end = 90.0
	parent.add_child(mi)
	return mi


func _add_flag(at: Vector3, yaw: float) -> void:
	var pole := Node3D.new()
	pole.position = at
	pole.rotation.y = yaw
	add_child(pole)
	_box(pole, Vector3(0.07, 5.2, 0.07), Vector3(0, 2.6, 0), Color(0.7, 0.72, 0.76))
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(1.3, 0.8)
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.subdivide_width = 10
	var mat := ShaderMaterial.new()
	mat.shader = _flag_shader
	mat.set_shader_parameter("tint", [Color(0.1, 0.22, 0.5), Color(0.6, 0.1, 0.1), Color(0.1, 0.4, 0.2)][get_child_count() % 3])
	var mi := MeshInstance3D.new()
	mi.mesh = cloth
	mi.material_override = mat
	mi.position = Vector3(0.69, 4.75, 0)
	mi.visibility_range_end = 110.0
	pole.add_child(mi)


func _add_sign(xf: Transform3D, n: int) -> void:
	var hinge := Node3D.new()
	hinge.transform = xf
	add_child(hinge)
	_box(hinge, Vector3(0.05, 0.05, 0.55), Vector3(0, 0.02, -0.24), Color(0.1, 0.1, 0.12))   # bracket to the wall
	var swing := Node3D.new()
	hinge.add_child(swing)
	_box(swing, Vector3(0.05, 0.46, 0.62), Vector3(0, -0.34, -0.02),
		[Color(0.55, 0.14, 0.12), Color(0.12, 0.32, 0.22), Color(0.15, 0.2, 0.42), Color(0.72, 0.55, 0.18)][n % 4])
	_box(swing, Vector3(0.06, 0.09, 0.44), Vector3(0, -0.34, -0.02), Color(0.93, 0.9, 0.78))
	for z in [-0.26, 0.22]:
		_box(swing, Vector3(0.02, 0.12, 0.02), Vector3(0, -0.06, z), Color(0.1, 0.1, 0.12))
	_signs.append(swing)


func _add_smoke(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	var puff := SphereMesh.new()
	puff.radius = 0.22
	puff.height = 0.44
	puff.radial_segments = 6
	puff.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	puff.material = mat
	p.mesh = puff
	p.amount = 12
	p.lifetime = 4.0
	p.preprocess = 4.0
	p.direction = Vector3(0.3, 1, 0.1)
	p.spread = 9.0
	p.gravity = Vector3(0.18, 0.05, 0.05)
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(0.82, 0.84, 0.88, 0.45))
	fade.set_color(1, Color(0.9, 0.92, 0.95, 0.0))
	p.color_ramp = fade
	p.position = at
	p.emitting = false
	p.visible = false
	add_child(p)
	_smoke.append(p)


func _add_bird(at: Vector3) -> void:
	var b := Node3D.new()
	b.position = at
	b.rotation.y = randf() * TAU
	add_child(b)
	var dark := Color(0.16, 0.15, 0.17)
	_box(b, Vector3(0.11, 0.1, 0.2), Vector3(0, 0.1, 0), dark)
	var head := _box(b, Vector3(0.08, 0.08, 0.08), Vector3(0, 0.18, -0.1), dark)
	_box(head, Vector3(0.025, 0.025, 0.06), Vector3(0, -0.01, -0.06), Color(0.95, 0.65, 0.2))
	var wings: Array = []
	for s in [-1.0, 1.0]:
		var w := Node3D.new()
		w.position = Vector3(s * 0.05, 0.13, 0)
		b.add_child(w)
		_box(w, Vector3(0.14, 0.015, 0.1), Vector3(s * 0.07, 0, 0), Color(0.3, 0.29, 0.32))
		wings.append(w)
	_birds.append({"n": b, "home": at, "head": head, "wings": wings, "fly": -1.0, "vel": Vector3.ZERO, "seed": randf() * 9.0})


func _process(dt: float) -> void:
	_t += dt
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var who := player.global_position if player != null else eye
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.5
		for p in _smoke:
			var near := eye.distance_squared_to(p.position) < 4900.0
			p.visible = near
			p.emitting = near
	for i in _signs.size():
		var s := _signs[i]
		if eye.distance_squared_to((s.get_parent() as Node3D).position) < 2500.0:
			s.rotation.x = sin(_t * 1.6 + i * 1.3) * 0.11 + sin(_t * 3.7 + i) * 0.04
	for b in _birds:
		var n: Node3D = b["n"]
		var home: Vector3 = b["home"]
		var fly: float = b["fly"]
		var d2 := eye.distance_squared_to(n.position)
		if fly < 0.0:
			if d2 > 3600.0:
				continue
			if who.distance_squared_to(n.position) < 30.0:   # startled
				var away := n.position - who
				away.y = 0.0
				away = (away.normalized() if away.length() > 0.1 else Vector3.RIGHT).rotated(Vector3.UP, randf_range(-0.7, 0.7))
				b["vel"] = away * randf_range(4.0, 6.0) + Vector3.UP * randf_range(2.5, 4.0)
				b["fly"] = 0.0
				n.rotation.y = atan2(-away.x, -away.z)
				continue
			var k: float = _t * 1.1 + float(b["seed"])
			n.position.y = maxf(0.0, sin(k * 5.0)) * 0.05 if fmod(k, 4.0) < 0.7 else 0.0   # hop
			(b["head"] as Node3D).position.y = 0.18 - (0.08 * absf(sin(k * 9.0)) if fmod(k, 6.0) > 4.6 else 0.0)   # peck
		else:
			b["fly"] = fly + dt
			if fly < 5.0:
				n.position += (b["vel"] as Vector3) * dt
				for j in 2:
					(b["wings"][j] as Node3D).rotation.z = sin(_t * 28.0) * 0.9 * (-1.0 if j == 0 else 1.0)
			else:
				n.visible = false
				if fly > 25.0 and who.distance_squared_to(home) > 400.0:
					n.position = home
					n.visible = true
					b["fly"] = -1.0
					for w: Node3D in b["wings"]:
						w.rotation.z = 0.0
