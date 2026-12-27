class_name GlbCars
extends RefCounted
## The fictional vehicles modelled in Blender (tools/blender/vehicles.py -> assets/props/vehicles.glb).
## Panels arrive as separately named meshes (Hood, DoorL, Grille, HeadLampR...) so CrashFx can crumple, open
## and drop them; wheels, seats and plates are added here. Same footprint and seats as the procedural cars.

const PATH := "res://assets/props/vehicles.glb"
## style -> [display name, wheel radius gap, half track, interior kind, plate]
const INFO := {
	"metro": ["Metro", "std", 0.9, "METRO 4"],
	"regent": ["Regent", "std", 0.9, "RGNT 1"],
	"pico": ["Pico", "std", 0.88, "PICO 22"],
	"taxi": ["Taxi", "std", 0.9, "CAB 317"],
	"hauler": ["Hauler", "bed", 0.93, "HAUL 8"],
	"rancher": ["Rancher", "bed", 0.91, "FARM 63"],
	"dune": ["Dune Runner", "bed", 0.93, "DUNE 4X"],
	"vespera": ["Vespera", "low", 0.89, "VSPR"],
	"halcyon": ["Halcyon", "low", 0.89, "HLCYN"],
	"apex": ["Apex R", "low", 0.92, "APEX R"],
	"summit": ["Summit", "std", 0.92, "SMT 901"],
	"nestor": ["Nestor", "std", 0.91, "NEST 5"],
	"courier": ["Courier", "std", 0.91, "DLVR 12"],
}
const WHEELS_Z := [-1.4, 1.5]

static var _lib := {}       # style -> {part name: [mesh, position]}
static var _painted := {}   # "style|colour|part" -> mesh with the game's materials


static func has(style: String) -> bool:
	return INFO.has(style)


static func available() -> bool:
	return ResourceLoader.exists(PATH)


## [mesh, position] of the modelled engine bay, shown under any car's opened hood.
static func engine_bay() -> Array:
	var part: Array = _library()["metro"]["EngineBay"]
	var mats := {"dark": VehicleBuilder._mc("dark", Color(0.03, 0.03, 0.035), 0.8), "steel": VehicleBuilder._mc("cargsteel", Color(0.3, 0.31, 0.34), 0.45, 0.6),
		"chrome": TextureKit.chrome(), "amber": VehicleBuilder._mc("amber", Color(1.0, 0.55, 0.1), 0.3, 0.0, 0.4)}
	return [_paint(part[0], "enginebay", mats), part[1]]


static func is_low(style: String) -> bool:
	return INFO.has(style) and INFO[style][1] == "low"


static func _library() -> Dictionary:
	if _lib.is_empty():
		var scene: Node = (load(PATH) as PackedScene).instantiate()
		for style: String in INFO:
			var parts := {}
			var holder := scene.find_child(style, true, false) as Node3D
			for c in holder.get_children():
				var mi := c as MeshInstance3D
				if mi != null:
					parts[str(mi.name).trim_prefix(style + "_")] = [mi.mesh, mi.position]
			_lib[style] = parts
		scene.free()
	return _lib


## `m` is VehicleBuilder's material set for this car.
static func build(root: Node3D, m: Dictionary, style: String, color: Color, interior: bool, police := false) -> void:
	var info: Array = INFO[style]
	var parts: Dictionary = _library()[style]
	var mats := {"paint": m["body"], "trim": m["trim"], "dark": m["dark"], "glass": m["glass2"], "chrome": m["chrome"],
		"steel": VehicleBuilder._mc("cargsteel", Color(0.3, 0.31, 0.34), 0.45, 0.6), "amber": m["amber"],
		"white": m["white"], "sign": VehicleBuilder._mc("taxisign", Color(1.0, 0.8, 0.15), 0.4, 0.0, 0.7)}
	# driveable cars own their lamp materials (vehicle.gd switches them); parked ones share, to batch
	var lamps := {"head": SupercarKit._lamp(Color(1.0, 0.95, 0.72), 0.5), "tail": SupercarKit._lamp(Color(0.85, 0.04, 0.04), 0.7)} if interior \
		else {"head": VehicleBuilder._mc("headlens", Color(1.0, 0.95, 0.7), 0.15, 0.0, 0.6), "tail": VehicleBuilder._mc("tail", Color(0.8, 0.05, 0.05), 0.3, 0.0, 0.6)}
	for part: String in parts:
		if part == "Rim":
			continue
		var mi := MeshInstance3D.new()
		mi.name = part
		mi.position = parts[part][1]
		if part.begins_with("HeadLamp") or part.begins_with("TailLamp"):
			mi.mesh = parts[part][0]
			mi.material_override = lamps["head" if part.begins_with("Head") else "tail"]   # per car: switchable
		else:
			mi.mesh = _paint(parts[part][0], "%s|%s|%s" % [style, color.to_html(), part], mats)
		root.add_child(mi)
	_wheels(root, m, parts["Rim"], float(info[2]), style, mats)
	var nose := -2.45
	var low: bool = info[1] == "low"
	for front in [true, false]:
		var l := CharacterBuilder.label(root, info[3], Vector3(0, 0.3 if low else 0.47, nose if front else -nose), 0.09, Color(0.1, 0.1, 0.3))
		l.outline_size = 0
		if front:
			l.rotation.y = PI
	if not interior:
		return
	if low:
		SupercarKit._gt_interior(root, m)
	else:
		VehicleBuilder._interior(root, police, "pickup" if info[1] == "bed" else style, absi(hash(style + color.to_html())))


static func _paint(src: Mesh, key: String, mats: Dictionary) -> Mesh:
	if not _painted.has(key):
		var mesh := src.duplicate() as ArrayMesh
		for s in mesh.get_surface_count():
			var nm := src.surface_get_material(s).resource_name
			mesh.surface_set_material(s, mats.get(nm, mats["dark"]))
		_painted[key] = mesh
	return _painted[key]


## Existing tyres, Blender rims. Front wheels sit in a "SteerPivot" (yaw), every tyre is a "Wheel" (spin).
static func _wheels(root: Node3D, m: Dictionary, rim: Array, half_track: float, style: String, mats: Dictionary) -> void:
	var rim_mesh := _paint(rim[0], style + "|rim", mats)
	var tread := ShapeKit.tmat("tyre", Color(0.1, 0.1, 0.11), ShapeKit.tread(), Vector3(6, 1, 1), 0.92)
	for sx in [-1, 1]:
		for i in 2:
			var host := Node3D.new()
			host.name = ("SteerPivot" if i == 0 else "RearPivot") + ("L" if sx < 0 else "R")
			host.position = Vector3(sx * half_track, 0.34, WHEELS_Z[i])
			root.add_child(host)
			var wheel := Node3D.new()
			wheel.name = "Wheel"
			host.add_child(wheel)
			var axle := Vector3(0, 0, PI / 2.0)
			VehicleBuilder._add(wheel, 0, 0, 0, ShapeKit.tyre(0.335, 0.24), m["rubber"], axle)
			VehicleBuilder._add(wheel, 0, 0, 0, VehicleBuilder._cyl(0.34, 0.17, 18), tread, axle)
			VehicleBuilder._add(wheel, sx * 0.1, 0, 0, rim_mesh, null, Vector3(0, 0 if sx > 0 else PI, 0))
