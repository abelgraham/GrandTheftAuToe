class_name Interiors
extends Node3D
## Story-only walk-in interiors for every ordinary building (WorldBuilder.story_interiors).
##
## At world build each building registers a "site": its solid box collider is replaced by walls with a
## doorway (so the player, police and navmesh can walk in) while the far look stays the single facade box.
## Within BUILD_DIST of a player on foot the box is swapped for a hollow shell with the same materials and a
## furnished, inhabited room; beyond FREE_DIST all of that is freed again. Everything is seeded from the
## building position, so a room looks the same every visit.
##
## Site local frame: +Z is out of the front door, X lateral, y = 0 ground.

const BUILD_DIST := 20.0
const FREE_DIST := 28.0
const MAX_LIVE := 5
const MAX_NPCS := 12
const T := 0.25               # wall thickness
const FLOOR_Y := 0.13         # above the block snow decals (top 0.11)
const LINTEL := 2.75

const NAMES := ["Corey", "Sharon", "Duane", "Peggy", "Arlo", "Bev", "Kent", "Inga", "Orville", "Trudy",
	"Curtis", "Solveig", "Wayne", "Darlene", "Leif", "Carol", "Ray", "Joanne", "Buzz", "Astrid"]
const LINES := {
	"house": ["Oh hey there. Boots off, please.", "You want a bar? I made too many.", "Cold enough for ya?", "Shut the door, we're not heating the whole county."],
	"shop": ["Just lookin', or lookin' to buy?", "That's on sale, don'tcha know.", "We close at five. Ish.", "Let me know if ya need anything, then."],
	"diner": ["Coffee's fresh. Fresh-ish.", "Hotdish is the special. It's always the special.", "Sit anywhere, hon.", "Uff da, that lunch rush."],
	"bar": ["Vikings are gonna break my heart again.", "Meat raffle's at seven.", "One more and then I'm headed out. Probably.", "You betcha."],
	"office": ["Do you have an appointment?", "The printer's doing that thing again.", "I'll have to circle back on that.", "Take a number, then."],
	"clinic": ["Sign in and have a seat.", "Flu shots are in the back.", "Doctor's running a smidge behind.", "That ice out there keeps us busy."],
	"garage": ["Heard your car from here. Belts.", "It's the alternator. It's always the alternator.", "Watch the oil spot.", "Could be a week. Could be spring."],
	"church": ["Lunch in the basement after.", "Peace be with ya.", "We could use a tenor, ya know.", "Quiet now, I'm doin' the bulletin."],
	"apartment": ["Buzzer's broke, come on in.", "Somebody keeps takin' my parking spot.", "You the new fella in 2B?", "Radiator's been clankin' all night."],
}
const SCARED := ["Whoa there! No need for that!", "Uff da! Take whatever ya want!", "Okay, okay! Easy now!", "Oh geez, oh geez, oh geez."]
const WOOD := Color(0.5, 0.33, 0.2)
const DARK := Color(0.2, 0.18, 0.18)
const METAL := Color(0.6, 0.63, 0.68)
const WHITE := Color(0.9, 0.9, 0.86)
const RED := Color(0.65, 0.2, 0.18)
const BLUE := Color(0.25, 0.38, 0.58)
const GREEN := Color(0.25, 0.45, 0.32)

static var dressed := true   # second furnishing pass; off only for before/after shots
var sites: Array[Dictionary] = []
var statics: Node3D
var _t := 0.0
var _chat := 6.0
static var _mat: StandardMaterial3D
# Loaded at run time and autoloads reached through the tree: WorldBuilder depends on this script, and tools and
# tests compile WorldBuilder before autoloads exist.
const NPC_PATH := "res://scripts/actors/interior_npc.gd"


## type from the sign; unsigned blocks are apartments, small unsigned ones houses.
static func type_for(sign_text: String) -> String:
	var s := sign_text.to_upper()
	if s == "":
		return "apartment"
	for pair in [["diner", ["DINER", "HOTDISH", "COFFEE", "BAKERY", "CURD", "DAIRY", "STOP"]], ["bar", ["BOWL", "GRILL", "TAP", "BINGO"]],
			["clinic", ["PHARMACY", "CLINIC"]], ["garage", ["AUTO", "LUBE", "TIRE", "WELDING", "SKI-DOO", "SPROCKET", "TOWING", "PALLET", "FIRE HALL"]],
			["office", ["FM", "BANK", "REALTY", "TITLE", "OFFICE", "POST"]], ["apartment", ["HOTEL", "MOTEL"]]]:
		for k: String in pair[1]:
			if s.contains(k):
				return pair[0]
	return "shop"


## spec: pos (ground centre), out (world dir of the door), lat, depth, ceil, door_w, door_off (lateral, local),
## type, name, door_h, walls (bool: outer walls already permanent), hide (Array of Node3D), slabs (Array of MeshInstance3D)
func add_site(spec: Dictionary) -> void:
	var out: Vector3 = spec["out"]
	spec["xf"] = Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), spec["pos"])
	spec["seed"] = absi(int(round((spec["pos"] as Vector3).x * 7.0)) * 7919 + int(round((spec["pos"] as Vector3).z * 7.0)) * 104729)
	spec["node"] = null
	spec["npcs"] = []
	spec["visit"] = false
	spec["reported"] = false
	sites.append(spec)


func set_type(pos: Vector3, type: String, label: String) -> void:
	for s in sites:
		if Vector2(s["pos"].x - pos.x, s["pos"].z - pos.z).length() < 0.5:
			s["type"] = type
			s["name"] = label


func distance_to_site(s: Dictionary, p: Vector3) -> float:
	var l: Vector3 = (s["xf"] as Transform3D).affine_inverse() * p
	return Vector2(maxf(absf(l.x) - float(s["lat"]) * 0.5, 0.0), maxf(absf(l.z) - float(s["depth"]) * 0.5, 0.0)).length()


func inside(s: Dictionary, p: Vector3) -> bool:
	var l: Vector3 = (s["xf"] as Transform3D).affine_inverse() * p
	return absf(l.x) < float(s["lat"]) * 0.5 - T and absf(l.z) < float(s["depth"]) * 0.5 - T * 0.5 and l.y < float(s["ceil"])


## Point in front of (`k` > 0) or behind (`k` < 0) the doorway, `k` metres from the outer wall face.
func door_point(s: Dictionary, k: float) -> Vector3:
	return (s["xf"] as Transform3D) * Vector3(float(s["door_off"]), 0.0, float(s["depth"]) * 0.5 + k)


func live_sites() -> Array:
	return sites.filter(func(s: Dictionary) -> bool: return s["node"] != null)


func npc_count() -> int:
	var n := 0
	for s in sites:
		for npc in s["npcs"]:
			if is_instance_valid(npc):
				n += 1
	return n


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.12
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return
	update(p)
	_react(p, 0.12)


## Build the nearest missing room in range (one per call) and free the far ones.
func update(p: Node3D) -> void:
	var pos := p.global_position
	var best: Dictionary = {}
	var best_d := BUILD_DIST
	var live := 0
	var worst: Dictionary = {}
	var worst_d := -1.0
	for s in sites:
		var d := distance_to_site(s, pos)
		if s["node"] != null:
			if d > FREE_DIST:
				_free_site(s)
				continue
			live += 1
			if d > worst_d:
				worst_d = d
				worst = s
		elif d < best_d and p.get("in_vehicle") == null:
			best_d = d
			best = s
	if best.is_empty():
		return
	if live >= MAX_LIVE:
		if best_d >= worst_d - 2.0:
			return
		_free_site(worst)
		live -= 1
	_build_site(best, MAX_NPCS - npc_count() - (MAX_LIVE - live - 1))


func _free_site(s: Dictionary) -> void:
	for npc in s["npcs"]:
		if is_instance_valid(npc):
			npc.queue_free()
	s["npcs"] = []
	(s["node"] as Node).queue_free()
	s["node"] = null
	s["visit"] = false
	for n: Node3D in s["hide"]:
		n.visible = true


