class_name FieldKit
extends RefCounted
## The aircraft, the parachute, airport ground equipment and breakable street furniture, all built in Blender
## (tools/blender/field_kit.py -> assets/props/field_kit.glb). Three shared materials, shared meshes. Visuals only.

const GLB := "res://assets/props/field_kit.glb"

static var _meshes := {}    # name -> Mesh
static var _origins := {}   # name -> where its origin sits in the model
static var _mats := {}


static func _load() -> void:
	if not _meshes.is_empty():
		return
	var scene: Node = (load(GLB) as PackedScene).instantiate()
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var key := String(n.name)
		var m: Mesh = (n as MeshInstance3D).mesh
		_meshes[key] = m
		_origins[key] = (n as MeshInstance3D).position
		m.surface_set_material(0, material("glass" if key.ends_with("_glass") else "paint"))
	scene.free()


## "paint" (matte), "gloss" (aircraft skin) or "glass". All take their colour from the vertices.
static func material(kind := "paint") -> StandardMaterial3D:
	if not _mats.has(kind):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = {"paint": 0.75, "gloss": 0.38, "glass": 0.08}[kind]
		m.metallic = {"paint": 0.0, "gloss": 0.15, "glass": 0.4}[kind]
		_mats[kind] = m
	return _mats[kind]


static func mesh(name: String) -> Mesh:
	_load()
	return _meshes.get(name)


static func _put(parent: Node3D, name: String, at_origin := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh(name)
	if at_origin:
		mi.position = _origins[name]
	mi.material_override = material("glass" if name.ends_with("_glass") else "gloss")
	parent.add_child(mi)
	return mi


## Fills an Aircraft's `model` node and returns the spinning parts for its `_spin` list. Every mesh carries a
## material_override (burnt on a wreck, restored on repair) and the breakable ones the "tears_off" meta.
static func aircraft(model: Node3D, kind: String) -> Array[Node3D]:
	var spin: Array[Node3D] = []
	if kind == "plane":
		_put(model, "plane_body")
		_put(model, "plane_body_glass")
		for n in ["wing_l", "wing_r", "plane_tail"]:
			_put(model, n).set_meta("tears_off", true)
		spin.append(_spinner(model, "plane_prop", Vector3(0, 1.22, -3.08), "z"))
	else:
		_put(model, "heli_body")
		_put(model, "heli_body_glass")
		_put(model, "heli_tail").set_meta("tears_off", true)
		spin.append(_spinner(model, "heli_rotor", Vector3(0, 2.65, -0.2), "y"))
		spin.append(_spinner(model, "heli_tail_rotor", Vector3(0.2, 1.75, 4.2), "x"))
	return spin


static func _spinner(model: Node3D, name: String, at: Vector3, axis: String) -> Node3D:
	var hub := Node3D.new()
	hub.position = at
	hub.set_meta("axis", axis)
	model.add_child(hub)
	_put(hub, name, false).set_meta("tears_off", true)
	return hub


## The ram-air canopy into `canopy` (scaled by the caller as it unfurls) and its lines into `chute`,
## in the "chute_lines" group.
static func parachute(chute: Node3D, canopy: Node3D) -> void:
	_cloth(canopy, "chute_canopy")
	_cloth(chute, "chute_lines").add_to_group("chute_lines")


static func _cloth(parent: Node3D, name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(name)
	parent.add_child(mi)
	return mi


## Straps the pack onto a character model (facing -Z). Safe to call twice.
static func wear_pack(model: Node3D) -> void:
	if model.has_node("ChutePack"):
		return
	var pack := _cloth(model, "chute_pack")
	pack.name = "ChutePack"
	pack.position = Vector3(0, 1.24, 0.17)


static func drop_pack(model: Node3D) -> void:
	var pack := model.get_node_or_null("ChutePack")
	if pack != null:
		model.remove_child(pack)
		pack.queue_free()
