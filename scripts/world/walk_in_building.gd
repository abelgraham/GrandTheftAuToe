class_name WalkInBuilding
extends Node3D
## Seamless enterable building: a hollow shell standing at its real place in the street with an open
## doorway you simply walk through (no fade, no teleport). Everything solid is on collision layer 1
## under WorldBuilder.statics, so navigation, the minimap export and the server's map.json all see the
## walls, the doorway and the furniture exactly as the client does.
##
## Local frame: +Z points out of the door into the street, -Z is the back wall, X is lateral.
## The node is rotated so local +Z matches `out` (world). Interiors are dressed by an interior script
## (see StoneysInterior) that gets this node and the WorldBuilder.
##
## Rollout for every other building: see BUILDING_ROLLOUT.md.

var id := ""
var display_name := ""
var size := Vector2(11.0, 13.0)   # lateral (X) x depth (Z), inner clear size
var wall_h := 4.2
var door_w := 2.8
var back_door := Vector2.ZERO     # optional rear doorway: x = local centre, y = width (0 = none)
var out := Vector3(-1, 0, 0)      # world direction from the door into the street
var roof: Node3D                  # always shown; CameraRig stays under it (group "walk_ins")
var anchors := {}                 # name -> local Vector3 (counter, stools, door, ...)
var _wb: Node3D

const T := 0.3


## spec: id, name, center (Vector3), size (Vector2 X,Z inner), h, out (Vector3), door_w, color (Color)
static func build(wb: Node3D, spec: Dictionary) -> WalkInBuilding:
	var b := WalkInBuilding.new()
	b._wb = wb
	b.id = str(spec["id"])
	b.name = "Building_" + b.id
	b.display_name = str(spec.get("name", b.id))
	b.size = spec.get("size", Vector2(11, 13))
	b.wall_h = float(spec.get("h", 4.2))
	b.door_w = float(spec.get("door_w", 2.8))
	b.back_door = spec.get("back_door", Vector2.ZERO)
	b.out = spec.get("out", Vector3(-1, 0, 0))
	b.position = spec["center"]
	b.rotation.y = atan2(b.out.x, b.out.z)
	wb.add_child(b)
	b._shell(spec.get("color", Color(0.28, 0.3, 0.36)))
	return b


func _body(center: Vector3, sz: Vector3, color: Color, collide := true) -> void:
	# local-space box: collider under the statics (so the navmesh and server export see it), mesh on the node
	if collide:
		collider(center, sz)
	CharacterBuilder.mesh(self, CharacterBuilder.box(sz), center, _wb._mat(color, 0.95))


