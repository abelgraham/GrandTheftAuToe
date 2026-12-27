class_name AmbientCrowd
extends Node
## Randomised, named ambient pedestrians for the story world (never created online).
##  - A fixed budget of BUDGET walkers near the player; density is per local area, so a bigger
##    world does not mean more peds.
##  - They walk the sidewalk grid of both banks and cross roads only at junction crosswalks.
##  - Spawn at a random nearby sidewalk point SPAWN_MIN..SPAWN_MAX m away, outside the camera frustum;
##    despawn beyond DESPAWN_DIST m when out of view.
##  - Only peds this system made (group "ambient_peds") are ever moved or removed, and never while
##    scared, hit, downed, calling the police, carjacked, protected or in conversation.
## Story peds (lookout, Doris, Johnny, patrol peds, the vendor, clerks, favour NPCs) are untouched.

const BUDGET := 14
const SPAWN_MIN := 35.0
const SPAWN_MAX := 60.0
const DESPAWN_DIST := 70.0
const PLAYER_CLEAR := 6.0
const TICK := 0.4
const FIXED_NAMES := ["Dale", "Marge", "Lars", "Gladys", "Doris", "Johnny", "Rick"]
const WEST_X := [-67.0, -53.0, -7.0, 7.0, 53.0, 67.0]
const WEST_Z := [-67.0, -53.0, -7.0, 7.0, 53.0, 66.0]
const EAST_X := [179.0, 193.0]      # sidewalk pads either side of Benton Drive (x = 186 +- 7)
const EAST_Z := [-88.0, -67.0, -53.0, -30.0, -7.0, 7.0, 30.0, 55.0]
const CROSS_Z := [-67.0, -53.0, -7.0, 7.0]   # Benton may only be crossed beside a junction
## Districts beyond the old town, as [sidewalk xs, sidewalk zs, z lines that may cross a road]. The crowd is one
## pool round the player, so a district costs nothing until he is near it.
const DISTRICTS := [
	[[89.0, 103.0, 179.0, 193.0, 273.0, 287.0, 369.0, 383.0, 465.0, 479.0], [305.0, 319.0, 365.0, 379.0, 437.0, 451.0, 513.0, 527.0], []],   # downtown Minneapolis
	[[200.0, 240.0, 270.0], [693.0, 697.0], []], [[290.0, 320.0, 360.0], [693.0, 697.0], []],       # MSP kerbside
	[[296.0, 336.0, 376.0], [-54.5, -71.0], []],                                                    # Sky Central, landside
	[[262.0, 281.0], [-50.0, -30.0, -8.0], []], [[232.0, 262.0, 283.0], [-7.0, 7.0], []],          # and the road to it
	[[-505.0, -475.0, -447.0, -433.0, -404.0, -385.0], [17.0, 31.0], []],                           # Rockville Main Street
	[[-447.0, -433.0], [-40.0, -12.0, 17.0, 31.0, 50.0], [17.0, 31.0]],                             # Cross Street
]
const LINE_CATEGORIES := ["ambient_ped", "ambient_chat", "bystander_idle"]

var player: Node3D
var actors: Node
var rng := RandomNumberGenerator.new()
var nodes: Array[Vector3] = []
var adj: Array = []                 # Array of PackedInt32Array
var edges: Array = []               # [a, b] node index pairs
var _edge_cum: PackedFloat32Array = PackedFloat32Array()
var _t := 0.0
var _talk_cd := 6.0
var spawned_total := 0
var despawned_total := 0
var enabled := true
var _pair_at := 0
var _near_edges := PackedInt32Array()   # edges within reach of the player
var _near_cum := PackedFloat32Array()
var _near_at := Vector3.INF


func setup(p_player: Node3D, p_actors: Node, seed_value := 0) -> void:
	player = p_player
	actors = p_actors
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	_build_graph()
	if player != null and player.has_signal("shot_result"):
		player.connect("shot_result", func(_r: Dictionary) -> void:
			if Weapons.is_gun(player.get("weapon_id")):
				PedSocial.event(get_tree(), player.global_position, 3))


