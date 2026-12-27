extends Node3D
## Traffic on US 10, two downtown streets and the airport road. Real cars with drivers, so they look like
## every other car and can be carjacked. While they keep to their lane they are moved along it (no physics);
## taking one, or wrecking it, hands it over to the normal Vehicle simulation for good. Asleep while the
## camera is far from the metro. Story game only.

const Kit := preload("res://scripts/world/metro_kit.gd")
const WAKE := 260.0
const DRAW := 160.0     # metres: cars further than this are hidden
const FULL := 45.0      # beyond this: one cheap mesh, no driver


## The WorldBuilder this hangs under (tests build it without a "current scene").
func _world() -> WorldBuilder:
	var n := get_parent()
	while not n is WorldBuilder:
		n = n.get_parent()
	return n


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


var cars: Array = []   # [lane, length, along, speed, Vehicle]
var _awake := true
var _built := false


func _build() -> void:
	_built = true
	var graph: RoadGraph = _world().graph
	var rng := RandomNumberGenerator.new()
	rng.seed = 169
	var mix: Array = VehicleBuilder.TRAFFIC_MIX
	var tints := [Color(0.55, 0.08, 0.08), Color(0.1, 0.2, 0.45), Color(0.6, 0.62, 0.66), Color(0.12, 0.3, 0.2), Color(0.8, 0.82, 0.85)]
	for l: Array in lane_lines():
		var lane: PackedVector2Array = l[0]
		var length := 0.0
		for i in lane.size() - 1:
			length += lane[i].distance_to(lane[i + 1])
		for i in int(l[1]):
			var n := cars.size()
			var v := Vehicle.new()
			v.style = mix[n % mix.size()]
			v.body_color = Color(0.95, 0.72, 0.03) if v.style == "taxi" else tints[n % tints.size()]
			v.traffic = true
			v.enterable = false
			v.owned = true
			v.graph = graph
			var along := length * (i + rng.randf() * 0.5) / int(l[1])
			var here: Array = Kit.at_length(lane, along)
			v.position = Vector3(here[0].x, 0.04, here[0].y)
			v.rotation.y = atan2(-here[1].x, -here[1].y)
			add_child(v)
			v.seat_occupant(900 + n)
			v.set_physics_process(false)
			var far := SouthMetro.stand_in(v.body_color)
			far.visibility_range_begin = 0.0   # switched here, by camera distance
			far.visible = false
			v.add_child(far)
			cars.append([lane, length, along, rng.randf_range(7.0, 10.0), v])


func _physics_process(delta: float) -> void:
	if not _built:
		_build()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var near := p.x > 90.0 - WAKE and p.x < 480.0 + WAKE and p.z > 80.0 - WAKE * 0.6 and p.z < 700.0 + WAKE
	if near != _awake:
		_awake = near
		for c: Array in cars:
			var car: Vehicle = c[4]
			car.visible = near
			car.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	if not near:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var who := Vector3.INF
	if player != null:
		var ride: Variant = player.get("in_vehicle")
		who = (ride as Node3D).global_position if ride != null else player.global_position
	_step(delta, who, p)


func _step(delta: float, who: Vector3, eye: Vector3) -> void:
	for i in range(cars.size() - 1, -1, -1):
		var c: Array = cars[i]
		var car: Vehicle = c[4]
		if not car.traffic or car.driver != null or car.shoved() or float(car.get_meta("crash_damage", 0.0)) > 0.0:
			_release(i)
			continue
		var here: Array = Kit.at_length(c[0], c[2])
		var dir: Vector2 = here[1]
		var to := Vector2(who.x, who.z) - (here[0] as Vector2)
		var ahead := to.dot(dir)
		var waiting: bool = who.y < 3.0 and ahead > 0.0 and ahead < 11.0 and absf(to.dot(dir.orthogonal())) < 2.2
		# somebody beside the door stops it too, so it can be carjacked
		waiting = waiting or (who.y < 3.0 and to.length() < 4.0)
		car.speed = 0.0 if waiting else float(c[3])
		if not waiting:
			c[2] = fposmod(float(c[2]) + float(c[3]) * delta, float(c[1]))
		here = Kit.at_length(c[0], c[2])
		var at := Vector3(here[0].x, 0.04, here[0].y)
		var jumped := car.global_position.distance_squared_to(at) > 100.0   # end of the lane: back to the start
		car.global_position = at
		car.rotation = Vector3(0, atan2(-here[1].x, -here[1].y), 0)
		if jumped:
			car.reset_physics_interpolation()
		var d := eye.distance_squared_to(at)
		car.visible = d < DRAW * DRAW
		_detail(car, d < FULL * FULL)
		if car.model.visible:
			car._update_visuals(delta, 0.0)


## Taken or hit: it stops being lane traffic and lives on as an ordinary car.
func _release(i: int) -> void:
	var car: Vehicle = cars[i][4]
	cars.remove_at(i)
	car.visible = true
	_detail(car, true)
	car.get_node("StandIn").queue_free()
	car.process_mode = Node.PROCESS_MODE_INHERIT
	car.set_physics_process(true)
	var actors: Variant = _world().get_parent().get("actors")
	if actors != null:
		car.reparent(actors)


func _detail(car: Vehicle, full: bool) -> void:
	car.model.visible = full
	if car.occupant != null:
		car.occupant.visible = full
	(car.get_node("StandIn") as Node3D).visible = not full
