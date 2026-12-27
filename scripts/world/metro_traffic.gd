extends Node3D
## Light ambient traffic on US 10, two downtown streets and the airport road: one MultiMesh, solid bodies,
## cars that wait for whoever is ahead of them. Asleep (nothing moves, nothing drawn) while the camera is
## far from the metro. Story game only.

const Kit := preload("res://scripts/world/metro_kit.gd")
const WAKE := 260.0
## Lanes as [polyline, cars]; lane_lines() keeps every car to the right of the road it follows.
static func lane_lines() -> Array:
	var out: Array = []
	for road: Array in [[SouthMetro.highway(), 2], [PackedVector2Array([Vector2(102, 444), Vector2(466, 444)]), 3],
			[PackedVector2Array([Vector2(102, 520), Vector2(466, 520)]), 2], [PackedVector2Array([Vector2(280, 526), Vector2(280, 650)]), 1],
			[SouthMetro.street(585.0), 1]]:
		var line: PackedVector2Array = Kit.resample(road[0], 6.0)
		for way in 2:
			var lane := PackedVector2Array()
			for i in line.size():
				lane.append(line[i] + Kit._right(line, i) * 2.6)
			out.append([lane, road[1]])
			line.reverse()
	return out


var cars: Array = []   # [lane, length, along, speed, body]
var _mm: MultiMeshInstance3D
var _glow_mm: MultiMeshInstance3D
var _awake := true


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 169
	for l: Array in lane_lines():
		var lane: PackedVector2Array = l[0]
		var length := 0.0
		for i in lane.size() - 1:
			length += lane[i].distance_to(lane[i + 1])
		for i in int(l[1]):
			var body := AnimatableBody3D.new()
			body.sync_to_physics = false
			body.collision_layer = 1
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(1.9, 1.5, 4.4)
			cs.shape = sh
			cs.position.y = 0.8
			body.add_child(cs)
			add_child(body)
			cars.append([lane, length, length * (i + rng.randf() * 0.5) / int(l[1]), rng.randf_range(7.0, 10.0), body])
	var tints := [Color(0.55, 0.08, 0.08), Color(0.1, 0.2, 0.45), Color(0.6, 0.62, 0.66), Color(0.75, 0.55, 0.15), Color(0.8, 0.82, 0.85)]
	for glow in [false, true]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Kit.mesh("car__glow" if glow else "car")
		mm.instance_count = cars.size()
		for i in cars.size():
			mm.set_instance_color(i, Color.WHITE if glow else tints[i % tints.size()])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = Kit.material(glow)
		# one box round every lane, so moving instances never leave the culling bounds
		mi.custom_aabb = AABB(Vector3(90, 0, 55), Vector3(390, 3, 650))
		add_child(mi)
		if glow:
			_glow_mm = mi
		else:
			_mm = mi
	_step(0.0, Vector3.INF)


func _physics_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var near := p.x > 90.0 - WAKE and p.x < 480.0 + WAKE and p.z > 80.0 - WAKE * 0.6 and p.z < 700.0 + WAKE
	if near != _awake:
		_awake = near
		visible = near
		for c: Array in cars:
			(c[4] as AnimatableBody3D).process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	if not near:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var who := Vector3.INF
	if player != null:
		var ride: Variant = player.get("in_vehicle")
		who = (ride as Node3D).global_position if ride != null else player.global_position
	_step(delta, who)


func _step(delta: float, who: Vector3) -> void:
	for i in cars.size():
		var c: Array = cars[i]
		var here: Array = Kit.at_length(c[0], c[2])
		var at: Vector2 = here[0]
		var dir: Vector2 = here[1]
		var to := Vector2(who.x, who.z) - at
		var ahead := to.dot(dir)
		var waiting: bool = who.y < 3.0 and ahead > 0.0 and ahead < 11.0 and absf(to.dot(dir.orthogonal())) < 2.2
		if not waiting:
			c[2] = fposmod(float(c[2]) + float(c[3]) * delta, float(c[1]))
		var xf := Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(at.x, 0.04, at.y))
		_mm.multimesh.set_instance_transform(i, xf)
		_glow_mm.multimesh.set_instance_transform(i, xf)
		(c[4] as AnimatableBody3D).transform = xf
