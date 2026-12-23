class_name SnowPiles
extends Node3D
## Snow you can plough through. Every drift and pile is one instance of a shared dome; walking, running, Oz or a
## car crushes it flat (with a burst of powder and a crunch), and it slowly drifts back once nobody is around.

const CELL := 48.0
const GRID := 4.0          # lookup cell: a mover only ever tests the few piles around it
const ACTIVE := 45.0       # nothing further than this from the camera is crushed (nobody can see it)
const REGROW_AFTER := 45.0

var _pending: Array = []                 # [transform, colour]
var _chunks := {}                        # Vector2i -> {mm, items: [{t, r, squash, at}]}
var _puffs: Array[CPUParticles3D] = []
var _next_puff := 0
var _crunch: AudioStreamPlayer3D
var _clock := 0.0
var _flat: Array = []                    # items currently below full height
var _grid := {}                          # Vector2i(GRID cell) -> [items]
var _movers: Array = []
var _movers_at := -1.0
var _tick := 0


static func of(world: Node) -> SnowPiles:
	var found := world.get_node_or_null("SnowPiles") as SnowPiles
	if found == null:
		found = SnowPiles.new()
		found.name = "SnowPiles"
		world.add_child(found)
	return found


func add(xf: Transform3D, color: Color) -> void:
	_pending.append([xf, color])
	if _pending.size() == 1:
		_flush.call_deferred()


func _flush() -> void:
	var by_chunk := {}
	for p: Array in _pending:
		var at: Vector3 = (p[0] as Transform3D).origin
		var key := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
		if not by_chunk.has(key):
			by_chunk[key] = []
		by_chunk[key].append(p)
	_pending.clear()
	var dome := SphereMesh.new()
	dome.radius = 0.5
	dome.height = 1.0
	dome.radial_segments = 10
	dome.rings = 5
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	dome.material = mat
	for key: Vector2i in by_chunk:
		var list: Array = by_chunk[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = dome
		mm.instance_count = list.size()
		var items := []
		for i in list.size():
			var xf: Transform3D = list[i][0]
			mm.set_instance_transform(i, xf)
			mm.set_instance_color(i, list[i][1])
			var s := xf.basis.get_scale()
			var item := {"t": xf, "r": (s.x + s.z) * 0.22, "squash": 1.0, "at": 0.0, "mm": mm, "i": i}
			items.append(item)
			var cell := Vector2i(floori(xf.origin.x / GRID), floori(xf.origin.z / GRID))
			if not _grid.has(cell):
				_grid[cell] = []
			_grid[cell].append(item)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = 160.0
		add_child(mmi)
		_chunks[key] = items


func _ready() -> void:
	for i in 6:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.amount = 22
		p.lifetime = 0.7
		p.explosiveness = 0.95
		p.direction = Vector3.UP
		p.spread = 65.0
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 3.2
		p.gravity = Vector3(0, -7.0, 0)
		var q := SphereMesh.new()
		q.radius = 0.05
		q.height = 0.1
		q.radial_segments = 5
		q.rings = 3
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.96, 0.97, 1.0)
		m.roughness = 1.0
		q.material = m
		p.mesh = q
		add_child(p)
		_puffs.append(p)
	_crunch = AudioStreamPlayer3D.new()
	_crunch.stream = AudioGen.step("snow", 0)
	_crunch.volume_db = 2.0
	add_child(_crunch)


func _physics_process(delta: float) -> void:
	_clock += delta
	_tick += 1
	if _tick % 4 != 0:
		return   # fifteen checks a second is plenty for snow
	delta *= 4.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	if _clock - _movers_at > 0.5:   # who is near is re-read twice a second, not every tick
		_movers_at = _clock
		_movers.clear()
		for group in ["player", "oz", "pedestrians", "vehicles", "police_cars"]:
			for n in get_tree().get_nodes_in_group(group):
				if n is Node3D and (n as Node3D).global_position.distance_squared_to(eye) < ACTIVE * ACTIVE:
					_movers.append([n, 1.35 if group in ["vehicles", "police_cars"] else 0.32])
	for m: Array in _movers:
		if not is_instance_valid(m[0]):
			continue
		var at: Vector3 = (m[0] as Node3D).global_position
		var reach: float = float(m[1]) + 1.6
		for gx in range(floori((at.x - reach) / GRID), floori((at.x + reach) / GRID) + 1):
			for gz in range(floori((at.z - reach) / GRID), floori((at.z + reach) / GRID) + 1):
				for item: Dictionary in _grid.get(Vector2i(gx, gz), []):
					var o: Vector3 = (item["t"] as Transform3D).origin
					var near: float = float(item["r"]) + float(m[1])
					if (at.x - o.x) * (at.x - o.x) + (at.z - o.z) * (at.z - o.z) < near * near and absf(at.y - o.y) < 2.0:
						_crush(item, at)
	for i in range(_flat.size() - 1, -1, -1):
		var item: Dictionary = _flat[i]
		if _clock - float(item["at"]) > REGROW_AFTER:
			item["squash"] = minf(1.0, float(item["squash"]) + delta * 0.08)
			_apply(item)
			if item["squash"] >= 1.0:
				_flat.remove_at(i)


func _crush(item: Dictionary, by: Vector3) -> void:
	item["at"] = _clock
	if float(item["squash"]) <= 0.16:
		return
	if float(item["squash"]) >= 1.0:
		_flat.append(item)
	if float(item["squash"]) > 0.55:   # first impact: throw powder
		var p := _puffs[_next_puff]
		_next_puff = (_next_puff + 1) % _puffs.size()
		p.global_position = Vector3(by.x, (item["t"] as Transform3D).origin.y + 0.2, by.z)
		p.restart()
		_crunch.global_position = p.global_position
		_crunch.pitch_scale = randf_range(0.7, 1.0)
		_crunch.play()
	item["squash"] = maxf(0.14, float(item["squash"]) * 0.55)
	_apply(item)


func _apply(item: Dictionary) -> void:
	var xf: Transform3D = item["t"]
	var k: float = item["squash"]
	var spread := 1.0 + (1.0 - k) * 0.25   # crushed snow slumps outward
	(item["mm"] as MultiMesh).set_instance_transform(item["i"], Transform3D(xf.basis.scaled_local(Vector3(spread, k, spread)), xf.origin))