func _build_site(s: Dictionary, allowance: int) -> void:
	var root := Node3D.new()
	root.name = "Interior"
	add_child(root)
	s["node"] = root
	var room := Node3D.new()
	room.transform = s["xf"]
	root.add_child(room)
	for n: Node3D in s["hide"]:
		n.visible = false
	_shell(s, room)
	var frame := Node3D.new()   # a swinging door in the doorway, in the site's own frame
	frame.name = "DoorFrame"
	room.add_child(frame)
	frame.global_transform = s["xf"]
	SwingDoor.hang(frame, Vector3(float(s["door_off"]), 0, float(s["depth"]) * 0.5 - T * 0.5), float(s["door_w"]), minf(float(s["door_h"]) - 0.04, 2.6),
		"wood" if str(s["type"]) in ["house", "apartment", "garage", "barn", "church"] else "glass")
	var rng := RandomNumberGenerator.new()
	rng.seed = s["seed"]
	var k := {"verts": [], "cols": [], "idx": [], "spots": [], "used": [], "body": null,
		"hw": float(s["lat"]) * 0.5 - T - 0.05, "hd": float(s["depth"]) * 0.5 - T - 0.05, "door": float(s["door_off"]), "rng": rng}
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	room.add_child(body)
	k["body"] = body
	_furnish(k, str(s["type"]), float(s["ceil"]))
	if dressed:
		_dress(k, str(s["type"]), float(s["ceil"]), str(s["name"]))
	_commit(k, room)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.58)
	light.light_energy = 1.3
	light.omni_range = clampf(maxf(float(s["lat"]), float(s["depth"])) * 0.7, 6.0, 14.0)
	light.position = Vector3(0, float(s["ceil"]) - 0.5, maxf(float(s["depth"]) * 0.5 - 5.0, 0.0))
	room.add_child(light)
	var spots: Array = k["spots"]
	var want := mini(rng.randi_range(1, 4), spots.size())
	var digger: bool = str(s["name"]) == "JOHNNY'S"   # nobody but Digger lives in there
	for i in (1 if digger else clampi(mini(want, allowance), 1, spots.size())):
		var sp: Array = spots[i]
		var npc = load(NPC_PATH).new()
		var who: String = NAMES[(int(s["seed"]) + i * 7) % NAMES.size()]
		npc.npc_id = "int_%d_%d" % [s["seed"], i]
		npc.display_name = who
		npc.pose = sp[2]
		npc.look_seed = (int(s["seed"]) + i * 101) % 100000
		npc.shirt = Color.from_hsv(rng.randf(), 0.55, rng.randf_range(0.35, 0.75))
		npc.position = (s["xf"] as Transform3D) * (sp[0] as Vector3)
		root.add_child(npc)
		if digger:
			npc.become_digger()
		for shop: Dictionary in GameConfig.BUILDINGS.values():
			if distance_to_site(s, shop["door"]) <= 3.0:
				var talk: Node = npc.get_node_or_null("Talk")
				if talk:
					talk.set("active", false)
		var w: Vector3 = (s["xf"] as Transform3D).basis * (sp[1] as Vector3)
		npc.model.rotation.y = atan2(-w.x, -w.z)
		(s["npcs"] as Array).append(npc)


# ------------------------------------------------------------------ shell
## Hollow version of the facade: every full-footprint slab of the far model becomes a ring with the doorway
## cut out, merged into one mesh per material. Floor and ceiling are part of the furniture mesh.
func _shell(s: Dictionary, room: Node3D) -> void:
	var lat: float = s["lat"]
	var depth: float = s["depth"]
	var off: float = s["door_off"]
	var dw: float = s["door_w"]
	var tools := {}
	for mi: MeshInstance3D in s["slabs"]:
		var sz: Vector3 = (mi.mesh as BoxMesh).size * mi.scale
		var turned := absf((s["xf"] as Transform3D).basis.x.z) > 0.5
		var sx := sz.z if turned else sz.x
		var szz := sz.x if turned else sz.z
		var y := mi.global_position.y
		var y0 := y - sz.y * 0.5
		var y1 := y + sz.y * 0.5
		var mat := mi.material_override
		if not tools.has(mat):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[mat] = st
		var t := (sx - lat) * 0.5 + T
		var tf := (szz - depth) * 0.5 + T
		var pieces := [
			[Vector3(0, y, -szz * 0.5 + tf * 0.5), Vector3(sx, sz.y, tf)],
			[Vector3(-sx * 0.5 + t * 0.5, y, 0), Vector3(t, sz.y, szz - 2.0 * tf)],
			[Vector3(sx * 0.5 - t * 0.5, y, 0), Vector3(t, sz.y, szz - 2.0 * tf)],
		]
		var zf := szz * 0.5 - tf * 0.5
		var door_top := minf(y1, float(s["door_h"]))
		if y0 < door_top:
			var a := off - dw * 0.5 + sx * 0.5
			var b := sx * 0.5 - off - dw * 0.5
			pieces.append([Vector3(-sx * 0.5 + a * 0.5, y, zf), Vector3(a, sz.y, tf)])
			pieces.append([Vector3(sx * 0.5 - b * 0.5, y, zf), Vector3(b, sz.y, tf)])
			if y1 > door_top:
				pieces.append([Vector3(off, (door_top + y1) * 0.5, zf), Vector3(dw, y1 - door_top, tf)])
		else:
			pieces.append([Vector3(0, y, zf), Vector3(sx, sz.y, tf)])
		for pc in pieces:
			var bm := BoxMesh.new()
			bm.size = pc[1]
			(tools[mat] as SurfaceTool).append_from(bm, 0, (s["xf"] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(pc[0].x, pc[0].y - (s["xf"] as Transform3D).origin.y, pc[0].z)))
	for mat in tools:
		var mi2 := MeshInstance3D.new()
		mi2.mesh = (tools[mat] as SurfaceTool).commit()
		mi2.material_override = mat
		room.get_parent().add_child(mi2)


# ------------------------------------------------------------------ furniture kit (one vertex-coloured mesh)
static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat


static func _box(k: Dictionary, c: Vector3, sz: Vector3, col: Color, solid := false, flat := false) -> void:
	var h := sz * 0.5
	var v: Array = k["verts"]   # plain Arrays: shared by reference, so thousands of parts stay cheap
	var cs: Array = k["cols"]
	var ix: Array = k["idx"]
	# remember what stands on the floor so dressing never overlaps it
	if c.y - h.y < 1.2 and sz.y > 0.06 and minf(sz.x, sz.z) > 0.05:
		(k["used"] as Array).append(Rect2(c.x - h.x, c.z - h.z, sz.x, sz.z))
	for f in [[Vector3(0, 1, 0), 1.0], [Vector3(0, -1, 0), 0.7], [Vector3(1, 0, 0), 0.78], [Vector3(-1, 0, 0), 0.72], [Vector3(0, 0, 1), 0.88], [Vector3(0, 0, -1), 0.66]]:
		var n: Vector3 = f[0]
		var u := Vector3(n.y, n.z, n.x)
		var w := n.cross(u)
		var base := v.size()
		var shade: float = 1.0 if flat else f[1]
		for q in [-u - w, u - w, u + w, -u + w]:
			v.append(c + (n + q) * h)
			cs.append(Color(col.r * shade, col.g * shade, col.b * shade))
		for i in [0, 1, 2, 0, 2, 3]:
			ix.append(base + i)
	if solid:
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		shape.shape = bs
		shape.position = c
		(k["body"] as StaticBody3D).add_child(shape)


func _commit(k: Dictionary, room: Node3D) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array(k["verts"])
	arr[Mesh.ARRAY_COLOR] = PackedColorArray(k["cols"])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(k["idx"])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Furniture"
	mi.mesh = m
	mi.material_override = _material()
	room.add_child(mi)


static func _spot(k: Dictionary, pos: Vector3, face: Vector3, pose: String) -> void:
	(k["spots"] as Array).append([pos, face, pose])


## Is a footprint of half-width `hx` at (x, z) clear of the walk-in lane behind the door?
static func _clear(k: Dictionary, x: float, z: float, hx: float) -> bool:
	return absf(x - float(k["door"])) > hx + 0.9 or z < float(k["hd"]) - 4.0


func _table(k: Dictionary, x: float, z: float, top: Color, chairs := true) -> void:
	_box(k, Vector3(x, 0.78, z), Vector3(1.2, 0.07, 0.9), top, true)
	_box(k, Vector3(x, 0.44, z), Vector3(0.14, 0.6, 0.14), DARK)
	_box(k, Vector3(x + 0.2, 0.86, z - 0.1), Vector3(0.12, 0.09, 0.12), WHITE)
	if chairs:
		for s in [-1.0, 1.0]:
			_chair(k, x + s * 0.95, z, -s)


## `dir`: +1 faces +X, -1 faces -X (back is on the other side).
func _chair(k: Dictionary, x: float, z: float, dir: float) -> void:
	_box(k, Vector3(x, 0.48, z), Vector3(0.5, 0.07, 0.5), WOOD)
	_box(k, Vector3(x, 0.29, z), Vector3(0.36, 0.3, 0.36), DARK)
	_box(k, Vector3(x - dir * 0.29, 0.82, z), Vector3(0.06, 0.6, 0.48), WOOD)


func _counter(k: Dictionary, x: float, z: float, w: float, col: Color) -> void:
	_box(k, Vector3(x, 0.6, z), Vector3(w, 0.96, 0.7), col, true)
	_box(k, Vector3(x, 1.12, z), Vector3(w + 0.16, 0.06, 0.86), Color(0.86, 0.8, 0.66))
	_box(k, Vector3(x + w * 0.25, 1.31, z), Vector3(0.4, 0.3, 0.3), DARK)


func _shelves(k: Dictionary, x: float, z: float, w: float, col: Color) -> void:
	_box(k, Vector3(x, 0.98, z), Vector3(w, 1.7, 0.4), col, true)
	var rng: RandomNumberGenerator = k["rng"]
	for row in 3:
		var xx := -w * 0.5 + 0.25
		while xx < w * 0.5 - 0.15:
			_box(k, Vector3(x + xx, 0.55 + row * 0.55, z + 0.22), Vector3(0.24, 0.3, 0.1), Color.from_hsv(rng.randf(), 0.6, 0.85))
			xx += 0.4