## Collider only, for furniture whose model is separate (Furniture kit).
func collider(center: Vector3, sz: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	_wb.statics.add_child(sb)
	sb.global_transform = global_transform * Transform3D(Basis.IDENTITY, center)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	sb.add_child(cs)


## A solid piece of furniture/wall, public for interior scripts.
func solid(center: Vector3, sz: Vector3, color: Color) -> void:
	_body(center, sz, color, true)


func deco(center: Vector3, sz: Vector3, color: Color, rough := 0.9, emissive := 0.0) -> MeshInstance3D:
	return CharacterBuilder.mesh(self, CharacterBuilder.box(sz), center, _wb._mat(color, rough, emissive))


func _shell(color: Color) -> void:
	var w := size.x
	var d := size.y
	var h := wall_h
	add_to_group("walk_ins")
	var trim := color.lightened(0.18)
	# floor (visual; the ground is the physics floor) and a darker threshold strip through the door
	deco(Vector3(0, 0.03, 0), Vector3(w, 0.06, d), Color(0.36, 0.26, 0.18), 0.8)
	deco(Vector3(0, 0.05, d * 0.5 - 0.5), Vector3(door_w + 0.6, 0.04, 1.0), Color(0.2, 0.2, 0.22), 0.9)
	# back and side walls
	if back_door.y > 0.0:
		var x0 := -w * 0.5 - T
		var x1 := w * 0.5 + T
		var g0 := back_door.x - back_door.y * 0.5
		var g1 := back_door.x + back_door.y * 0.5
		_body(Vector3((x0 + g0) * 0.5, h * 0.5, -d * 0.5 - T * 0.5), Vector3(g0 - x0, h, T), color)
		_body(Vector3((g1 + x1) * 0.5, h * 0.5, -d * 0.5 - T * 0.5), Vector3(x1 - g1, h, T), color)
		deco(Vector3(back_door.x, (h + 2.7) * 0.5, -d * 0.5 - T * 0.5), Vector3(back_door.y, h - 2.7, T), color)
	else:
		_body(Vector3(0, h * 0.5, -d * 0.5 - T * 0.5), Vector3(w + 2.0 * T, h, T), color)
	_body(Vector3(-w * 0.5 - T * 0.5, h * 0.5, 0), Vector3(T, h, d), color)
	_body(Vector3(w * 0.5 + T * 0.5, h * 0.5, 0), Vector3(T, h, d), color)
	# front wall with the doorway gap; the lintel is above head height (not part of the 2D footprint)
	var side := (w + 2.0 * T - door_w) * 0.5
	for s in [-1.0, 1.0]:
		_body(Vector3(s * (door_w * 0.5 + side * 0.5), h * 0.5, d * 0.5 + T * 0.5), Vector3(side, h, T), color)
	deco(Vector3(0, (h + 2.7) * 0.5, d * 0.5 + T * 0.5), Vector3(door_w, h - 2.7, T), color)
	# corner pilasters, plinth, snowy parapet
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			deco(Vector3(sx * (w * 0.5 + T), h * 0.5, sz * (d * 0.5 + T)), Vector3(0.5, h, 0.5), trim, 0.95)
	var plinth := (w + 0.6 - door_w) * 0.5
	for s in [-1.0, 1.0]:
		deco(Vector3(s * (door_w * 0.5 + plinth * 0.5), 0.4, d * 0.5 + T + 0.04), Vector3(plinth, 0.8, 0.12), color.darkened(0.45))
	SwingDoor.hang(self, Vector3(0, 0, d * 0.5 + T * 0.5), door_w, 2.66, "wood" if id == "aaron_home" else "glass")
	if back_door.y > 0.0:
		SwingDoor.hang(self, Vector3(back_door.x, 0, -d * 0.5 - T * 0.5), back_door.y, 2.66, "wood")
	# ceiling lining and beams just under the roof slab, so it looks finished from below
	deco(Vector3(0, h - 0.03, 0), Vector3(w - 0.004, 0.02, d - 0.004), Color(0.7, 0.6, 0.46), 0.95, 0.2)
	var bz := -d * 0.5 + 2.6
	while bz < d * 0.5 - 1.0:
		deco(Vector3(0, h - 0.1, bz), Vector3(w - 0.01, 0.12, 0.18), Color(0.3, 0.2, 0.13), 0.9)
		bz += 3.4
	# roof: slab + snow. Its underside is the ceiling
	roof = Node3D.new()
	roof.name = "Roof"
	add_child(roof)
	CharacterBuilder.mesh(roof, CharacterBuilder.box(Vector3(w + 1.2, 0.35, d + 1.2)), Vector3(0, h + 0.17, 0), _wb._mat(color.darkened(0.3), 0.95))
	CharacterBuilder.mesh(roof, CharacterBuilder.box(Vector3(w + 1.4, 0.3, d + 1.4)), Vector3(0, h + 0.5, 0), _wb._mat(Color(0.95, 0.97, 1.0), 1.0))
	anchors["door"] = Vector3(0, 0, d * 0.5 + 1.0)
	anchors["inside"] = Vector3(0, 0, d * 0.5 - 1.2)
	var light := OmniLight3D.new()
	light.distance_fade_enabled = true   # an indoor lamp is invisible from three blocks away
	light.distance_fade_begin = 40.0
	light.distance_fade_length = 10.0
	light.light_color = Color(1.0, 0.8, 0.55)
	light.light_energy = 1.4
	light.omni_range = 11.0
	light.position = Vector3(0, h - 0.8, 0)
	add_child(light)


## Inside the walls (not the street, not the doorway apron). Used for the camera ceiling, service and combat rules.
func contains(p: Vector3) -> bool:
	var l := to_local(p)
	return absf(l.x) < size.x * 0.5 - 0.05 and l.z > -size.y * 0.5 + 0.05 and l.z < size.y * 0.5 - 0.1


func local_to_world(l: Vector3) -> Vector3:
	return to_global(l)


## Yaw (Godot rotation.y of a model) so a character faces local direction `dir` (e.g. -Z, the bar).
func yaw_facing(dir_local: Vector3) -> float:
	var w := global_transform.basis * dir_local
	return atan2(-w.x, -w.z)
