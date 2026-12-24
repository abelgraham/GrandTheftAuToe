class_name StaticMerge
extends RefCounted
## Draw-call reduction: after WorldBuilder.build, static MeshInstance3Ds that share a material are baked into one
## ArrayMesh per CHUNK. Colliders, navmesh, MultiMeshes and labels are not touched.
## A "unit" is something whose visibility or identity matters later (scenery car model, walk-in building, a roof):
## its meshes are only merged among themselves and stay under it. Skipped entirely: scripted nodes, moving bodies,
## the lazy interiors, the bank (holds node refs), explicitly named meshes (outside scenery cars), anything in interiors "hide"/"slabs",
## invisible or transparent meshes, and shaders that are not world-space.

const CHUNK := 48.0
const SMALL := 1.2          # longest side (m) below which a detail is culled at distance
const SMALL_END := 90.0
const CAR_END := 170.0

static var enabled := true  # tests set false to compare

class Bin:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tans := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var parent: Node3D
	var mat: Material
	var shadow := 1
	var layers := 1
	var end := 0.0
	var count := 0


var _bins := {}
var _skip := {}        # instance ids that must survive untouched
var _arrays := {}      # mesh id -> surface arrays
var _mat_ids := {}     # material id -> canonical material (null = do not merge)
var _mat_sigs := {}
var _keep: Array = []   # holds materials alive while their ids are keys
var _tyres: Array = []


static func apply(wb: Node3D) -> void:
	if not enabled:
		return
	var m := StaticMerge.new()
	m._tyres = [ShapeKit.tyre(0.335, 0.24), ShapeKit.tyre(0.85, 0.5), ShapeKit.tyre(0.5, 0.3)]
	var interiors: Variant = wb.get("interiors")
	if interiors != null:
		for s: Dictionary in interiors.sites:
			for n: Object in (s.get("hide", []) as Array) + (s.get("slabs", []) as Array):
				m._skip[n.get_instance_id()] = true
	for n: Object in (wb.get("_extra_nodes") as Dictionary).values():
		if n is MeshInstance3D:
			m._skip[n.get_instance_id()] = true
	for c in wb.get_children():
		if not c.is_queued_for_deletion():   # thrown-away scenery must not come back as merged geometry
			m._walk(c, Transform3D.IDENTITY, null, Transform3D.IDENTITY)
	m._flush(wb)


## Moving cars are not merged (parts deform and spin); small trim just stops casting shadows and culls early.
static func trim_vehicle(model: Node3D) -> void:
	if not enabled:
		return
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or String(mi.name).begins_with("Light"):
			continue
		if (mi.mesh.get_aabb().size * mi.scale.abs()).length() < 1.0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 70.0
		else:
			mi.visibility_range_end = CAR_END


const PROXY_FROM := 18.0     # metres; nearer than this the car is drawn part by part
static var _proxies := {}    # look key -> [ArrayMesh, casts shadow]


## Draw-call LOD for driveable cars: beyond PROXY_FROM a car is one mesh with a surface per material instead
## of thirty parts. The parts stay (wheels spin, dents deform) and take over up close via visibility_parent.
## Lamps (per-car materials) and flashing lights are never folded in.
static func proxy_vehicle(model: Node3D, key: String) -> void:
	if not enabled:
		return
	var parts: Array[MeshInstance3D] = []
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if mi.mesh != null and mi.skin == null and not nm.begins_with("Light") and not nm.contains("Lamp") \
				and _shown_within(mi, model):
			parts.append(mi)
	if parts.size() < 6:
		return
	if not _proxies.has(key):
		_proxies[key] = _bake_proxy(model, parts)
	var made: Array = _proxies[key]
	if made[0] == null:
		return
	var proxy := MeshInstance3D.new()
	proxy.name = "FarProxy"
	proxy.mesh = made[0]
	proxy.cast_shadow = made[1] as GeometryInstance3D.ShadowCastingSetting
	proxy.visibility_range_begin = PROXY_FROM
	proxy.visibility_range_end = CAR_END
	model.add_child(proxy)
	for mi in parts:
		mi.visibility_parent = mi.get_path_to(proxy)
	_merge_near(model, parts, key)