func _sofa(k: Dictionary, x: float, z: float, col: Color) -> void:
	_box(k, Vector3(x, 0.3, z), Vector3(2.0, 0.34, 0.8), col, true)
	_box(k, Vector3(x, 0.72, z - 0.51), Vector3(2.0, 0.9, 0.2), col.darkened(0.12), true)
	for s in [-1.0, 1.0]:
		_box(k, Vector3(x + s * 1.12, 0.46, z), Vector3(0.22, 0.66, 0.8), col.darkened(0.2))


func _bed(k: Dictionary, x: float, z: float) -> void:
	_box(k, Vector3(x, 0.3, z), Vector3(1.5, 0.34, 2.1), WOOD, true)
	_box(k, Vector3(x, 0.54, z + 0.2), Vector3(1.4, 0.12, 1.6), RED)
	_box(k, Vector3(x, 0.55, z - 0.82), Vector3(1.0, 0.14, 0.36), WHITE)
	_box(k, Vector3(x, 0.8, z - 1.11), Vector3(1.54, 0.9, 0.08), WOOD.darkened(0.2))


func _kitchen(k: Dictionary, x: float, z: float) -> void:
	_box(k, Vector3(x - 0.9, 0.57, z), Vector3(1.0, 0.9, 0.65), WHITE, true)   # counter + sink
	_box(k, Vector3(x - 0.9, 1.04, z), Vector3(0.5, 0.03, 0.4), METAL)
	_box(k, Vector3(x + 0.0, 0.57, z), Vector3(0.75, 0.9, 0.65), METAL, true)  # stove
	_box(k, Vector3(x - 0.1, 1.1, z), Vector3(0.34, 0.14, 0.34), DARK)        # hotdish pot
	_box(k, Vector3(x + 0.85, 1.02, z), Vector3(0.8, 1.8, 0.65), WHITE, true)  # fridge
	_box(k, Vector3(x - 0.45, 2.1, z - 0.12), Vector3(1.9, 0.6, 0.38), WOOD)
	_spot(k, Vector3(x, 0, z + 0.75), Vector3(0, 0, -1), "cook")


func _furnish(k: Dictionary, type: String, ceil_h: float) -> void:
	var hw: float = k["hw"]
	var hd: float = k["hd"]
	var rng: RandomNumberGenerator = k["rng"]
	var paint: Color = {"house": Color(0.78, 0.66, 0.5), "shop": Color(0.72, 0.72, 0.6), "diner": Color(0.62, 0.74, 0.68),
		"bar": Color(0.46, 0.28, 0.22), "office": Color(0.66, 0.68, 0.72), "clinic": Color(0.82, 0.88, 0.88), "garage": Color(0.5, 0.5, 0.52),
		"church": Color(0.86, 0.8, 0.66), "apartment": Color(0.7, 0.6, 0.52)}[type]
	var floor_c: Color = {"diner": Color(0.55, 0.5, 0.45), "garage": Color(0.36, 0.36, 0.38), "clinic": Color(0.68, 0.72, 0.72)}.get(type, Color(0.45, 0.3, 0.19))
	# floor, ceiling, lamp panels, wall lining (1 cm clear of the outer shell) with a darker wainscot
	_box(k, Vector3(0, FLOOR_Y - 0.02, 0), Vector3(hw * 2.0, 0.04, hd * 2.0), floor_c, false, true)
	var z := -hd + 0.8
	while z < hd - 0.4:
		_box(k, Vector3(0, FLOOR_Y + 0.011, z), Vector3(hw * 2.0 - 0.1, 0.002, 0.04), floor_c.darkened(0.25), false, true)
		z += 0.9
	_box(k, Vector3(0, ceil_h + 0.04, 0), Vector3(hw * 2.0, 0.08, hd * 2.0), Color(0.83, 0.78, 0.68), true, true)
	for lz in [hd * 0.5, -hd * 0.4]:
		_box(k, Vector3(0, ceil_h - 0.04, lz), Vector3(1.4, 0.05, 0.4), Color(1.0, 0.95, 0.78), false, true)
	var mid := (FLOOR_Y + ceil_h) * 0.5
	var lh := ceil_h - FLOOR_Y
	_box(k, Vector3(0, mid, -hd + 0.02), Vector3(hw * 2.0, lh, 0.02), paint.darkened(0.08), false, true)
	for s in [-1.0, 1.0]:
		_box(k, Vector3(s * (hw - 0.02), mid, 0), Vector3(0.02, lh, hd * 2.0 - 0.1), paint, false, true)
		_box(k, Vector3(s * (hw - 0.045), 0.62, 0), Vector3(0.012, 0.9, hd * 2.0 - 0.14), paint.darkened(0.35), false, true)
	var door: float = k["door"]
	var gap := 1.2
	for seg in [[-hw, door - gap], [door + gap, hw]]:
		if seg[1] - seg[0] > 0.1:
			_box(k, Vector3((seg[0] + seg[1]) * 0.5, mid, hd - 0.02), Vector3(seg[1] - seg[0], lh, 0.02), paint.darkened(0.04), false, true)
	# rug inside the door, a framed picture and a wall clock
	_box(k, Vector3(door, FLOOR_Y + 0.022, hd - 0.9), Vector3(1.4, 0.012, 0.9), RED.darkened(0.2), false, true)
	_box(k, Vector3(rng.randf_range(-hw * 0.5, hw * 0.5), 2.2, -hd + 0.06), Vector3(1.1, 0.7, 0.04), DARK)
	_box(k, Vector3(-hw + 0.08, 2.2, rng.randf_range(-hd * 0.4, hd * 0.4)), Vector3(0.04, 0.45, 0.45), WHITE)
	# rooms are dressed around the front of the building so the door view is never empty
	var back := maxf(-hd, hd - 9.0)
	match type:
		"house", "apartment":
			var sx := -hw + 1.5
			if type == "apartment":   # lobby: mailboxes, a bench, a plant; one unit behind a half wall
				for i in 8:
					_box(k, Vector3(hw - 0.12, 1.2 + (i % 2) * 0.35, hd - 1.0 - (i / 2) * 0.4), Vector3(0.14, 0.3, 0.34), METAL)
				_box(k, Vector3(hw - 0.5, 0.45, hd - 3.4), Vector3(0.5, 0.64, 1.4), WOOD, true)
				for s in [-1.0, 1.0]:
					var a := hw - 1.3
					_box(k, Vector3(s * (1.3 + a * 0.5), 1.1, hd - 4.4), Vector3(a, 1.9, 0.14), paint.darkened(0.15), true)
				back = maxf(-hd, hd - 10.0)
			var front := hd - (6.0 if type == "apartment" else 1.6)
			_sofa(k, sx, front - 0.9, BLUE if rng.randf() < 0.5 else GREEN)
			_box(k, Vector3(sx, 0.36, front + 0.35), Vector3(0.9, 0.06, 0.5), WOOD)   # coffee table
			_spot(k, Vector3(sx - 0.4, 0, front - 0.88), Vector3(0, 0, 1), "sit")
			_kitchen(k, hw - 1.6, back + 0.45)
			_table(k, hw - 1.8, back + 2.4, WOOD.lightened(0.15))
			_spot(k, Vector3(hw - 1.8 + 0.95, 0, back + 2.4), Vector3(-1, 0, 0), "sit")
			_bed(k, -hw + 1.0, back + 1.25)
			_spot(k, Vector3(-hw + 2.3, 0, back + 1.4), Vector3(0, 0, 1), "stand")
		"shop":
			_counter(k, -hw + 1.8, hd - 3.0, 2.4, WOOD)
			_spot(k, Vector3(-hw + 1.8, 0, hd - 3.75), Vector3(0, 0, 1), "work")
			_shelves(k, 0, back + 0.25, minf(hw * 2.0 - 0.6, 9.0), WOOD.darkened(0.2))
			for i in 2:
				_shelves(k, hw - 1.8, hd - 2.4 - i * 1.9, 2.4, METAL)
			_spot(k, Vector3(hw - 1.8, 0, hd - 3.4), Vector3(0, 0, -1), "stand")
			_spot(k, Vector3(0.6, 0, back + 1.3), Vector3(0, 0, -1), "stand")
			_spot(k, Vector3(-hw + 1.2, 0, back + 1.6), Vector3(1, 0, 0), "stand")
		"diner", "bar":
			var cz := back + 2.0
			var cw := minf(hw * 2.0 - 2.4, 6.0)
			_counter(k, 0, cz, cw, RED if type == "diner" else WOOD.darkened(0.3))
			_shelves(k, 0, back + 0.25, cw, WOOD.darkened(0.35))
			_spot(k, Vector3(-0.6, 0, cz - 0.85), Vector3(0, 0, 1), "work")
			for i in 3:
				_box(k, Vector3(-cw * 0.3 + i * cw * 0.3, 0.45, cz + 0.85), Vector3(0.38, 0.1, 0.38), RED)
				_box(k, Vector3(-cw * 0.3 + i * cw * 0.3, 0.27, cz + 0.85), Vector3(0.1, 0.28, 0.1), METAL)
			for s in [-1.0, 1.0]:
				var tx: float = s * (hw - 1.6)
				_table(k, tx, hd - 1.7, WHITE if type == "diner" else WOOD)
				_spot(k, Vector3(tx - 0.95, 0, hd - 1.7), Vector3(1, 0, 0), "sit")
				if hd > 3.6:
					_table(k, tx, hd - 3.8, WHITE if type == "diner" else WOOD)
					_spot(k, Vector3(tx + 0.95, 0, hd - 3.8), Vector3(-1, 0, 0), "sit")
			if type == "bar":
				_box(k, Vector3(0, 2.2, back + 0.55), Vector3(1.4, 0.7, 0.06), Color(0.3, 0.55, 0.9), false, true)
		"office", "clinic":
			_counter(k, -hw + 1.8, hd - 3.0, 2.4, BLUE if type == "office" else WHITE)
			_spot(k, Vector3(-hw + 1.8, 0, hd - 3.75), Vector3(0, 0, 1), "work")
			for i in 3:   # waiting chairs
				var zz := hd - 1.2 - i * 0.8
				_chair(k, hw - 0.6, zz, -1.0)
			_spot(k, Vector3(hw - 0.6, 0, hd - 2.0), Vector3(-1, 0, 0), "sit")
			if type == "clinic":
				_bed(k, hw - 1.4, back + 1.3)
				_box(k, Vector3(0, 2.3, -hd + 0.09), Vector3(0.5, 0.16, 0.02), RED, false, true)
				_box(k, Vector3(0, 2.3, -hd + 0.105), Vector3(0.16, 0.5, 0.02), RED, false, true)
				_spot(k, Vector3(hw - 2.8, 0, back + 1.4), Vector3(1, 0, 0), "work")
			else:
				_table(k, hw - 1.8, back + 1.6, METAL, false)
				_chair(k, hw - 2.75, back + 1.6, 1.0)
				_box(k, Vector3(hw - 1.7, 1.1, back + 1.6), Vector3(0.08, 0.45, 0.6), DARK)
				_spot(k, Vector3(hw - 2.75, 0, back + 1.6), Vector3(1, 0, 0), "sit")
			_shelves(k, -hw + 1.6, back + 0.25, 2.6, METAL.darkened(0.2))
			_spot(k, Vector3(-hw + 1.6, 0, back + 1.2), Vector3(0, 0, -1), "stand")
		"garage":
			var cx := -hw + 2.2 if hw > 4.0 else 0.0
			var cz2 := back + 2.6
			_box(k, Vector3(cx, 0.7, cz2), Vector3(1.8, 0.6, 3.4), RED.darkened(0.1), true)   # a car on stands
			_box(k, Vector3(cx, 1.24, cz2 - 0.25), Vector3(1.6, 0.48, 1.7), Color(0.55, 0.75, 0.85))
			for wx in [-0.92, 0.92]:
				for wz in [-1.1, 1.1]:
					_box(k, Vector3(cx + wx, 0.48, cz2 + wz), Vector3(0.24, 0.66, 0.66), DARK)
			_spot(k, Vector3(cx + 1.6, 0, cz2 + 0.8), Vector3(-1, 0, 0), "work")
			_box(k, Vector3(hw - 0.5, 0.57, back + 2.0), Vector3(0.7, 0.9, 2.6), WOOD, true)   # workbench
			_box(k, Vector3(hw - 0.1, 1.9, back + 2.0), Vector3(0.08, 0.9, 2.4), DARK)
			_spot(k, Vector3(hw - 1.3, 0, back + 2.0), Vector3(1, 0, 0), "work")
			for i in 3:
				_box(k, Vector3(hw - 0.6, 0.27 + i * 0.26, hd - 1.0), Vector3(0.75, 0.24, 0.75), DARK)
			_counter(k, -hw + 1.4, hd - 1.8, 1.6, METAL)
			_spot(k, Vector3(-hw + 1.4, 0, hd - 2.6), Vector3(0, 0, 1), "stand")
		"church":
			back = -hd
			_box(k, Vector3(0, 0.3, back + 1.2), Vector3(hw * 1.4, 0.34, 2.2), WOOD.darkened(0.25))
			_box(k, Vector3(0, 0.95, back + 1.6), Vector3(1.6, 0.96, 0.7), WOOD, true)
			_box(k, Vector3(0, 2.4, back + 0.1), Vector3(0.16, 1.4, 0.06), Color(0.95, 0.85, 0.5))
			_box(k, Vector3(0, 2.7, back + 0.12), Vector3(0.8, 0.16, 0.06), Color(0.95, 0.85, 0.5))
			var pz := back + 4.0
			while pz < hd - 2.0:
				for s in [-1.0, 1.0]:
					var pw := hw - 1.6
					_box(k, Vector3(s * (1.2 + pw * 0.5), 0.46, pz), Vector3(pw, 0.1, 0.45), WOOD, true)
					_box(k, Vector3(s * (1.2 + pw * 0.5), 0.8, pz + 0.27), Vector3(pw, 0.56, 0.07), WOOD.darkened(0.15))
				pz += 1.5
			_spot(k, Vector3(0, 0, back + 2.6), Vector3(0, 0, 1), "stand")
			_spot(k, Vector3(-2.0, 0, back + 5.5), Vector3(0, 0, -1), "sit")
			_spot(k, Vector3(2.4, 0, back + 7.0), Vector3(0, 0, -1), "sit")
	# big rooms: stacked stock / storage behind the dressed front so the back is not a void
	if type != "church" and back > -hd + 2.0:
		var bx := -hw + 1.4
		while bx < hw - 1.0:
			var bh := rng.randf_range(0.8, 1.7)
			_box(k, Vector3(bx, FLOOR_Y + bh * 0.5, -hd + 0.8), Vector3(1.2, bh, 1.1), WOOD.darkened(rng.randf_range(0.0, 0.3)), true)
			bx += rng.randf_range(1.8, 3.4)


