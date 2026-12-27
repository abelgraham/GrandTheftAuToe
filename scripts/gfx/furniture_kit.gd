extends RefCounted
## Indoor props modelled in Blender (tools/blender/furniture.py -> assets/props/furniture.glb). Each prop stands on
## y = 0 with its front toward +Z. Visuals only: colliders, seats and interact points stay with the interiors.
##
## Everything a room places goes into one merged, vertex-coloured mesh (solid + unlit + glass), so a furnished room
## costs two or three draw calls however many pieces it has. Preloaded, not class_name'd (tools compile without it).

const PATH := "res://assets/props/furniture.glb"

static var _parts := {}   # prop name -> Array of [kind, verts, norms, idx, colour, tinted]
static var _mats: Array = []
static var _baked := {}   # [prop, basis, tint] -> shaded [verts, colours, indices]

var _v := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
var _n := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
var _c := [PackedColorArray(), PackedColorArray(), PackedColorArray()]
var _i := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]


static func _load() -> void:
	if not _parts.is_empty() or not ResourceLoader.exists(PATH):
		return
	var scene: Node = (load(PATH) as PackedScene).instantiate()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		var out := []
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var m := mesh.surface_get_material(s) as BaseMaterial3D
			var mn := str(m.resource_name)
			var kind := 1 if mn.begins_with("glow") else (2 if mn.begins_with("glass") else 0)
			out.append([kind, a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX], m.albedo_color, mn.begins_with("tint")])
		_parts[str(node.name)] = out
	scene.free()


static func _materials() -> Array:
	if _mats.is_empty():
		for kind in 3:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = 0.75
			if kind == 1:
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			elif kind == 2:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color = Color(1, 1, 1, 0.22)
				m.roughness = 0.1
			_mats.append(m)
	return _mats


## Place one prop. `yaw` turns its front from +Z, `scl` stretches it in its own axes.
func put(prop: String, pos: Vector3, yaw := 0.0, scl := Vector3.ONE, tint := Color.WHITE) -> void:
	_load()
	if not _parts.has(prop):
		push_error("furniture: no prop '%s'" % prop)
		return
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(scl)
	var xf := Transform3D(basis, pos)
	var nb := basis.inverse().transposed()
	for part: Array in _parts[prop]:
		var kind: int = part[0]
		var col: Color = part[4] * tint if part[5] else part[4]
		col.a = 1.0
		var verts: PackedVector3Array = xf * (part[1] as PackedVector3Array)
		var base: int = (_v[kind] as PackedVector3Array).size()
		_v[kind].append_array(verts)
		for nn: Vector3 in part[2]:
			_n[kind].append((nb * nn).normalized())
		var cols := PackedColorArray()
		cols.resize(verts.size())
		cols.fill(col)
		_c[kind].append_array(cols)
		for i: int in part[3]:
			_i[kind].append(base + i)


## Everything put so far as one MeshInstance3D under `parent`; `range_end` > 0 culls it at that distance.
func commit(parent: Node3D, range_end := 0.0) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for kind in 3:
		if (_v[kind] as PackedVector3Array).is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _v[kind]
		a[Mesh.ARRAY_NORMAL] = _n[kind]
		a[Mesh.ARRAY_COLOR] = _c[kind]
		a[Mesh.ARRAY_INDEX] = _i[kind]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials()[kind])
	var mi := MeshInstance3D.new()
	mi.name = "Furniture"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		mi.visibility_range_end = range_end
	parent.add_child(mi)
	return mi


## For the unshaded procedural rooms (Interiors): append a prop to plain vertex arrays with the same baked shading.
## A room repeats the same piece the same way round many times, so shaded pieces are cached by turn and tint.
static func bake(k: Dictionary, prop: String, xf: Transform3D, tint := Color.WHITE) -> void:
	_load()
	if not _parts.has(prop):
		push_error("furniture: no prop '%s'" % prop)
		return
	var key := [prop, xf.basis, tint]
	var baked: Array = _baked.get(key, [])
	if baked.is_empty():
		var bv := PackedVector3Array()
		var bc := PackedColorArray()
		var bi := PackedInt32Array()
		var nb := xf.basis.inverse().transposed()
		for part: Array in _parts[prop]:
			var col: Color = part[4] * tint if part[5] else part[4]
			var glow: bool = part[0] == 1
			if part[0] == 2:
				col = col.darkened(0.1)
			var base := bv.size()
			bv.append_array(Transform3D(xf.basis, Vector3.ZERO) * (part[1] as PackedVector3Array))
			for nn: Vector3 in part[2]:
				var n := (nb * nn).normalized()
				var shade := 1.0 if glow else clampf(0.82 + 0.18 * n.y + 0.07 * n.z + 0.05 * n.x, 0.6, 1.0)
				bc.append(Color(col.r * shade, col.g * shade, col.b * shade))
			for i: int in part[3]:
				bi.append(base + i)
		baked = [bv, bc, bi]
		if _baked.size() > 300:
			_baked.clear()
		_baked[key] = baked
	var v: Array = k["verts"]
	var ix: Array = k["idx"]
	var start := v.size()
	v.append_array(Transform3D(Basis.IDENTITY, xf.origin) * (baked[0] as PackedVector3Array))
	(k["cols"] as Array).append_array(baked[1])
	var at := ix.size()
	var src: PackedInt32Array = baked[2]
	ix.resize(at + src.size())
	for i in src.size():
		ix[at + i] = start + src[i]