## Up close the fixed bodywork is one mesh too. Wheels, steering, radio and anything that glows (lamps
## change material) stay separate parts; a dent puts every part back (drop_proxy).
static func _merge_near(model: Node3D, parts: Array[MeshInstance3D], key: String) -> void:
	var still: Array[MeshInstance3D] = []
	for mi in parts:
		if not _moves(mi, model) and not _lit(mi):
			still.append(mi)
	if still.size() < 6:
		return
	var near_key := "near|" + key
	if not _proxies.has(near_key):
		_proxies[near_key] = _bake_proxy(model, still)
	var made: Array = _proxies[near_key]
	if made[0] == null:
		return
	var body := MeshInstance3D.new()
	body.name = "NearBody"
	body.mesh = made[0]
	body.cast_shadow = made[1] as GeometryInstance3D.ShadowCastingSetting
	body.visibility_range_end = PROXY_FROM
	model.add_child(body)
	for mi in still:
		mi.visible = false
	model.set_meta("merged_parts", still)


static func _moves(n: Node, top: Node) -> bool:
	var at := n
	while at != null and at != top:
		var nm := String(at.name)
		for tag in ["Wheel", "Steer", "Radio", "Door"]:
			if nm.contains(tag):
				return true
		at = at.get_parent()
	return false


static func _lit(mi: MeshInstance3D) -> bool:
	for surface in mi.mesh.get_surface_count():
		var m := mi.get_active_material(surface) as StandardMaterial3D
		if m != null and m.emission_enabled:
			return true
	return false


## A dented or stripped car must be drawn from its parts at any distance.
static func drop_proxy(model: Node3D) -> void:
	var proxy := model.get_node_or_null("FarProxy")
	if proxy == null:
		return
	for n in model.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).visibility_parent = NodePath()
	model.remove_child(proxy)
	proxy.free()
	var body := model.get_node_or_null("NearBody")
	if body != null:
		for mi: MeshInstance3D in model.get_meta("merged_parts", []):
			mi.visible = true
		model.remove_child(body)
		body.free()


static func _shown_within(n: Node3D, top: Node3D) -> bool:
	var at: Node = n
	while at != null and at != top:
		if at is Node3D and not (at as Node3D).visible:
			return false
		at = at.get_parent()
	return true


static func _bake_proxy(model: Node3D, parts: Array[MeshInstance3D]) -> Array:
	var m := StaticMerge.new()
	var casts := 0
	for mi in parts:
		var xf := mi.transform
		var at := mi.get_parent() as Node3D
		while at != model:
			xf = at.transform * xf
			at = at.get_parent() as Node3D
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			casts = 1
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			if src == null or (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES):
				continue
			var mat := m._canon(src)
			var tint: Variant = null
			var b := src as StandardMaterial3D
			if b != null and mat != null and not b.emission_enabled and not b.vertex_color_use_as_albedo:
				var flat := m._flat_material(b)
				if flat != null:
					tint = b.albedo_color
					mat = flat
			m._append(mi, s, xf, mat if mat != null else src, tint, null, Vector2i.ZERO, 0.0, 0)
	var mesh := ArrayMesh.new()
	for b: Bin in m._bins.values():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays_of(b))
		mesh.surface_set_material(mesh.get_surface_count() - 1, b.mat)
	return [mesh if mesh.get_surface_count() > 0 else null, casts]


## `xf`: node's parent in world space; `unit`: enclosing toggleable node; `inv`: world -> unit.
func _walk(n: Node, xf: Transform3D, unit: Node3D, inv: Transform3D) -> void:
	if _skip.has(n.get_instance_id()) or n is CollisionObject3D and not n is StaticBody3D or n is Skeleton3D:
		return
	if n is Node3D:
		var n3 := n as Node3D
		if not n3.visible or n3.top_level:
			return
		xf = xf * n3.transform
	if n.get_script() != null and not n is WalkInBuilding:
		return
	if n.has_meta("bank_refs"):
		return
	var car := n.is_in_group("scenery_cars")
	if car or n is WalkInBuilding or n.name == &"Roof":
		unit = n as Node3D
		inv = xf.affine_inverse()
	for c in n.get_children():
		_walk(c, xf, unit, inv)
	var mi := n as MeshInstance3D
	if mi != null and not car:
		_take(mi, xf, unit, inv)