# ------------------------------------------------------------------ dressing (second pass: nothing left bare)
## Rounded part from a Dressing unit mesh ("ball", "cyl", "cone", "taper") with baked shading; never solid.
static func _round(k: Dictionary, kind: String, c: Vector3, sz: Vector3, col: Color, glow := false, basis := Basis.IDENTITY) -> void:
	var u := Dressing._unit(kind)
	var v: Array = k["verts"]
	var cs: Array = k["cols"]
	var ix: Array = k["idx"]
	var base := v.size()
	var xf := Transform3D(basis * Basis.from_scale(sz), c)
	var norms: PackedVector3Array = u[1]
	var verts: PackedVector3Array = u[0]
	for i in verts.size():
		v.append(xf * verts[i])
		var shade := 1.0 if glow else clampf(0.82 + 0.18 * norms[i].y + 0.07 * norms[i].z + 0.05 * norms[i].x, 0.6, 1.0)
		cs.append(Color(col.r * shade, col.g * shade, col.b * shade))
	for i: int in u[2]:
		ix.append(base + i)


## A floor spot is free if nothing stands there, no inhabitant uses it and it is off the walk from the door.
static func _floor_free(k: Dictionary, x: float, z: float, w: float, d: float) -> bool:
	if absf(x) + w * 0.5 > float(k["hw"]) + 0.01 or absf(z) + d * 0.5 > float(k["hd"]) + 0.01:
		return false
	if absf(x - float(k["door"])) < w * 0.5 + 0.95 and z + d * 0.5 > float(k["hd"]) - 4.0:
		return false
	var r := Rect2(x - w * 0.5, z - d * 0.5, w, d)
	for o: Rect2 in k["used"]:
		if o.intersects(r):
			return false
	for sp: Array in k["spots"]:
		if r.grow(0.45).has_point(Vector2(sp[0].x, sp[0].z)):
			return false
	return true


static func _pick(rng: RandomNumberGenerator) -> Color:
	return Color.from_hsv(rng.randf(), rng.randf_range(0.45, 0.8), rng.randf_range(0.5, 0.9))


## A row of assorted goods along x (cans, cartons, jars, bottles) standing on a surface at y.
func _goods(k: Dictionary, x0: float, x1: float, y: float, z: float, books := false) -> void:
	var rng: RandomNumberGenerator = k["rng"]
	var x := x0
	while x < x1:
		var col := _pick(rng)
		if books:
			var bw := rng.randf_range(0.05, 0.1)
			var bh := rng.randf_range(0.24, 0.36)
			_box(k, Vector3(x + bw * 0.5, y + bh * 0.5, z), Vector3(bw * 0.9, bh, 0.22), col.darkened(0.2))
			x += bw
			continue
		match rng.randi() % 4:
			0:
				_round(k, "cyl", Vector3(x + 0.08, y + 0.1, z), Vector3(0.14, 0.2, 0.14), col)
				_round(k, "cyl", Vector3(x + 0.08, y + 0.205, z), Vector3(0.15, 0.015, 0.15), METAL)
				x += 0.2
			1:
				var h := rng.randf_range(0.22, 0.34)
				_box(k, Vector3(x + 0.11, y + h * 0.5, z), Vector3(0.18, h, 0.16), col)
				_box(k, Vector3(x + 0.11, y + h * 0.55, z + 0.083), Vector3(0.14, h * 0.35, 0.006), WHITE)
				x += 0.25
			2:
				_round(k, "cyl", Vector3(x + 0.06, y + 0.11, z), Vector3(0.1, 0.22, 0.1), col.darkened(0.25))
				_round(k, "cyl", Vector3(x + 0.06, y + 0.27, z), Vector3(0.04, 0.1, 0.04), col.darkened(0.25))
				x += 0.15
			_:
				_round(k, "ball", Vector3(x + 0.1, y + 0.1, z), Vector3(0.2, 0.2, 0.2), col.lightened(0.2))
				_round(k, "cyl", Vector3(x + 0.1, y + 0.21, z), Vector3(0.1, 0.05, 0.1), WOOD)
				x += 0.25