# ------------------------------------------------------------------ geometry
func _add_node(p: Vector3) -> int:
	nodes.append(p)
	adj.append(PackedInt32Array())
	return nodes.size() - 1


func _link(a: int, b: int) -> void:
	adj[a].append(b)
	adj[b].append(a)
	edges.append([a, b])


func _build_graph() -> void:
	nodes.clear()
	adj.clear()
	edges.clear()
	_grid(WEST_X, WEST_Z, [])
	_grid(EAST_X, EAST_Z, CROSS_Z)
	for d: Array in DISTRICTS:
		_grid(d[0], d[1], d[2])
	# the winding streets: a chain of sidewalk down each side, broken at the airport road
	for street: float in SouthMetro.SIDE_STREETS:
		for side: float in [-6.0, 6.0]:
			for span: Array in [[106.0, 273.0], [287.0, 454.0]]:
				var prev := -1
				for i in 7:
					var x := lerpf(span[0], span[1], i / 6.0)
					var id := _add_node(Vector3(x, 0.0, SouthMetro.street_z(x, street) + side))
					if prev >= 0:
						_link(prev, id)
					prev = id
	var total := 0.0
	_edge_cum.resize(edges.size())
	for i in edges.size():
		total += nodes[edges[i][0]].distance_to(nodes[edges[i][1]])
		_edge_cum[i] = total


## Rectangular sidewalk grid. `cross_z` (non-empty) limits which horizontal links cross the road.
func _grid(xs: Array, zs: Array, cross_z: Array) -> void:
	var idx := {}
	for xi in xs.size():
		for zi in zs.size():
			idx[Vector2i(xi, zi)] = _add_node(Vector3(xs[xi], 0.0, zs[zi]))
	for xi in xs.size():
		for zi in zs.size():
			if xi + 1 < xs.size() and (cross_z.is_empty() or cross_z.has(zs[zi])):
				_link(idx[Vector2i(xi, zi)], idx[Vector2i(xi + 1, zi)])
			if zi + 1 < zs.size():
				_link(idx[Vector2i(xi, zi)], idx[Vector2i(xi, zi + 1)])


## True on any road surface or junction (west district grid, the two east roads, Benton Drive).
static func on_road(p: Vector3) -> bool:
	const HW := 5.3
	if p.x > -96.0 and p.x < 96.0 and p.z > -96.0 and p.z < 66.0:
		for l: float in WorldBuilder.X_LINES:
			if absf(p.x - l) < HW:
				return true
		for l: float in WorldBuilder.Z_LINES:
			if absf(p.z - l) < HW:
				return true
	for z: float in TownLayout.EAST_ROAD_Z:
		if absf(p.z - z) < HW and p.x > 90.0 and p.x < TownLayout.EAST_END_X + 6.0:
			return true
	if absf(p.x - TownLayout.BENTON_X) < HW and p.z > TownLayout.BENTON_Z0 - 4.0 and p.z < TownLayout.BENTON_Z1 + 4.0:
		return true
	var at := Vector2(p.x, p.z)
	if p.z > 100.0 or p.x > 228.0:
		for street: float in SouthMetro.SIDE_STREETS:
			if p.x >= SouthMetro.SIDE_X0 and p.x <= SouthMetro.SIDE_X1 and absf(p.z - SouthMetro.street_z(p.x, street)) < HW:
				return true
		for c: Array in SouthMetro.curves().slice(0, 3):   # highway and the two airport ramps
			if SouthMetro.distance_to(c[0], at) < float(c[1]) * 0.5 + 0.3:
				return true
		for r: Rect2 in SouthMetro.road_rects():
			if (r.size.x > 20.0 or r.size.y > 20.0) and r.grow(HW - 5.0).has_point(at):
				return true
	if absf(p.z - TownLayout.ROCKVILLE_Z) < HW and p.x < TownLayout.ROCKVILLE_X_EAST and p.x > TownLayout.ROCKVILLE_X_WEST:
		return true
	return absf(p.x - TownLayout.ROCKVILLE_CROSS_X) < HW and p.z > -50.0 and p.z < 58.0


