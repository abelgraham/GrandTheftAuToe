class_name AirportGear
extends RefCounted
## Ground equipment parked about both airfields (models from FieldKit). Visual, plus walker-only boxes in the
## story game (SignSolids), so the server's collision export is unchanged and aircraft taxi as before.

const Solids := preload("res://scripts/world/sign_solids.gd")
const FACE_E := -PI / 2.0
const FACE_W := PI / 2.0
const RANGE := 220.0
## [field, model, position, yaw]. Fronts point -Z at yaw 0.
const PARKED := [
	["stc", "tug", Vector3(324.0, 0, -31.0), FACE_E],
	["stc", "bag_cart", Vector3(321.2, 0, -31.0), FACE_E],
	["stc", "bag_cart", Vector3(318.8, 0, -31.0), FACE_E],
	["stc", "belt_loader", Vector3(345.0, 0, -29.0), FACE_W],
	["stc", "stairs_truck", Vector3(357.0, 0, -24.0), PI],
	["stc", "fuel_truck", Vector3(364.0, 0, 6.0), 0.0],
	["stc", "windsock", Vector3(368.0, 0, 21.0), 0.0],
	["msp", "tug", Vector3(258.0, 0, 722.0), FACE_E],
	["msp", "bag_cart", Vector3(255.2, 0, 722.0), FACE_E],
	["msp", "bag_cart", Vector3(252.8, 0, 722.0), FACE_E],
	["msp", "bag_cart", Vector3(250.4, 0, 722.0), FACE_E],
	["msp", "belt_loader", Vector3(286.0, 0, 721.0), FACE_W],
	["msp", "stairs_truck", Vector3(306.0, 0, 724.0), PI],
	["msp", "tug", Vector3(338.0, 0, 719.0), FACE_W],
	["msp", "fuel_truck", Vector3(392.0, 0, 742.0), FACE_W],
	["msp", "windsock", Vector3(452.0, 0, 785.0), 0.0],
]


static func build(wb: Node3D) -> void:
	var groups := {}   # "field|model" -> PARKED rows
	for row: Array in PARKED:
		var key := "%s|%s" % [row[0], row[1]]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(row)
	var root := Node3D.new()
	root.name = "AirportGear"
	wb.add_child(root)
	for key: String in groups:
		var rows: Array = groups[key]
		var mesh := FieldKit.mesh(key.get_slice("|", 1))
		var mid := Vector3.ZERO
		for row: Array in rows:
			mid += (row[2] as Vector3) / rows.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = rows.size()
		var box := mesh.get_aabb()
		for i in rows.size():
			var at: Vector3 = rows[i][2]
			var yaw: float = rows[i][3]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), at - mid))
			var size := box.size
			if size.y > 4.0:   # the windsock: only its mast is in the way
				size = Vector3(0.3, 4.0, 0.3)
				Solids.add(wb, at + Vector3(0, 2.0, 0), size, yaw)
			else:
				Solids.add(wb, at + Basis(Vector3.UP, yaw) * box.get_center(), size, yaw)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = mid
		mmi.visibility_range_end = RANGE
		root.add_child(mmi)