## Open shelving unit, `w` wide, stocked on three levels, facing +Z.
func _rack(k: Dictionary, x: float, z: float, w: float, col: Color, books := false, solid := true) -> void:
	for sx in [-1.0, 1.0]:
		_box(k, Vector3(x + sx * (w * 0.5 - 0.03), 0.95, z), Vector3(0.06, 1.66, 0.44), col, solid)
	_box(k, Vector3(x, 0.98, z - 0.2), Vector3(w - 0.14, 1.56, 0.02), col.darkened(0.25))
	for row in 4:
		var y := 0.22 + row * 0.48
		_box(k, Vector3(x, y, z), Vector3(w - 0.14, 0.045, 0.42), col.lightened(0.1))
		_goods(k, x - w * 0.5 + 0.12, x + w * 0.5 - 0.3, y + 0.025, z + 0.03 - (0.0 if row < 3 else 0.04), books)


func _plant(k: Dictionary, x: float, z: float) -> void:
	_round(k, "taper", Vector3(x, 0.34, z), Vector3(0.36, -0.4, 0.36), Color(0.62, 0.3, 0.18))
	var rng: RandomNumberGenerator = k["rng"]
	for i in 9:
		var a := i * 2.4
		var r := 0.05 + 0.2 * rng.randf()
		_round(k, "ball", Vector3(x + cos(a) * r, 0.65 + rng.randf() * 0.55, z + sin(a) * r), Vector3(0.24, 0.13, 0.24), GREEN.lightened(rng.randf() * 0.25))
	_round(k, "cyl", Vector3(x, 0.75, z), Vector3(0.04, 0.6, 0.04), WOOD.darkened(0.3))
	(k["used"] as Array).append(Rect2(x - 0.3, z - 0.3, 0.6, 0.6))


func _floor_lamp(k: Dictionary, x: float, z: float) -> void:
	_round(k, "cyl", Vector3(x, FLOOR_Y + 0.04, z), Vector3(0.36, 0.05, 0.36), DARK)
	_round(k, "cyl", Vector3(x, 0.9, z), Vector3(0.04, 1.5, 0.04), DARK)
	_round(k, "taper", Vector3(x, 1.72, z), Vector3(0.46, 0.32, 0.46), Color(1.0, 0.82, 0.5), true)
	(k["used"] as Array).append(Rect2(x - 0.25, z - 0.25, 0.5, 0.5))


func _rug(k: Dictionary, x: float, z: float, w: float, d: float, col: Color) -> void:
	_box(k, Vector3(x, FLOOR_Y + 0.03, z), Vector3(w, 0.008, d), col, false, true)
	_box(k, Vector3(x, FLOOR_Y + 0.04, z), Vector3(w - 0.3, 0.006, d - 0.3), col.lightened(0.3), false, true)
	_box(k, Vector3(x, FLOOR_Y + 0.049, z), Vector3(w - 0.55, 0.006, d - 0.55), col.darkened(0.15), false, true)


func _place_setting(k: Dictionary, x: float, y: float, z: float) -> void:
	_round(k, "cyl", Vector3(x, y + 0.008, z), Vector3(0.26, 0.016, 0.26), WHITE)
	_round(k, "ball", Vector3(x, y + 0.035, z), Vector3(0.14, 0.06, 0.14), Color(0.72, 0.5, 0.22))
	_round(k, "cyl", Vector3(x + 0.19, y + 0.05, z - 0.08), Vector3(0.08, 0.1, 0.08), RED)
	_box(k, Vector3(x - 0.18, y + 0.006, z), Vector3(0.025, 0.008, 0.2), METAL)


## Picture, poster, calendar, clock, mounted fish, pennant... flat on a wall. `n` is the wall's inward normal.
func _wall_art(k: Dictionary, p: Vector3, n: Vector3, kind: int) -> void:
	var t := Vector3(absf(n.z), 0, absf(n.x))
	var rng: RandomNumberGenerator = k["rng"]
	var flat := func(off: Vector2, size: Vector2, col: Color, depth: float) -> void:
		_box(k, p + t * off.x + Vector3(0, off.y, 0) + n * depth, t * size.x + Vector3(0, size.y, 0) + n.abs() * 0.012, col, false, true)
	match kind % 6:
		0:   # framed landscape: sky, snow, pines
			flat.call(Vector2.ZERO, Vector2(1.0, 0.72), WOOD.darkened(0.3), 0.0)
			flat.call(Vector2(0, 0.08), Vector2(0.88, 0.44), Color(0.55, 0.7, 0.86), 0.01)
			flat.call(Vector2(0, -0.22), Vector2(0.88, 0.16), Color(0.92, 0.94, 0.98), 0.01)
			for i in 3:
				flat.call(Vector2(-0.28 + i * 0.24, -0.04), Vector2(0.1, 0.24), GREEN.darkened(0.2), 0.02)
				flat.call(Vector2(-0.28 + i * 0.24, 0.12), Vector2(0.05, 0.12), GREEN.darkened(0.2), 0.02)
		1:   # poster
			var col := _pick(rng)
			flat.call(Vector2.ZERO, Vector2(0.66, 0.92), col, 0.0)
			flat.call(Vector2(0, 0.26), Vector2(0.54, 0.18), WHITE, 0.01)
			flat.call(Vector2(0, -0.1), Vector2(0.34, 0.34), col.lightened(0.45), 0.01)
			for i in 2:
				flat.call(Vector2(0, -0.33 - i * 0.08), Vector2(0.48 - i * 0.1, 0.035), DARK, 0.01)
		2:   # wall clock
			var face := Basis(Vector3.RIGHT, PI * 0.5) if absf(n.z) > 0.5 else Basis(Vector3.FORWARD, PI * 0.5)
			_round(k, "cyl", p + n * 0.01, Vector3(0.5, 0.04, 0.5), DARK, true, face)
			_round(k, "cyl", p + n * 0.035, Vector3(0.43, 0.02, 0.43), WHITE, true, face)
			flat.call(Vector2(0, 0.08), Vector2(0.03, 0.17), DARK, 0.055)
			flat.call(Vector2(0.06, 0.0), Vector2(0.12, 0.03), DARK, 0.062)
		3:   # calendar
			flat.call(Vector2.ZERO, Vector2(0.48, 0.66), WHITE, 0.0)
			flat.call(Vector2(0, 0.2), Vector2(0.44, 0.22), RED, 0.01)
			for i in 4:
				for j in 5:
					flat.call(Vector2(-0.16 + j * 0.08, 0.02 - i * 0.09), Vector2(0.045, 0.045), DARK.lightened(0.3), 0.01)
		4:   # mounted walleye
			flat.call(Vector2.ZERO, Vector2(0.95, 0.42), WOOD.darkened(0.15), 0.0)
			_round(k, "ball", p + n * 0.07, t * 0.66 + Vector3(0, 0.2, 0) + n.abs() * 0.14, Color(0.55, 0.55, 0.22))
			flat.call(Vector2(0.38, 0.0), Vector2(0.14, 0.24), Color(0.45, 0.42, 0.2), 0.06)
			flat.call(Vector2(-0.24, 0.03), Vector2(0.04, 0.04), DARK, 0.15)
		_:   # wall shelf with knick-knacks
			_box(k, p + n * 0.13 + Vector3(0, -0.2, 0), t * 1.3 + Vector3(0, 0.05, 0) + n.abs() * 0.26, WOOD)
			for i in 5:
				var q := p + n * 0.13 + t * (-0.5 + i * 0.25) + Vector3(0, -0.175, 0)
				if i % 2 == 0:
					_round(k, "cyl", q + Vector3(0, 0.11, 0), Vector3(0.13, 0.22, 0.13), _pick(rng))
				else:
					_round(k, "ball", q + Vector3(0, 0.08, 0), Vector3(0.16, 0.16, 0.16), _pick(rng))