## Inside one of the outlying districts (with a little slack).
static func in_district(p: Vector3) -> bool:
	for street: float in SouthMetro.SIDE_STREETS:
		if p.x >= SouthMetro.SIDE_X0 and p.x <= SouthMetro.SIDE_X1 and absf(p.z - SouthMetro.street_z(p.x, street)) < 8.0:
			return true
	for d: Array in DISTRICTS:
		var xs: Array = d[0]
		var zs: Array = d[1]
		if p.x >= float(xs.min()) - 1.0 and p.x <= float(xs.max()) + 1.0 and p.z >= float(zs.min()) - 1.0 and p.z <= float(zs.max()) + 1.0:
			return true
	return false


## Terrain rules shared by spawning and the tests: where a walker may never be placed.
static func bad_ground(p: Vector3) -> String:
	if in_district(p) and p.y >= -1.0:
		return "road" if on_road(p) else ""
	if p.x >= 290.0 or p.z >= 290.0 or p.y < -1.0:
		return "interior"
	if TownLayout.in_water(p):
		return "water"
	if p.x > TownLayout.RIVER_X0 - 3.0 and p.x < TownLayout.RIVER_X1 + 3.0:
		return "bridge_or_bank"
	if TownLayout.on_bridge(p):
		return "bridge"
	if on_road(p):
		return "road"
	if p.x < TownLayout.X_MIN + 2.0 or p.x > TownLayout.X_MAX - 2.0 or p.z < TownLayout.Z_MIN + 2.0 or p.z > TownLayout.SOUTH_RIVER_Z - 0.5:
		return "edge"
	return ""


# ------------------------------------------------------------------ visibility / clearance
func on_screen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return false
	for off in [Vector3(0, 0.05, 0), Vector3(0, 1.0, 0), Vector3(0, 2.0, 0), Vector3(0.8, 1.0, 0), Vector3(-0.8, 1.0, 0), Vector3(0, 1.0, 0.8), Vector3(0, 1.0, -0.8)]:
		if cam.is_position_in_frustum(p + off):
			return true
	return false


func _blocked(p: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.5
	q.shape = sph
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.0, 0))
	q.collision_mask = 1 | 4
	if not space.intersect_shape(q, 1).is_empty():
		return true
	for v in get_tree().get_nodes_in_group("vehicles"):
		if (v as Node3D).global_position.distance_to(p) < 4.0:
			return true
	for it in get_tree().get_nodes_in_group("interactables"):
		if (it as Node3D).global_position.distance_to(p) < 3.0:
			return true
	for w in get_tree().get_nodes_in_group("witnesses"):
		if (w as Node3D).global_position.distance_to(p) < 3.0:
			return true
	for o in get_tree().get_nodes_in_group("police_units"):
		if (o as Node3D).global_position.distance_to(p) < 6.0:
			return true
	return false


## Reason a spawn at `p` is refused, "" when fine.
func spawn_refusal(p: Vector3) -> String:
	var g := bad_ground(p)
	if g != "":
		return g
	var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
	if d < SPAWN_MIN or d > SPAWN_MAX:
		return "range"
	if on_screen(p):
		return "on_screen"
	if _blocked(p):
		return "blocked"
	return ""


## Spawns are only picked from sidewalk near the player: the whole map is far too big to sample blind.
func _nearby(here: Vector3) -> void:
	_near_at = here
	_near_edges.clear()
	_near_cum.clear()
	var total := 0.0
	for i in edges.size():
		var a := nodes[edges[i][0]]
		var b := nodes[edges[i][1]]
		var closest := Geometry3D.get_closest_point_to_segment(Vector3(here.x, 0, here.z), a, b)
		if Vector2(closest.x - here.x, closest.z - here.z).length() < SPAWN_MAX + 8.0:
			total += a.distance_to(b)
			_near_edges.append(i)
			_near_cum.append(total)


