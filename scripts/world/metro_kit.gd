extends RefCounted
## Draw-call friendly scenery for the metro and the road signs. Models come from assets/props/metro_props.glb
## (built in Blender by tools/blender/metro_props.py); flat ground slabs are unit boxes. Everything placed
## here is collected into one MultiMesh per model, cull range and 96 m cell. Colliders are separate.

const GLB := "res://assets/props/metro_props.glb"
const CELL := 96.0
enum { FAR, MID, NEAR, TINY }
const RANGE := [0.0, 300.0, 170.0, 90.0]
const SNOW := Color(0.93, 0.96, 1.0)

static var _models := {}   # name -> Mesh ("name__glow" holds the lit parts)
static var _paint: StandardMaterial3D
static var _glow: StandardMaterial3D
static var _unit: BoxMesh

var wb: Node3D
var root: Node3D
var _bins := {}   # [mesh, material, range, cell] -> [transforms, colours]


func _init(world: Node3D, parent: Node3D) -> void:
	wb = world
	root = parent
	_load()


static func _load() -> void:
	if _paint != null:
		return
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 0.85
	_paint.cull_mode = BaseMaterial3D.CULL_BACK
	_glow = _paint.duplicate()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_unit = BoxMesh.new()
	var scene: Node = (load(GLB) as PackedScene).instantiate()
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		_models[String(n.name)] = (n as MeshInstance3D).mesh
	scene.free()


static func mesh(name: String) -> Mesh:
	_load()
	return _models.get(name)


static func material(glow := false) -> StandardMaterial3D:
	_load()
	return _glow if glow else _paint


func _add(m: Mesh, mat: Material, xf: Transform3D, tint: Color, cull: int) -> void:
	var key := [m, mat, cull, floori(xf.origin.x / CELL), floori(xf.origin.z / CELL)]
	if not _bins.has(key):
		_bins[key] = [[], []]
	_bins[key][0].append(xf)
	_bins[key][1].append(tint)


## A Blender model, standing at `pos` and turned by `yaw`.
func put(name: String, pos: Vector3, yaw := 0.0, cull: int = MID, tint := Color.WHITE, scale := Vector3.ONE) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scale), pos)
	assert(_models.has(name), "no such model: " + name)
	_add(_models[name], _paint, xf, tint, cull)
	if _models.has(name + "__glow"):
		_add(_models[name + "__glow"], _glow, xf, Color.WHITE, cull)


## A flat box: ground, road paint, water, kerbs.
func slab(center: Vector3, size: Vector3, color: Color, cull: int = FAR, glow := false, yaw := 0.0) -> void:
	_add(_unit, _glow if glow else _paint, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), center), color.srgb_to_linear(), cull)


## An invisible box to bump into (in the static world, so it is there online too).
func wall(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	wb._collider(center, size).rotation.y = yaw


func label(text: String, pos: Vector3, size: float, color := Color(0.96, 0.96, 0.9), yaw := 0.0, far := 170.0) -> Label3D:
	var l: Label3D = wb._label(root, text, pos, size, color, yaw)
	l.visibility_range_end = far
	return l


## A flat strip `width` wide following `pts` (world x/z), shifted `offset` metres to the right of travel.
## `dash` > 0 paints only every other piece of that length. Visual only: the ground under it is flat.
func ribbon(pts: PackedVector2Array, width: float, y: float, color: Color, offset := 0.0, dash := 0.0, cull: int = FAR) -> void:
	var line := resample(pts, dash if dash > 0.0 else 4.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(color.srgb_to_linear())
	st.set_normal(Vector3.UP)
	for i in line.size() - 1:
		if dash > 0.0 and i % 2 == 1:
			continue
		var n0 := _right(line, i)
		var n1 := _right(line, i + 1)
		var a := line[i] + n0 * (offset - width * 0.5)
		var b := line[i] + n0 * (offset + width * 0.5)
		var c := line[i + 1] + n1 * (offset + width * 0.5)
		var d := line[i + 1] + n1 * (offset - width * 0.5)
		for p: Vector2 in [a, d, c, a, c, b]:
			st.add_vertex(Vector3(p.x, y, p.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat: StandardMaterial3D = _paint.duplicate()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if cull != FAR:
		var box := mi.mesh.get_aabb()
		mi.visibility_range_end = RANGE[cull] + box.size.length() * 0.5
	root.add_child(mi)


static func _right(line: PackedVector2Array, i: int) -> Vector2:
	var d := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
	return Vector2(-d.y, d.x).normalized()


## The same polyline cut into equal pieces about `step` long.
static func resample(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var n := maxi(1, roundi(total / step))
	var out := PackedVector2Array()
	for k in n + 1:
		out.append(at_length(pts, total * k / n)[0])
	return out


## [position, unit direction] `d` metres along a polyline (clamped to its ends).
static func at_length(pts: PackedVector2Array, d: float) -> Array:
	for i in pts.size() - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		if d <= seg or i == pts.size() - 2:
			var dir := (pts[i + 1] - pts[i]) / maxf(seg, 0.001)
			return [pts[i] + dir * clampf(d, 0.0, seg), dir]
		d -= seg
	return [pts[0], Vector2.DOWN]


## Text shrunk to fit a face `w` x `h` metres.
func fit_label(text: String, pos: Vector3, w: float, h: float, color := Color(0.96, 0.96, 0.9), yaw := 0.0, far := 170.0) -> Label3D:
	var lines := text.split("\n")
	var longest := 1
	for s in lines:
		longest = maxi(longest, s.length())
	return label(text, pos, minf(w / (longest * 0.66), h / (lines.size() * 1.5)), color, yaw, far)


func flush() -> void:
	for key: Array in _bins:
		var xfs: Array = _bins[key][0]
		var cols: Array = _bins[key][1]
		var cull: int = key[2]
		var mid := Vector3((key[3] + 0.5) * CELL, 0.0, (key[4] + 0.5) * CELL)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = key[0]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			var xf: Transform3D = xfs[i]
			xf.origin -= mid
			mm.set_instance_transform(i, xf)
			mm.set_instance_color(i, cols[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = key[1]
		mmi.position = mid
		if cull != FAR:
			mmi.visibility_range_end = RANGE[cull] + CELL * 0.6
		if cull >= NEAR:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
	_bins.clear()
