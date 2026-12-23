class_name ZFix
extends RefCounted
## Removes z-fighting between solid boxes / cylinders that share a face plane: each mesh is grown by the smallest
## multiple of STEP (a few mm, invisible) at which none of its faces coincides with an overlapping face already placed.

const STEP := 0.0042


static func apply(root: Node3D) -> int:
	var planes := {}   # [axis, side, plane bucket] -> Array of Rect2
	var moved := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not (mi.mesh is BoxMesh or mi.mesh is CylinderMesh):
			continue
		var xf := mi.transform
		var p := mi.get_parent()
		var rolling := false
		while p != root and p is Node3D:
			rolling = rolling or String(p.name).begins_with("Wheel") or String(p.name).begins_with("SteerPivot")
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		if rolling:
			continue  # tyres touch the ground exactly and spin
		var box := xf * mi.mesh.get_aabb()
		var chosen := 0
		for k in 8:
			chosen = k
			if not _clashes(planes, box.grow(k * STEP)):
				break
		var final := box.grow(chosen * STEP)
		for f in _faces(final):
			for key in _keys(f[0], f[1], f[2], f[3]):
				if not planes.has(key):
					planes[key] = []
				planes[key].append(f[3])
		if chosen > 0:
			var size := mi.mesh.get_aabb().size
			var s := xf.basis.get_scale()
			mi.scale *= Vector3(1.0 + 2.0 * chosen * STEP / maxf(size.x * s.x, 0.01),
				1.0 + 2.0 * chosen * STEP / maxf(size.y * s.y, 0.01), 1.0 + 2.0 * chosen * STEP / maxf(size.z * s.z, 0.01))
			moved += 1
	return moved


static func _faces(b: AABB) -> Array:
	var out := []
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var rect := Rect2(b.position[u], b.position[v], b.size[u], b.size[v])
		if rect.size.x > 0.008 and rect.size.y > 0.008:
			rect = rect.grow(-0.003)
		out.append([axis, 0, int(round(b.position[axis] / STEP)), rect])
		out.append([axis, 1, int(round(b.end[axis] / STEP)), rect])
	return out


static func _clashes(planes: Dictionary, b: AABB) -> bool:
	for f in _faces(b):
		for d in [-1, 0, 1]:
			for key in _keys(f[0], f[1], f[2] + d, f[3]):
				for r: Rect2 in planes.get(key, []):
					if r.intersects(f[3]):
						return true
	return false


const TILE := 12.0   # faces in one plane are also split into tiles, so only neighbours are compared


static func _keys(axis: int, side: int, level: int, rect: Rect2) -> Array[Vector4i]:
	var out: Array[Vector4i] = []
	for i in range(floori(rect.position.x / TILE), floori(rect.end.x / TILE) + 1):
		for j in range(floori(rect.position.y / TILE), floori(rect.end.y / TILE) + 1):
			out.append(Vector4i(axis * 2 + side, level, i, j))
	return out