## A random sidewalk point: {"pos", "a", "b"} (edge ends) or {} if none this try.
func random_sidewalk_point() -> Dictionary:
	if edges.is_empty():
		return {}
	var here := player.global_position if player != null else Vector3.ZERO
	if here.distance_to(_near_at) > 8.0:
		_nearby(here)
	if _near_edges.is_empty():
		return {}
	var r := rng.randf() * _near_cum[_near_cum.size() - 1]
	var lo := 0
	var hi := _near_edges.size() - 1
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _near_cum[mid] < r:
			lo = mid + 1
		else:
			hi = mid
	var e: Array = edges[_near_edges[lo]]
	var a := nodes[e[0]]
	var b := nodes[e[1]]
	var p := a.lerp(b, rng.randf())
	p.y = 0.1
	return {"pos": p, "a": e[0], "b": e[1]}


# ------------------------------------------------------------------ roster
func ambient_peds() -> Array:
	var out := []
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("ambient_peds"):
			if is_instance_valid(n) and not (n as Node).is_queued_for_deletion():
				out.append(n)
	return out


func _used_names() -> Dictionary:
	var used := {}
	for n in FIXED_NAMES:
		used[n] = true
	for ped in ambient_peds():
		used[str(ped.get_meta("first_name", ""))] = true
	return used


func spawn_one() -> Node3D:
	for _try in 14:
		var s := random_sidewalk_point()
		if s.is_empty():
			return null
		if spawn_refusal(s["pos"]) != "":
			continue
		var who := NpcNames.pick(rng, _used_names())
		if who.is_empty():
			return null
		return _make(s, who)
	return null


func _make(s: Dictionary, who: Dictionary) -> PedNPC:
	var ped := PedNPC.new()
	ped.ambient = true
	ped.role = "ped"
	ped.npc_id = "amb_" + str(who["name"]).to_lower()
	ped.display_name = who["label"]
	ped.set_meta("first_name", who["name"])
	ped.set_meta("trait", who["trait"])
	ped.look_seed = rng.randi() & 0x7fffffff
	ped.shirt = Color.from_hsv(rng.randf(), rng.randf_range(0.25, 0.7), rng.randf_range(0.3, 0.75))
	ped.pants = Color.from_hsv(rng.randf_range(0.55, 0.7), rng.randf_range(0.1, 0.5), rng.randf_range(0.12, 0.4))
	if rng.randf() < 0.4:
		ped.hat = Color.from_hsv(rng.randf(), rng.randf_range(0.2, 0.7), rng.randf_range(0.2, 0.6))
	ped.walk_speed = rng.randf_range(1.2, 1.9)
	ped.position = s["pos"]
	var toward: int = s["b"] if rng.randf() < 0.5 else s["a"]
	var from: int = s["a"] if toward == s["b"] else s["b"]
	ped.set_meta("n", toward)
	ped.set_meta("p", from)
	ped.ambient_goal = _jitter(nodes[toward])
	ped.ambient_next = Callable(self, "next_goal")
	ped.state = "walk"
	actors.add_child(ped)
	ped.state = "walk"
	spawned_total += 1
	return ped


func _jitter(p: Vector3) -> Vector3:
	return Vector3(p.x + rng.randf_range(-0.8, 0.8), 0.0, p.z + rng.randf_range(-0.8, 0.8))