func _window(k: Dictionary, p: Vector3, n: Vector3, cloth: Color) -> void:
	var t := Vector3(absf(n.z), 0, absf(n.x))
	var a := n.abs()
	_box(k, p, t * 1.14 + Vector3(0, 1.14, 0) + a * 0.012, WHITE, false, true)
	_box(k, p + n * 0.01, t * 1.0 + Vector3(0, 1.0, 0) + a * 0.012, Color(0.62, 0.74, 0.9), false, true)
	_box(k, p + n * 0.02 + Vector3(0, -0.34, 0), t * 1.0 + Vector3(0, 0.32, 0) + a * 0.012, Color(0.9, 0.93, 0.98), false, true)
	_box(k, p + n * 0.03, t * 0.045 + Vector3(0, 1.0, 0) + a * 0.012, WHITE, false, true)
	_box(k, p + n * 0.035, t * 1.0 + Vector3(0, 0.045, 0) + a * 0.012, WHITE, false, true)
	_box(k, p + n * 0.09 + Vector3(0, -0.62, 0), t * 1.24 + Vector3(0, 0.06, 0) + a * 0.16, WHITE.darkened(0.08))
	_round(k, "cyl", p + n * 0.1 + t * 0.3 + Vector3(0, -0.53, 0), Vector3(0.14, 0.14, 0.14), Color(0.62, 0.3, 0.18))
	_round(k, "ball", p + n * 0.1 + t * 0.3 + Vector3(0, -0.41, 0), Vector3(0.2, 0.18, 0.2), GREEN)
	for s in [-1.0, 1.0]:
		for i in 3:
			_round(k, "cyl", p + t * s * (0.58 + i * 0.09) + n * (0.07 + 0.02 * (i % 2)) + Vector3(0, -0.02, 0), Vector3(0.1, 1.34, 0.08), cloth.darkened(0.08 * (i % 2)))
	_round(k, "cyl", p + n * 0.08 + Vector3(0, 0.68, 0), Vector3(0.04, 1.7, 0.04), WOOD.darkened(0.3), false, Basis(Vector3.FORWARD, PI * 0.5) if absf(n.z) > 0.5 else Basis(Vector3.RIGHT, PI * 0.5))


func _dress(k: Dictionary, type: String, ceil_h: float, label: String) -> void:
	var hw: float = k["hw"]
	var hd: float = k["hd"]
	var door: float = k["door"]
	var rng: RandomNumberGenerator = k["rng"]
	var cloth: Color = {"house": RED, "diner": RED, "bar": GREEN, "church": Color(0.5, 0.2, 0.35), "clinic": Color(0.5, 0.75, 0.75), "garage": Color(0.3, 0.3, 0.34)}.get(type, BLUE)
	var trim: Color = WOOD.darkened(0.15) if type != "clinic" else METAL
	var barn := label == "barn"
	# trim: baseboards, crown and ceiling beams
	for y in [FLOOR_Y + 0.08, ceil_h - 0.08]:
		for s in [-1.0, 1.0]:
			_box(k, Vector3(s * (hw - 0.07), y, 0), Vector3(0.05, 0.14, hd * 2.0 - 0.14), trim, false, true)
		_box(k, Vector3(0, y, -hd + 0.07), Vector3(hw * 2.0 - 0.24, 0.14, 0.05), trim, false, true)
	var bz := -hd + 2.2
	while bz < hd - 1.0:
		_box(k, Vector3(0, ceil_h - 0.07, bz), Vector3(hw * 2.0 - 0.24, 0.12, 0.16), trim.darkened(0.2))
		bz += 3.6
	# pendant lamps in a grid, clear of the beams and the two ceiling panels
	var lz := -hd + 4.0
	while lz < hd - 1.2:
		var lx := -hw + 2.0
		while lx < hw - 1.2:
			_round(k, "cyl", Vector3(lx, ceil_h - 0.22, lz), Vector3(0.025, 0.42, 0.025), DARK)
			_round(k, "cone", Vector3(lx, ceil_h - 0.48, lz), Vector3(0.52, 0.2, 0.52), METAL.darkened(0.3) if type == "garage" else cloth)
			_round(k, "ball", Vector3(lx, ceil_h - 0.58, lz), Vector3(0.2, 0.16, 0.2), Color(1.0, 0.93, 0.7), true)
			lx += 3.6
		lz += 3.6
	# side walls: alternate windows and things hung on the wall; back wall: art
	var i := rng.randi() % 6
	for s in [-1.0, 1.0]:
		var n := Vector3(-s, 0, 0)
		var z := -hd + 1.4
		while z < hd - 1.0:
			var p := Vector3(s * (hw - 0.085), 1.92, z)
			var high := hw > 0.0 and z < float(k["hd"]) - 0.9
			if high and i % 3 == 0 and not barn:
				_window(k, p, n, cloth)
			elif high:
				_wall_art(k, p, n, i)
			i += 1
			z += 2.1
	var x := -hw + 1.2
	while x < hw - 0.8:
		if type != "church" or absf(x) > 1.4:
			_wall_art(k, Vector3(x, 2.25, -hd + 0.085), Vector3(0, 0, 1), i)
		i += 1
		x += 2.3
	# front wall, either side of the door: coat hooks with coats, boot tray, art
	for s in [-1.0, 1.0]:
		var cx: float = door + s * 2.1
		if absf(cx) < hw - 0.7:
			_box(k, Vector3(cx, 1.85, hd - 0.075), Vector3(1.1, 0.1, 0.06), WOOD)
			for j in 3:
				var col := _pick(rng).darkened(0.25)
				_round(k, "taper", Vector3(cx - 0.35 + j * 0.35, 1.42, hd - 0.14), Vector3(0.34, 0.8, 0.14), col)
				_round(k, "ball", Vector3(cx - 0.35 + j * 0.35, 1.9, hd - 0.14), Vector3(0.17, 0.15, 0.13), col.lightened(0.2))
				_box(k, Vector3(cx - 0.35 + j * 0.35, FLOOR_Y + 0.14, hd - 0.2), Vector3(0.24, 0.26, 0.28), DARK.lightened(0.15 * j))
		var ax: float = door + s * 3.9
		if absf(ax) < hw - 0.7:
			_wall_art(k, Vector3(ax, 2.1, hd - 0.085), Vector3(0, 0, -1), i + int(s))
	_dress_tables(k, type)
	_dress_back(k, type, barn)
	_dress_walls(k, type, barn)


