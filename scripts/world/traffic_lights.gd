class_name TrafficLights
extends Node3D
## Working signals at every junction of three or more roads. One shared clock: north-south gets
## green, yellow, a beat of all-red, then east-west. Poles and lamps are a few MultiMeshes; changing
## a light only touches a material, so the whole town costs a handful of draw calls.

enum {GREEN, YELLOW, RED}

const GREEN_S := 9.0
const YELLOW_S := 2.5
const CLEAR_S := 1.0
const HALF := GREEN_S + YELLOW_S + CLEAR_S
const STOP_AT := 8.5        # car centre this far short of the junction centre = nose at the line

static var current: TrafficLights

var junctions: PackedVector3Array = []
var _clock := 0.0
var _lamps := {}            # [axis, colour] -> StandardMaterial3D
var _shown := [-1, -1]


## axis 0 = travelling north-south (along z), 1 = east-west (along x)
func colour(axis: int) -> int:
	var t := fposmod(_clock - HALF * axis, HALF * 2.0)
	if t < GREEN_S:
		return GREEN
	return YELLOW if t < GREEN_S + YELLOW_S else RED


## Should a car at `pos` heading `fwd` at `speed` be braking for a light?
func must_stop(pos: Vector3, fwd: Vector3, speed: float) -> bool:
	var axis := 0 if absf(fwd.z) >= absf(fwd.x) else 1
	var light := colour(axis)
	if light == GREEN:
		return false
	var dir := Vector3(0, 0, signf(fwd.z)) if axis == 0 else Vector3(signf(fwd.x), 0, 0)
	var brake := maxf(2.0, speed * speed / 14.0)
	for c in junctions:
		var to := c - pos
		var ahead := to.dot(dir)
		if ahead < STOP_AT - 1.0 or ahead > STOP_AT + brake:
			continue
		if absf(to.x * dir.z - to.z * dir.x) > 6.0:
			continue   # a junction on a parallel street
		# on yellow, a car already too close to stop sensibly carries on through
		return light == RED or ahead > STOP_AT + speed * speed / 28.0
	return false


func setup(graph: RoadGraph) -> void:
	current = self
	name = "TrafficLights"
	var heads: Array = []   # [pole base, direction of travel it faces, axis]
	for id in graph.astar.get_point_ids():
		var c := graph.node_pos(id)
		var legs: Array[Vector3] = []
		for other in graph.astar.get_point_connections(id):
			var d := graph.node_pos(other) - c
			if absf(d.x) < 1.0 or absf(d.z) < 1.0:
				legs.append(Vector3(signf(d.x) if absf(d.x) >= 1.0 else 0.0, 0, signf(d.z) if absf(d.z) >= 1.0 else 0.0))
		if legs.size() < 3:
			continue
		junctions.append(Vector3(c.x, 0, c.z))
		for leg in legs:
			var travel := -leg                               # cars on this leg drive this way, inbound
			var right := travel.cross(Vector3.UP)
			heads.append([Vector3(c.x, 0, c.z) + travel * 5.8 + right * 5.8, travel, 0 if absf(travel.z) > 0.5 else 1])
	_build(heads)
	_show()


func _build(heads: Array) -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.11, 0.12)
	var yellow_paint := StandardMaterial3D.new()
	yellow_paint.albedo_color = Color(0.8, 0.6, 0.08)
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var lamps := {}
	var body := StaticBody3D.new()
	add_child(body)
	for h: Array in heads:
		var base: Vector3 = h[0]
		var travel: Vector3 = h[1]
		var left := -travel.cross(Vector3.UP)
		var face := Basis.looking_at(travel, Vector3.UP)   # +Z of this basis looks back at the driver
		poles.append(Transform3D(Basis.IDENTITY, base + Vector3(0, 2.65, 0)))
		arms.append(Transform3D(face, base + left * 1.3 + Vector3(0, 5.2, 0)))
		var head := base + left * 2.5 + Vector3(0, 4.55, 0)
		boxes.append(Transform3D(face, head))
		for colour_id in 3:
			var key := [h[2], colour_id]
			if not lamps.has(key):
				lamps[key] = [] as Array[Transform3D]
			lamps[key].append(Transform3D(face, head + face.z * 0.17 + Vector3(0, 0.34 - colour_id * 0.34, 0)))
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.14
		cyl.height = 5.3
		shape.shape = cyl
		shape.position = base + Vector3(0, 2.65, 0)
		body.add_child(shape)
	var kit := _signal_meshes()
	if kit.size() == 3:   # modelled hardware (tools/blender/traffic_signal.py), materials included
		_batch(kit["Pole"], null, poles)
		_batch(kit["Arm"], null, arms)
		_batch(kit["Head"], null, boxes)
		_build_lenses(lamps)
		return
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.08
	pole_mesh.bottom_radius = 0.12
	pole_mesh.height = 5.3
	pole_mesh.radial_segments = 8
	pole_mesh.rings = 1
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(2.6, 0.1, 0.1)
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.44, 1.14, 0.3)
	_batch(pole_mesh, dark, poles)
	_batch(arm_mesh, dark, arms)
	_batch(box_mesh, yellow_paint, boxes)
	_build_lenses(lamps)


static func _signal_meshes() -> Dictionary:
	var out := {}
	const PATH := "res://assets/props/traffic_signal.glb"
	if not ResourceLoader.exists(PATH):
		return out
	var scene: Node = (load(PATH) as PackedScene).instantiate()
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		out[str(n.name)] = (n as MeshInstance3D).mesh
	scene.free()
	return out


func _build_lenses(lamps: Dictionary) -> void:
	var lens := SphereMesh.new()
	lens.radius = 0.13
	lens.height = 0.2
	lens.radial_segments = 10
	lens.rings = 4
	for key: Array in lamps:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lamps[key] = m
		_batch(lens, m, lamps[key])


func _batch(mesh: Mesh, mat: Material, where: Array[Transform3D]) -> void:
	if where.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = where.size()
	for i in where.size():
		mm.set_instance_transform(i, where[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 260.0
	add_child(node)


func _physics_process(delta: float) -> void:
	_clock += delta
	_show()


func _show() -> void:
	const LIT := [Color(0.2, 1.0, 0.45), Color(1.0, 0.75, 0.1), Color(1.0, 0.15, 0.1)]
	const ORDER := [RED, YELLOW, GREEN]   # top to bottom
	for axis in 2:
		var now := colour(axis)
		if now == _shown[axis]:
			continue
		_shown[axis] = now
		for slot in 3:
			var m: StandardMaterial3D = _lamps.get([axis, slot])
			if m != null:
				var c: int = ORDER[slot]
				m.albedo_color = LIT[c] if c == now else (LIT[c] as Color).darkened(0.82)


func _exit_tree() -> void:
	if current == self:
		current = null