## Called by a walking ped when it reaches (or gets stuck short of) its waypoint.
func next_goal(ped: Node3D, stuck: bool) -> Vector3:
	var cur: int = ped.get_meta("n")
	var prev: int = ped.get_meta("p")
	var opts: PackedInt32Array = adj[cur]
	var pick := prev
	if not stuck:
		var fwd := (nodes[cur] - nodes[prev]).normalized()
		var cands: Array[int] = []
		var straight := -1
		for o in opts:
			if o == prev:
				continue
			cands.append(o)
			if (nodes[o] - nodes[cur]).normalized().dot(fwd) > 0.9:
				straight = o
		if straight >= 0 and rng.randf() < 0.55:
			pick = straight
		elif not cands.is_empty():
			pick = cands[rng.randi() % cands.size()]
	ped.set_meta("p", cur)
	ped.set_meta("n", pick)
	return _jitter(nodes[pick])


# ------------------------------------------------------------------ main loop
func _process(delta: float) -> void:
	if not enabled or player == null or not is_instance_valid(player):
		return
	_t += delta
	_talk_cd -= delta
	if _t < TICK:
		return
	_t = 0.0
	tick()


## One management step (also called directly by tests with a simulated clock).
func tick() -> void:
	var ppos := player.global_position
	var live := 0
	for ped in ambient_peds():
		var d := Vector2(ped.global_position.x - ppos.x, ped.global_position.z - ppos.z).length()
		var far: float = DESPAWN_DIST if Wanted.heat == 0 else DESPAWN_DIST + 30.0
		if (d > far or ped.global_position.y < -5.0) and not ped.ambient_busy() and not on_screen(ped.global_position):
			despawned_total += 1
			ped.queue_free()
			continue
		live += 1
		_bark(ped, d)
	_watch_crashes()
	_pair_up()
	var spawns := 0
	while live < BUDGET and spawns < 3:
		if spawn_one() == null:
			break
		live += 1
		spawns += 1


## Fresh dents on any car near the player draw a crowd.
func _watch_crashes() -> void:
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Node3D
		var dmg := float(v.get_meta("crash_damage", 0.0))
		var seen := float(v.get_meta("crash_seen", 0.0))
		if dmg == seen:
			continue
		v.set_meta("crash_seen", dmg)
		if dmg - seen > 0.02 and v.global_position.distance_to(player.global_position) < 50.0:
			PedSocial.event(get_tree(), v.global_position, 2 if dmg - seen > 0.15 else 1)


## Now and then two walkers near the player stop for a chat.
func _pair_up() -> void:
	var now := Time.get_ticks_msec()
	if now < _pair_at:
		return
	var free: Array = ambient_peds().filter(func(p) -> bool:
		return p.state == "walk" and p.act == "" and PedSocial.calm(p) and not p.has_node("TalkBox") \
			and p.global_position.distance_to(player.global_position) < 30.0)
	for i in free.size():
		for j in range(i + 1, free.size()):
			var a: Node3D = free[i]
			var b: Node3D = free[j]
			if a.global_position.distance_to(b.global_position) < 6.0 and not on_road(a.global_position.lerp(b.global_position, 0.5)):
				_pair_at = now + rng.randi_range(20000, 35000)
				PedSocial.pair(a, b)
				return


## Passers-by mutter a line when the player walks close; hit ones complain once.
func _bark(ped: PedNPC, d: float) -> void:
	if ped.state in ["stagger", "flee"] and not ped.has_meta("hit_bark"):
		ped.set_meta("hit_bark", true)
		ped.say_line(_line(["ped_hit"]))
		return
	if ped.state == "walk" and ped.has_meta("hit_bark"):
		ped.remove_meta("hit_bark")
	if d < 5.0 and _talk_cd <= 0.0 and ped.state == "walk" and ped.act == "" and not ped.has_node("TalkBox") and rng.randf() < 0.25:
		_talk_cd = rng.randf_range(10.0, 20.0)
		var group := "ped_m" if (ped.look_seed & 1) == 0 else "ped_f"
		var topic := ".greet" if rng.randf() < 0.6 else ".weather"
		ped.say_line(NpcLines.pick(group + topic, rng)["text"])


func _line(cats: Array) -> String:
	for c in cats:
		if NpcLines.BANK.has(c):
			var t: String = NpcLines.pick(c, rng)["text"]
			if t != "":
				return t
	return "Hm."