## Things on the counters and tables the first pass put down, and type pieces around them.
func _dress_tables(k: Dictionary, type: String) -> void:
	var hw: float = k["hw"]
	var hd: float = k["hd"]
	var back := maxf(-hd, hd - (10.0 if type == "apartment" else 9.0))
	match type:
		"house", "apartment":
			var front := hd - (6.0 if type == "apartment" else 1.6)
			var tx := hw - 1.8
			_place_setting(k, tx - 0.32, 0.815, back + 2.45)
			_place_setting(k, tx + 0.34, 0.815, back + 2.55)
			_rug(k, -hw + 1.5, front - 0.2, 2.6, 2.0, RED.darkened(0.2))
			_round(k, "cyl", Vector3(-hw + 1.3, 0.43, front + 0.3), Vector3(0.09, 0.09, 0.09), RED)
			_box(k, Vector3(-hw + 1.7, 0.4, front + 0.4), Vector3(0.36, 0.02, 0.26), BLUE)
			for s in [-0.6, 0.0, 0.6]:
				_round(k, "ball", Vector3(-hw + 1.5 + s, 0.62, front - 1.2), Vector3(0.45, 0.4, 0.2), YELLOW_C if s == 0.0 else WHITE)
			_goods(k, hw - 2.9, hw - 2.1, 1.02, back + 0.45)
			for j in 4:
				_round(k, "cyl", Vector3(hw - 2.9 + j * 0.45, 1.66, back + 0.5), Vector3(0.2, 0.18, 0.2), [RED, BLUE, METAL, GREEN][j])
			_round(k, "cyl", Vector3(hw - 1.6, 1.22, back + 0.35), Vector3(0.2, 0.14, 0.2), METAL)
			for j in 5:   # fridge magnets and a kid's drawing
				_box(k, Vector3(hw - 1.0 + (j % 3) * 0.2, 1.5 - (j / 3) * 0.22, back + 0.78), Vector3(0.1, 0.1, 0.012), _pick(k["rng"]))
		"diner", "bar":
			var cz := back + 2.0
			var cw := minf(hw * 2.0 - 2.4, 6.0)
			for j in int(cw / 0.55):
				var cx := -cw * 0.5 + 0.35 + j * 0.55
				if type == "diner":
					if j % 2 == 0:
						_place_setting(k, cx, 1.15, cz + 0.22)
					else:
						_round(k, "cyl", Vector3(cx, 1.24, cz), Vector3(0.14, 0.2, 0.14), METAL)
				else:
					_round(k, "cyl", Vector3(cx, 1.24, cz + 0.2), Vector3(0.1, 0.18, 0.1), Color(0.85, 0.6, 0.15))
					_round(k, "cyl", Vector3(cx, 1.34, cz + 0.2), Vector3(0.11, 0.03, 0.11), WHITE)
					if j % 3 == 0:
						_round(k, "cyl", Vector3(cx + 0.2, 1.33, cz - 0.15), Vector3(0.05, 0.38, 0.05), METAL)
			# pie case / bottle wall
			for y in [1.82, 2.28]:
				_box(k, Vector3(0, y, back + 0.22), Vector3(cw, 0.05, 0.34), WOOD)
				_goods(k, -cw * 0.5 + 0.1, cw * 0.5 - 0.25, y + 0.025, back + 0.25)
			for s in [-1.0, 1.0]:
				var tx: float = s * (hw - 1.6)
				for tz in [hd - 1.7, hd - 3.8]:
					if tz == hd - 1.7 or hd > 3.6:
						_place_setting(k, tx - 0.34, 0.815, tz + 0.12)
						_place_setting(k, tx + 0.34, 0.815, tz - 0.12)
						_round(k, "cyl", Vector3(tx, 0.9, tz + 0.28), Vector3(0.07, 0.16, 0.07), RED)
						_round(k, "cyl", Vector3(tx + 0.1, 0.88, tz + 0.28), Vector3(0.07, 0.12, 0.07), Color(0.9, 0.75, 0.2))
			var sign_c := Color(1.0, 0.35, 0.55) if type == "bar" else Color(0.35, 0.95, 0.8)
			for j in 5:   # neon squiggle
				_box(k, Vector3(-cw * 0.5 - 0.1 + j * 0.16, 2.75 + 0.1 * (j % 2), back + 0.4), Vector3(0.18, 0.05, 0.02), sign_c, false, true)
		"shop", "office", "clinic":
			_goods(k, -hw + 0.8, -hw + 2.2, 1.15, hd - 2.85)
			_box(k, Vector3(-hw + 1.2, 1.165, hd - 3.15), Vector3(0.3, 0.02, 0.22), WHITE)
			if type == "shop":
				for j in 2:   # stock on the metal aisle shelves' tops
					_goods(k, hw - 2.9, hw - 0.8, 1.84, hd - 2.4 - j * 1.9)
			else:
				_box(k, Vector3(-hw + 1.6, 1.4, hd - 3.1), Vector3(0.5, 0.34, 0.05), DARK)
				_box(k, Vector3(-hw + 1.6, 1.4, hd - 3.067), Vector3(0.44, 0.28, 0.006), Color(0.35, 0.65, 0.9), false, true)
		"garage":
			var bx := hw - 0.5
			for j in 7:   # tools on the pegboard
				var z := back + 1.0 + j * 0.34
				_box(k, Vector3(hw - 0.17, 1.95, z), Vector3(0.03, 0.44 - 0.04 * (j % 3), 0.06), METAL)
				_box(k, Vector3(hw - 0.17, 2.2, z), Vector3(0.04, 0.1, 0.16), [RED, METAL, BLUE][j % 3])
			_box(k, Vector3(bx, 1.16, back + 1.2), Vector3(0.45, 0.28, 0.6), RED)
			_round(k, "cyl", Vector3(bx, 1.16, back + 2.6), Vector3(0.24, 0.3, 0.24), BLUE)
			_goods(k, bx - 0.3, bx + 0.2, 1.02, back + 3.0)
			for j in 4:   # oil stains
				_round(k, "cyl", Vector3(-hw * 0.3 + j * 0.8, FLOOR_Y + 0.006 + j * 0.002, back + 3.5 + (j % 2) * 0.9), Vector3(1.0 - j * 0.15, 0.002, 0.7), Color(0.14, 0.13, 0.13), true)
		"church":
			_box(k, Vector3(0, FLOOR_Y + 0.03, (-hd + hd) * 0.5 + 1.2), Vector3(1.6, 0.008, hd * 2.0 - 3.0), RED.darkened(0.15), false, true)
			for s in [-1.0, 1.0]:
				_round(k, "cyl", Vector3(s * 0.55, 1.62, -hd + 1.6), Vector3(0.08, 0.38, 0.08), WHITE)
				_round(k, "ball", Vector3(s * 0.55, 1.88, -hd + 1.6), Vector3(0.07, 0.13, 0.07), Color(1.0, 0.75, 0.25), true)
				for j in 9:   # organ pipes
					_round(k, "cyl", Vector3(s * (1.5 + j * 0.16), 1.9 - j * 0.07, -hd + 0.3), Vector3(0.11, 2.2 - j * 0.16, 0.11), METAL.lightened(0.15))
				for j in 3:
					_plant(k, s * (1.6 + j * 0.7), -hd + 2.0)
			var pz := -hd + 4.0
			while pz < hd - 2.0:
				for s in [-1.0, 1.0]:
					for j in 3:   # hymnals in the pew backs
						_box(k, Vector3(s * (1.8 + j * 1.1), 0.82, pz + 0.34), Vector3(0.22, 0.28, 0.06), [RED, BLUE, GREEN][j].darkened(0.3))
				pz += 1.5


const YELLOW_C := Color(0.9, 0.72, 0.2)


## Big buildings: the space behind the front room, in cells, with an aisle left down from the door.
func _dress_back(k: Dictionary, type: String, barn: bool) -> void:
	var hw: float = k["hw"]
	var hd: float = k["hd"]
	var door: float = k["door"]
	var rng: RandomNumberGenerator = k["rng"]
	if type == "church":
		return
	var zmax := maxf(-hd, hd - 9.0) - 0.4
	if type == "apartment":
		zmax = maxf(-hd, hd - 10.0) - 0.4
	# wide buildings also get the free middle of the front room filled (_floor_free keeps the door walk clear)
	var zfill := hd - 1.2 if hw > 5.0 and hd > 4.0 else zmax
	var z := -hd + (2.4 if hd < 6.0 else 3.2)
	var n := 0
	while z + 1.0 < zfill:
		var x := -hw + 1.7
		while x + 1.4 < hw:
			if absf(x - door) > 2.2 and _floor_free(k, x, z, 2.7, 2.1):
				_module(k, type, barn, x, z, n + rng.randi() % 2)
				n += 1
			x += 3.3
		z += 2.9
	if zmax > -hd + 4.0:   # runner down the back aisle
		_rug(k, door, (zmax - hd) * 0.5 + 0.6, 1.4, zmax + hd - 1.6, DARK.lightened(0.25) if type == "garage" else WOOD)


