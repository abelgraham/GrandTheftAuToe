class_name RoadGraph
extends RefCounted
## Simple road graph: intersections + dead-end nodes joined along road centerlines.

var astar := AStar3D.new()
var ends: Array[int] = []
var count := 0


func build(x_lines: Array, z_lines: Array, x_min: float, x_max: float, z_min: float, z_max: float) -> void:
	var ids := {}
	for x: float in x_lines:
		for z: float in z_lines:
			ids[Vector2(x, z)] = _add(Vector3(x, 0, z), false)
	# Vertical roads (constant x) run z_min..z_max; horizontal roads run x_min..x_max.
	for x: float in x_lines:
		var col: Array = []
		var top := _add(Vector3(x, 0, z_min), true)
		col.append(top)
		for z: float in z_lines:
			col.append(ids[Vector2(x, z)])
		_chain(col)
	for z: float in z_lines:
		var row: Array = []
		var west := _add(Vector3(x_min, 0, z), true)
		row.append(west)
		for x: float in x_lines:
			row.append(ids[Vector2(x, z)])
		var east := _add(Vector3(x_max, 0, z), true)
		row.append(east)
		_chain(row)


## Continues the east-west road at `z` past the old east dead end: that end node is moved to xs[0]
## and the road runs on through the rest of `xs` (the last one becomes the new dead end). `shared`
## maps Vector2(x, z) -> existing node ids so Benton Drive's junctions are the same nodes.
func extend_east(z: float, xs: Array, shared: Dictionary) -> void:
	# the old east end of this row: the dead end on this row with the largest x (get_closest_point
	# with a distant probe loses float precision and can return another row's end)
	var first := -1
	for id in ends:
		var ep := node_pos(id)
		if absf(ep.z - z) < 0.01 and (first < 0 or ep.x > node_pos(first).x):
			first = id
	astar.set_point_position(first, Vector3(xs[0], 0, z))
	ends.erase(first)
	shared[Vector2(xs[0], z)] = first
	var prev := first
	for i in range(1, xs.size()):
		var key := Vector2(xs[i], z)
		var id: int = shared[key] if shared.has(key) else _add(Vector3(xs[i], 0, z), i == xs.size() - 1)
		shared[key] = id
		astar.connect_points(prev, id)
		prev = id


## Continues the east-west road at `z` past its old WEST dead end (the node with the smallest x on this
## row stays where it is and becomes an ordinary node). `xs` runs from east to west; the last one is a
## dead end unless later roads connect to it (call refresh_ends() when all extensions are done).
func extend_west(z: float, xs: Array, shared: Dictionary) -> void:
	var first := -1
	for id in ends:
		var ep := node_pos(id)
		if absf(ep.z - z) < 0.01 and (first < 0 or ep.x < node_pos(first).x):
			first = id
	shared[Vector2(node_pos(first).x, z)] = first
	add_row(z, xs, shared, first)


## A new east-west road at z through the given x values (in order); a node already in `shared` is reused.
## `start` optionally names an existing node the chain begins from.
func add_row(z: float, xs: Array, shared: Dictionary, start := -1) -> void:
	var prev := start
	for i in xs.size():
		var key := Vector2(xs[i], z)
		var id: int = shared[key] if shared.has(key) else _add(Vector3(xs[i], 0, z), false)
		shared[key] = id
		if prev >= 0 and prev != id:
			astar.connect_points(prev, id)
		prev = id


## Dead ends are exactly the nodes with one connection (extensions turn old ends into through nodes).
func refresh_ends() -> void:
	ends.clear()
	for id in astar.get_point_ids():
		if astar.get_point_connections(id).size() <= 1:
			ends.append(id)


## A new north-south road at x through the given z values; the first and last are dead ends unless
## already present in `shared`.
func add_column(x: float, zs: Array, shared: Dictionary) -> void:
	var prev := -1
	for i in zs.size():
		var key := Vector2(x, zs[i])
		var id: int = shared[key] if shared.has(key) else _add(Vector3(x, 0, zs[i]), i == 0 or i == zs.size() - 1)
		shared[key] = id
		if prev >= 0:
			astar.connect_points(prev, id)
		prev = id


func _add(p: Vector3, is_end: bool) -> int:
	var id := count
	count += 1
	astar.add_point(id, p)
	if is_end:
		ends.append(id)
	return id


## For curved roads: a loose through-node, and a link between two nodes.
func add_point(p: Vector3) -> int:
	return _add(p, false)


func link(a: int, b: int) -> void:
	astar.connect_points(a, b)


func _chain(list: Array) -> void:
	for i in list.size() - 1:
		astar.connect_points(list[i], list[i + 1])


func nearest(pos: Vector3) -> int:
	return astar.get_closest_point(Vector3(pos.x, 0, pos.z))


func node_pos(id: int) -> Vector3:
	return astar.get_point_position(id)


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := nearest(from)
	var b := nearest(to)
	return astar.get_point_path(a, b)


func random_node() -> int:
	return randi() % count


func far_end(from: Vector3, min_dist: float, max_dist := 400.0) -> int:
	# the world is now ~800 m long: prefer ends a sensible drive away so units do not spawn a minute out
	var options: Array[int] = []
	for id in ends:
		var d := node_pos(id).distance_to(from)
		if d >= min_dist and d <= max_dist:
			options.append(id)
	if options.is_empty():
		for id in ends:
			if node_pos(id).distance_to(from) >= min_dist:
				options.append(id)
	if options.is_empty():
		return ends[randi() % ends.size()]
	return options[randi() % options.size()]


func neighbor_toward_center(id: int) -> Vector3:
	var conns := astar.get_point_connections(id)
	if conns.is_empty():
		return node_pos(id) + Vector3(0, 0, -1)
	return node_pos(conns[0])


## Shifts a centre-line path onto the right-hand lane (US traffic keeps right).
## Straight vertices move along the right-hand normal; 90-degree corners use the
## mitre of both lane lines so the car is already in the correct lane after a
## turn; reversals get an explicit entry and exit point on each side.
static func lane_path(path: PackedVector3Array, offset := 2.5) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := path.size()
	if n < 2:
		return path
	var dirs: Array[Vector3] = []
	for i in n - 1:
		var d := path[i + 1] - path[i]
		d.y = 0.0
		dirs.append(d.normalized())
	out.append(path[0] + _right(dirs[0]) * offset)
	for i in range(1, n - 1):
		var a := dirs[i - 1]
		var b := dirs[i]
		var d := a.dot(b)
		if d > 0.99:
			out.append(path[i] + _right(a) * offset)
		elif d < -0.5:
			out.append(path[i] + _right(a) * offset)
			out.append(path[i] + _right(b) * offset)
		else:
			out.append(path[i] + (_right(a) + _right(b)) * offset)
	out.append(path[n - 1] + _right(dirs[n - 2]) * offset)
	return _densify(out, 9.0)


## Inserts lane points every `step` metres so cars keep aiming at nearby lane
## positions instead of cutting across the road toward a distant waypoint.
static func _densify(path: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in path.size() - 1:
		out.append(path[i])
		var len := path[i].distance_to(path[i + 1])
		var k := int(len / step)
		for j in range(1, k + 1):
			var t := j * step / len
			if t < 0.98:
				out.append(path[i].lerp(path[i + 1], t))
	out.append(path[path.size() - 1])
	return out


## Right-hand side of a travel direction (heading -Z gives +X).
static func _right(dir: Vector3) -> Vector3:
	return Vector3(-dir.z, 0.0, dir.x)