func _take(mi: MeshInstance3D, xf: Transform3D, unit: Node3D, inv: Transform3D) -> void:
	if mi.mesh == null or mi.get_child_count() > 0 or mi.skin != null or mi.material_overlay != null:
		return
	var is_car := unit != null and unit.is_in_group("scenery_cars")
	# part names (Hood, Door...) only matter on driveable Vehicles, which build their own model
	if not (is_car or String(mi.name).begins_with("@")) or not mi.get_groups().is_empty() or not mi.get_meta_list().is_empty():
		return
	if mi.visibility_range_end > 0.0 or mi.visibility_range_begin > 0.0 or mi.transparency > 0.0:
		return
	if not is_car and _tyres.has(mi.mesh):
		return   # a loose tyre stays visible to all_cars_test
	if not (mi.mesh is ArrayMesh or mi.mesh is PrimitiveMesh):
		return
	var mats: Array[Material] = []
	var tints: Array = []   # per surface: colour to bake into the vertices, or null
	for s in mi.mesh.get_surface_count():
		if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return
		var src := mi.get_active_material(s)
		var mat := _canon(src)
		if mat == null and is_car and src is BaseMaterial3D and src.next_pass == null:
			mat = src   # a car's own glass panes can share one surface
		if mat == null:
			return
		var tint: Variant = null
		# flat colours differ only by albedo: bake it into vertex colours so they share one draw call
		var b := src as StandardMaterial3D
		# textured materials too: one tile in forty colours would otherwise be forty draw calls
		if b != null and mat != null and not b.emission_enabled:
			var coloured := mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR
			var flat := _flat_material(b) if not (b.vertex_color_use_as_albedo and coloured) else null
			if flat != null:
				tint = b.albedo_color
				mat = flat
		mats.append(mat)
		tints.append(tint)
	if mats.is_empty():
		return
	var box := xf * mi.mesh.get_aabb()
	var end := 0.0
	if is_car:
		end = CAR_END
	elif unit == null and box.get_longest_axis_size() < SMALL and not _glows(mats[0]):
		end = SMALL_END + CHUNK * 0.7
	var cell := Vector2i.ZERO
	if unit == null:
		var p := box.get_center()
		cell = Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	var local := inv * xf
	# details and glass cast no visible shadow, but each caster is one more draw per shadow split
	var shadow := mi.cast_shadow
	var flat_car: bool = is_car and ((tints[0] != null and (mats[0] as BaseMaterial3D).albedo_texture == null) or _glows(mats[0]) \
		or mats[0] is BaseMaterial3D and (mats[0] as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
	if flat_car or box.get_longest_axis_size() < SMALL:
		shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in mats.size():
		_append(mi, s, local, mats[s], tints[s], unit, cell, end, shadow)
	mi.get_parent().remove_child(mi)
	mi.free()


static func _glows(m: Material) -> bool:
	return m is BaseMaterial3D and (m as BaseMaterial3D).emission_enabled


func _flat_material(m: StandardMaterial3D) -> Material:
	var id := -m.get_instance_id()
	if _mat_ids.has(id):
		return _mat_ids[id]
	var f := m.duplicate() as StandardMaterial3D
	f.albedo_color = Color.WHITE
	f.vertex_color_use_as_albedo = true
	f.vertex_color_is_srgb = true
	# vertex-lit, a dozen near-equal roughness values look alike but each was its own draw call per chunk
	f.roughness = 0.35 if m.roughness < 0.5 else 0.9
	var out := _canon(f)
	_mat_ids[id] = out
	return out


static var _stored_names := {}   # material class -> saved property names (the list is slow to rebuild)


static func _stored(m: Material) -> Array:
	var cls := m.get_class()
	if not _stored_names.has(cls):
		var names := []
		for p in m.get_property_list():
			if p["usage"] & PROPERTY_USAGE_STORAGE and not String(p["name"]).begins_with("resource_"):
				names.append(StringName(p["name"]))
		_stored_names[cls] = names
	return _stored_names[cls]


## One shared material per distinct look (many builders make a new identical material per part).
func _canon(m: Material) -> Material:
	if m == null:
		return null
	var id := m.get_instance_id()
	if _mat_ids.has(id):
		return _mat_ids[id]
	var out: Material = m
	if m.next_pass != null:
		out = null
	elif m is ShaderMaterial:
		if (m as ShaderMaterial).shader == null or (m as ShaderMaterial).shader.code != BuildingSkins.CODE:
			out = null
	elif m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED \
				or b.blend_mode != BaseMaterial3D.BLEND_MODE_MIX or (b.uv1_triplanar and not b.uv1_world_triplanar):
			out = null
		elif not b.emission_enabled:
			var sig := []
			for p: StringName in _stored(b):
				sig.append(b.get(p))
			var key := var_to_str(sig) if not b.albedo_texture else var_to_str(sig.filter(func(v: Variant) -> bool: return not v is Object)) \
				+ str(sig.filter(func(v: Variant) -> bool: return v is Object))
			if not _mat_sigs.has(key):
				_mat_sigs[key] = b
			out = _mat_sigs[key]
	_mat_ids[id] = out
	_keep.append(m)
	return out


func _append(mi: MeshInstance3D, surf: int, xf: Transform3D, mat: Material, tint: Variant, unit: Node3D, cell: Vector2i, end: float, shadow: int) -> void:
	var ak := Vector2i(mi.mesh.get_instance_id(), surf)
	if not _arrays.has(ak):
		# primitives rebuild their arrays on the CPU; asking the renderer reads them back from the GPU,
		# which stalls for a long time per mesh in a browser
		_arrays[ak] = (mi.mesh as PrimitiveMesh).get_mesh_arrays() if mi.mesh is PrimitiveMesh else mi.mesh.surface_get_arrays(surf)
	var a: Array = _arrays[ak]
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if v.is_empty() or a[Mesh.ARRAY_NORMAL] == null:
		return
	var has_uv: bool = a[Mesh.ARRAY_TEX_UV] != null and not (a[Mesh.ARRAY_TEX_UV] as PackedVector2Array).is_empty()
	var has_col: bool = a[Mesh.ARRAY_COLOR] != null and not (a[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty()
	if tint != null:
		has_col = true
		if (mat as BaseMaterial3D).albedo_texture == null:
			has_uv = false   # untextured
	# tangents only feed normal maps; rewriting them per vertex was a large part of the load time
	var has_tan: bool = a[Mesh.ARRAY_TANGENT] != null and not (a[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty() \
		and (not mat is BaseMaterial3D or (mat as BaseMaterial3D).normal_enabled)
	var key := [unit.get_instance_id() if unit else 0, mat.get_instance_id(), cell, shadow, mi.layers, end, has_uv, has_col, has_tan]
	var b: Bin = _bins.get(key)
	if b == null:
		b = Bin.new()
		b.parent = unit
		b.mat = mat
		b.shadow = shadow
		b.layers = mi.layers
		b.end = end
		_bins[key] = b
	var base := b.verts.size()
	b.verts.append_array(xf * v)
	var nb := xf.basis.inverse().transposed()
	var nn: PackedVector3Array = Transform3D(nb, Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	if not (is_equal_approx(nb.x.length_squared(), 1.0) and is_equal_approx(nb.y.length_squared(), 1.0) and is_equal_approx(nb.z.length_squared(), 1.0)):
		for i in nn.size():
			nn[i] = nn[i].normalized()
	b.norms.append_array(nn)
	if has_uv:
		b.uvs.append_array(a[Mesh.ARRAY_TEX_UV])
	if tint != null:
		var c := PackedColorArray()
		c.resize(v.size())
		c.fill(tint)
		b.cols.append_array(c)
	elif has_col:
		b.cols.append_array(a[Mesh.ARRAY_COLOR])
	var mirrored := xf.basis.determinant() < 0.0
	if has_tan:
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		for i in v.size():
			var d := (xf.basis * Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])).normalized()
			b.tans.append_array(PackedFloat32Array([d.x, d.y, d.z, -t[i * 4 + 3] if mirrored else t[i * 4 + 3]]))
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var count := ix.size() if not ix.is_empty() else v.size()
	var at := b.idx.size()
	if base == 0 and not mirrored and not ix.is_empty():
		b.idx = ix.duplicate()
		return
	b.idx.resize(at + count)
	for i in count:
		# mirrored transforms flip the winding: swap the 2nd and 3rd corner of each triangle
		var j := i
		if mirrored and i % 3 != 0:
			j = i + 1 if i % 3 == 1 else i - 1
		b.idx[at + i] = base + (ix[j] if not ix.is_empty() else j)


func _flush(wb: Node3D) -> void:
	for b: Bin in _bins.values():
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays_of(b))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = b.mat
		mi.cast_shadow = b.shadow as GeometryInstance3D.ShadowCastingSetting
		mi.layers = b.layers
		mi.visibility_range_end = b.end
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		(b.parent if b.parent else wb).add_child(mi)


static func _arrays_of(b: Bin) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = b.verts
	a[Mesh.ARRAY_NORMAL] = b.norms
	a[Mesh.ARRAY_INDEX] = b.idx
	if not b.uvs.is_empty():
		a[Mesh.ARRAY_TEX_UV] = b.uvs
	if not b.cols.is_empty():
		a[Mesh.ARRAY_COLOR] = b.cols
	if not b.tans.is_empty():
		a[Mesh.ARRAY_TANGENT] = b.tans
	return a