func _module(k: Dictionary, type: String, barn: bool, x: float, z: float, n: int) -> void:
	var rng: RandomNumberGenerator = k["rng"]
	if barn:
		for j in 3:
			var at := Vector3(x - 0.7 + (j % 2) * 1.3, 0.55 + (j / 2) * 0.82, z)
			_box(k, at, Vector3(1.25, 0.8, 0.9), Color(0.78, 0.66, 0.36), true)
			for s in [-0.3, 0.3]:
				_box(k, at + Vector3(s, 0, 0), Vector3(0.05, 0.82, 0.92), WOOD.darkened(0.3))
		return
	match type:
		"shop":
			_rack(k, x, z - 0.3, 2.5, WOOD.darkened(0.1) if n % 2 == 0 else METAL.darkened(0.2))
			_rack(k, x, z + 0.3, 2.5, METAL.darkened(0.35), false, false)
		"diner":
			for s in [-1.0, 1.0]:   # a booth: two high benches, a table between
				_box(k, Vector3(x + s * 0.95, 0.45, z), Vector3(0.55, 0.3, 1.3), RED, true)
				_box(k, Vector3(x + s * 1.24, 0.95, z), Vector3(0.16, 1.0, 1.3), RED.darkened(0.2), true)
				_place_setting(k, x + s * 0.27, 0.815, z - s * 0.2)
			_box(k, Vector3(x, 0.78, z), Vector3(1.05, 0.07, 1.05), WHITE, true)
			_box(k, Vector3(x, 0.45, z), Vector3(0.14, 0.6, 0.14), METAL)
			_round(k, "cyl", Vector3(x, 0.9, z + 0.38), Vector3(0.08, 0.18, 0.08), RED)
		"bar":
			if n % 2 == 0:   # pool table
				_box(k, Vector3(x, 0.72, z), Vector3(2.3, 0.22, 1.3), WOOD.darkened(0.3), true)
				_box(k, Vector3(x, 0.845, z), Vector3(2.05, 0.02, 1.06), Color(0.1, 0.45, 0.25))
				for sx in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						_box(k, Vector3(x + sx, 0.37, z + sz * 0.5), Vector3(0.16, 0.48, 0.16), WOOD.darkened(0.4))
				for j in 8:
					_round(k, "ball", Vector3(x - 0.7 + rng.randf() * 1.4, 0.9, z - 0.35 + rng.randf() * 0.7), Vector3.ONE * 0.09, _pick(rng))
				_round(k, "cyl", Vector3(x + 0.2, 0.93, z + 0.2), Vector3(0.035, 1.5, 0.035), WOOD.lightened(0.2), false, Basis(Vector3.FORWARD, PI * 0.5))
			else:
				_table(k, x, z, WOOD)
				for j in 3:
					_round(k, "cyl", Vector3(x - 0.3 + j * 0.28, 0.9, z + 0.2), Vector3(0.09, 0.17, 0.09), Color(0.85, 0.6, 0.15))
		"office":
			_table(k, x, z, WOOD, false)
			_chair(k, x - 0.95, z, 1.0)
			_box(k, Vector3(x + 0.1, 1.08, z), Vector3(0.06, 0.42, 0.66), DARK)
			_box(k, Vector3(x + 0.063, 1.08, z), Vector3(0.006, 0.36, 0.58), Color(0.4, 0.7, 0.9), false, true)
			_box(k, Vector3(x - 0.25, 0.83, z), Vector3(0.22, 0.025, 0.52), METAL.darkened(0.4))
			_box(k, Vector3(x + 1.0, 1.0, z), Vector3(0.1, 1.74, 1.5), BLUE.lightened(0.3), true)
			for j in 4:
				_box(k, Vector3(x + 0.94, 1.5 - (j % 2) * 0.3, z - 0.4 + (j / 2) * 0.55), Vector3(0.008, 0.22, 0.28), WHITE, false, true)
		"clinic":
			if n % 2 == 0:
				_bed(k, x, z)
				_box(k, Vector3(x + 1.05, 1.15, z), Vector3(0.05, 1.7, 2.0), Color(0.6, 0.82, 0.82), true)
				_round(k, "cyl", Vector3(x - 0.95, 1.0, z - 0.8), Vector3(0.04, 1.74, 0.04), METAL)
				_round(k, "ball", Vector3(x - 0.95, 1.85, z - 0.8), Vector3(0.18, 0.28, 0.1), Color(0.7, 0.88, 0.95))
			else:
				_rack(k, x, z, 2.3, WHITE)
		"garage":
			if n % 3 == 0:   # another project car up on stands
				_box(k, Vector3(x, 0.78, z), Vector3(2.5, 0.48, 1.3), _pick(rng).darkened(0.15), true)
				_box(k, Vector3(x - 0.15, 1.24, z), Vector3(1.25, 0.44, 1.18), Color(0.55, 0.75, 0.85))
				_box(k, Vector3(x - 0.15, 1.49, z), Vector3(1.3, 0.07, 1.22), METAL.darkened(0.3))
				for sx in [-0.85, 0.85]:
					for sz in [-0.66, 0.66]:
						_round(k, "cyl", Vector3(x + sx, 0.56, z + sz), Vector3(0.6, 0.24, 0.6), DARK, false, Basis(Vector3.RIGHT, PI * 0.5))
						_round(k, "cyl", Vector3(x + sx, 0.56, z + sz * 1.05), Vector3(0.26, 0.25, 0.26), METAL, false, Basis(Vector3.RIGHT, PI * 0.5))
					_box(k, Vector3(x + sx * 0.5, 0.33, z), Vector3(0.2, 0.4, 0.9), YELLOW_C.darkened(0.2))
			elif n % 3 == 1:
				_rack(k, x, z, 2.4, RED.darkened(0.3))
			else:
				for j in 3:
					var at := Vector3(x - 0.8 + j * 0.8, 0.6, z)
					_round(k, "cyl", at, Vector3(0.62, 0.94, 0.62), [BLUE, RED, METAL.darkened(0.3)][j])
					_round(k, "cyl", at + Vector3(0, 0.48, 0), Vector3(0.64, 0.03, 0.64), METAL)
				_box(k, Vector3(x, 0.4, z), Vector3(2.3, 0.5, 0.5), Color(0.1, 0.1, 0.1, 1.0), true)
		_:   # house / apartment: den, laundry, storage
			match n % 4:
				0:   # television corner
					_box(k, Vector3(x, 0.45, z - 0.6), Vector3(1.6, 0.6, 0.55), WOOD.darkened(0.3), true)
					_box(k, Vector3(x, 1.2, z - 0.65), Vector3(1.25, 0.78, 0.1), DARK)
					_box(k, Vector3(x, 1.2, z - 0.594), Vector3(1.13, 0.66, 0.006), Color(0.35, 0.6, 0.45), false, true)
					_sofa(k, x, z + 0.75, GREEN.lightened(0.1))
					_rug(k, x, z + 0.1, 2.4, 1.5, BLUE)
				1:   # washer, dryer, basket
					for s in [-0.45, 0.45]:
						_box(k, Vector3(x + s, 0.62, z - 0.4), Vector3(0.82, 0.96, 0.7), WHITE, true)
						_round(k, "cyl", Vector3(x + s, 0.6, z - 0.03), Vector3(0.46, 0.04, 0.46), METAL.darkened(0.3), false, Basis(Vector3.RIGHT, PI * 0.5))
					_goods(k, x - 0.8, x + 0.6, 1.11, z - 0.45)
					_round(k, "taper", Vector3(x + 0.9, 0.36, z + 0.5), Vector3(0.6, -0.44, 0.6), Color(0.75, 0.65, 0.45))
					for j in 4:
						_round(k, "ball", Vector3(x + 0.85 + (j % 2) * 0.18, 0.62, z + 0.42 + (j / 2) * 0.16), Vector3(0.28, 0.18, 0.28), _pick(rng))
				2:
					_rack(k, x, z, 2.4, WOOD, true)
				_:   # moving boxes and a bike that waits for spring
					for j in 5:
						var at := Vector3(x - 0.9 + (j % 3) * 0.8, 0.42 + (j / 3) * 0.58, z + (j % 2) * 0.1)
						_box(k, at, Vector3(0.7, 0.56, 0.7), Color(0.66, 0.5, 0.3).darkened(0.06 * j), true)
						_box(k, at + Vector3(0, 0.285, 0), Vector3(0.12, 0.008, 0.72), Color(0.82, 0.72, 0.5))


## Fill what is left along the walls with standing pieces.
func _dress_walls(k: Dictionary, type: String, barn: bool) -> void:
	var hw: float = k["hw"]
	var hd: float = k["hd"]
	var i := (k["rng"] as RandomNumberGenerator).randi() % 4
	for s in [-1.0, 1.0]:
		var z := -hd + 1.6
		while z < hd - 0.5:
			var x: float = s * (hw - 0.38)
			if _floor_free(k, x, z, 0.6, 1.3):
				i += 1
				match i % 4:
					0: _plant(k, x, z)
					1: _floor_lamp(k, x, z)
					2:   # cabinet with things on top (turned along the wall)
						_box(k, Vector3(x, 0.62, z), Vector3(0.55, 0.98, 1.2), METAL.darkened(0.15) if type in ["office", "clinic", "garage"] else WOOD.darkened(0.1), true)
						for j in 3:
							_box(k, Vector3(x - s * 0.285, 0.34 + j * 0.3, z), Vector3(0.012, 0.03, 0.4), DARK)
							_round(k, "cyl", Vector3(x, 1.22, z - 0.35 + j * 0.35), Vector3(0.18, 0.22, 0.18), [RED, BLUE, WHITE][j])
					_:
						if type == "garage" or barn:
							for j in 3:
								_round(k, "cyl", Vector3(x, 0.27 + j * 0.25, z), Vector3(0.66, 0.23, 0.66), DARK)
							(k["used"] as Array).append(Rect2(x - 0.35, z - 0.35, 0.7, 0.7))
						else:   # crate stack / water cooler
							_box(k, Vector3(x, 0.4, z), Vector3(0.55, 0.54, 0.7), WOOD, true)
							_box(k, Vector3(x, 0.88, z), Vector3(0.45, 0.4, 0.5), WOOD.lightened(0.15))
							_round(k, "ball", Vector3(x, 1.24, z), Vector3(0.36, 0.34, 0.36), Color(0.5, 0.7, 0.9))
			z += 1.7


# ------------------------------------------------------------------ inhabitants react
func _react(p: Node3D, dt: float) -> void:
	_chat -= dt
	for s in sites:
		if s["node"] == null:
			continue
		var here := inside(s, p.global_position) and p.get("in_vehicle") == null
		if cam_owner == s:
			_camera(here)
			if not here:
				cam_owner = {}
		if not here:
			if s["visit"] and distance_to_site(s, p.global_position) > 3.0:
				s["visit"] = false
				s["armed"] = false
				for n in s["npcs"]:
					if is_instance_valid(n):
						n.set("cowering", false)
			continue
		cam_owner = s
		_camera(true)
		var folks: Array = (s["npcs"] as Array).filter(func(n) -> bool: return is_instance_valid(n) and n.state == "idle")
		if folks.is_empty():
			continue
		var gun: bool = Weapons.is_gun(p.get("weapon_id")) and bool(p.call("owns", p.get("weapon_id")))
		var lead: Node3D = folks[0]
		if gun and not s.get("armed", false):
			s["armed"] = true
			s["visit"] = true
			for n: Node3D in folks:
				n.set("cowering", true)
			lead.say_line(SCARED[(int(s["seed"]) + npc_count()) % SCARED.size()])
		elif not gun and not s["visit"]:
			s["visit"] = true
			_chat = 12.0
			lead.say_line(_line(s))
		elif not gun:
			if s.get("armed", false):
				s["armed"] = false
				for n: Node3D in folks:
					n.set("cowering", false)
			elif _chat <= 0.0:
				_chat = 14.0
				folks[randi() % folks.size()].say_line(_line(s))
		if gun and bool(p.get("aiming")) and not s["reported"]:
			var to := lead.global_position - p.global_position
			to.y = 0.0
			if (p.call("facing_forward") as Vector3).dot(to.normalized()) > 0.9:
				s["reported"] = true   # one call per building
				get_node("/root/Missions").call("notify", "ped_threatened")
				get_node("/root/Wanted").call("report_incident", "barge:%d" % s["seed"], "assault", lead.global_position, 120.0)


var cam_owner: Dictionary = {}


func _line(s: Dictionary) -> String:
	var l: Array = LINES[s["type"]]
	return l[randi() % l.size()]


func _camera(indoor: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and cam.get_parent() and "indoor" in cam.get_parent():
		cam.get_parent().set("indoor", indoor)
