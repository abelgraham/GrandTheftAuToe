class_name StreetDecals
extends RefCounted
## Street-level decals as a handful of MultiMesh quad batches (no colliders). Every decal sits >= 2 cm above the
## road deck (y = Y) and carries render_priority so it never z-fights. Textures are tiny procedural images.

const Y := 0.11   # road dashes top out at 0.075
static var _rng := RandomNumberGenerator.new()


static func _tex(kind: String) -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			var c := Color(0, 0, 0, 0)
			match kind:
				"manhole":
					if d < 0.95:
						var ring := 0.55 if d > 0.82 else (0.4 + 0.1 * float(int((x + y) / 4) % 2))
						c = Color(ring * 0.5, ring * 0.5, ring * 0.52, 0.95)
				"grate":
					if absf(u) < 0.95 and absf(v) < 0.95:
						c = Color(0.07, 0.07, 0.08, 0.95) if int((x) / 6) % 2 == 0 else Color(0.3, 0.3, 0.32, 0.95)
				"stain":
					var nz := r.randf() * 0.25
					var a := clampf(1.0 - d - nz, 0.0, 1.0)
					c = Color(0.03, 0.03, 0.04, a * 0.7)
				"salt":
					var a2 := clampf(0.9 - d + (r.randf() - 0.5) * 0.7, 0.0, 1.0)
					c = Color(0.85, 0.87, 0.9, a2 * 0.55)
				"patch":
					if absf(u) < 0.9 and absf(v) < 0.9:
						var g := 0.09 + r.randf() * 0.05
						c = Color(g, g, g + 0.01, 0.9)
						if absf(absf(u) - 0.9) < 0.07 or absf(absf(v) - 0.9) < 0.07:
							c = Color(0.02, 0.02, 0.02, 0.9)
				"stripe":   # worn paint: broad soft scuffs rather than per-pixel speckle
					var wear := 0.5 + 0.25 * sin(x * 0.23 + 3.0 * sin(y * 0.11)) + 0.25 * sin(y * 0.31 + x * 0.07)
					var edge := clampf((1.0 - maxf(absf(u), absf(v))) * 6.0, 0.0, 1.0)
					c = Color(0.80, 0.85, 0.95, (0.35 + 0.4 * wear + r.randf() * 0.08) * edge)
				"track":
					var a3 := 0.5 if (absf(absf(u) - 0.45) < 0.12) else 0.0
					c = Color(0.1, 0.09, 0.09, a3 * (0.5 + r.randf() * 0.5))
				"puddle":
					c = Color(0.55, 0.7, 0.85, clampf(1.0 - d * d * 1.2, 0.0, 1.0) * 0.45)
				"litter":
					if r.randf() < 0.05 and d < 0.9:
						var lg := 0.3 + r.randf() * 0.5
						c = Color(lg, lg * 0.95, lg * 0.85, 0.8)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func _batch(parent: Node3D, kind: String, size: Vector2, xf: Array[Transform3D], prio: int, tint := Color.WHITE) -> void:
	if xf.is_empty():
		return
	var q := QuadMesh.new()
	q.size = size
	q.orientation = PlaneMesh.FACE_Y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(kind)
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.9
	m.render_priority = prio
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Decals_" + kind
	mmi.multimesh = mm
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


static func _t(x: float, z: float, yaw: float, y := Y, sc := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, 1, sc)), Vector3(x, y, z))


static func build(parent: Node3D) -> void:
	_rng.seed = 9917
	var xl: Array = WorldBuilder.X_LINES
	var zl: Array = WorldBuilder.Z_LINES
	var manhole: Array[Transform3D] = []
	var grate: Array[Transform3D] = []
	var stain: Array[Transform3D] = []
	var salt: Array[Transform3D] = []
	var patch: Array[Transform3D] = []
	var stripe: Array[Transform3D] = []
	var track: Array[Transform3D] = []
	var puddle: Array[Transform3D] = []
	var litter: Array[Transform3D] = []
	# along each road
	for x: float in xl:
		var z := WorldBuilder.Z_NORTH + 6.0
		while z < WorldBuilder.Z_SOUTH - 4.0:
			if absf(z) > 8.0 and absf(z - 60.0) > 8.0 and absf(z + 60.0) > 8.0:
				var lane := _rng.randf_range(-3.5, 3.5)
				var k := _rng.randf()
				if k < 0.18:
					manhole.append(_t(x + lane, z, 0.0, Y + 0.002, 1.0))
				elif k < 0.34:
					stain.append(_t(x + lane, z, _rng.randf() * 6.28, Y, _rng.randf_range(0.8, 2.2)))
				elif k < 0.5:
					patch.append(_t(x + lane, z, _rng.randf() * 0.4, Y, _rng.randf_range(1.0, 2.6)))
				elif k < 0.62:
					puddle.append(_t(x + lane, z, _rng.randf() * 6.28, Y, _rng.randf_range(1.2, 2.8)))
				elif k < 0.7:
					grate.append(_t(x + 4.55 * signf(lane + 0.01), z, 0.0, Y, 1.0))
				track.append(_t(x + 1.7, z, 0.0, Y + 0.004, 1.0))
				track.append(_t(x - 1.7, z, 0.0, Y + 0.004, 1.0))
				salt.append(_t(x + (4.2 if _rng.randf() < 0.5 else -4.2), z, _rng.randf() * 6.28, Y, _rng.randf_range(1.5, 3.0)))
			z += 7.0
	for z: float in zl:
		var x := -WorldBuilder.X_EDGE + 6.0
		while x < WorldBuilder.X_EDGE - 4.0:
			if absf(x) > 8.0 and absf(x - 60.0) > 8.0 and absf(x + 60.0) > 8.0:
				var lane := _rng.randf_range(-3.5, 3.5)
				var k := _rng.randf()
				if k < 0.15:
					manhole.append(_t(x, z + lane, 0.0, Y + 0.002))
				elif k < 0.33:
					stain.append(_t(x, z + lane, _rng.randf() * 6.28, Y, _rng.randf_range(0.8, 2.2)))
				elif k < 0.5:
					patch.append(_t(x, z + lane, _rng.randf() * 0.4, Y, _rng.randf_range(1.0, 2.6)))
				elif k < 0.6:
					puddle.append(_t(x, z + lane, _rng.randf() * 6.28, Y, _rng.randf_range(1.2, 2.8)))
				track.append(_t(x, z + 1.7, PI * 0.5, Y + 0.004))
				track.append(_t(x, z - 1.7, PI * 0.5, Y + 0.004))
				salt.append(_t(x, z + (4.2 if _rng.randf() < 0.5 else -4.2), _rng.randf() * 6.28, Y, _rng.randf_range(1.5, 3.0)))
			x += 7.0
	# crosswalk stripes at each intersection (4 sides)
	for x: float in xl:
		for z: float in zl:
			for side in 4:
				var yaw := side * PI * 0.5
				var dir := Vector3(sin(yaw), 0, cos(yaw))
				var lat := Vector3(cos(yaw), 0, -sin(yaw))
				for i in 8:
					var p := Vector3(x, 0, z) + dir * 6.4 + lat * (-4.2 + i * 1.2)
					stripe.append(_t(p.x, p.z, yaw, Y + 0.003))
	for i in 60:   # kerbside litter
		var x2: float = xl[_rng.randi() % xl.size()] + (4.4 if _rng.randf() < 0.5 else -4.4)
		litter.append(_t(x2, _rng.randf_range(-85.0, 60.0), _rng.randf() * 6.28, Y, 2.0))
	_batch(parent, "stain", Vector2(1.5, 1.5), stain, 1)
	_batch(parent, "patch", Vector2(1.5, 1.5), patch, 2)
	_batch(parent, "track", Vector2(1.0, 7.0), track, 3)
	_batch(parent, "salt", Vector2(1.5, 1.5), salt, 4)
	_batch(parent, "puddle", Vector2(1.5, 1.5), puddle, 5)
	_batch(parent, "stripe", Vector2(1.0, 3.5), stripe, 6)
	_batch(parent, "manhole", Vector2(0.9, 0.9), manhole, 7)
	_batch(parent, "grate", Vector2(0.8, 0.5), grate, 8)
	_batch(parent, "litter", Vector2(1.5, 1.5), litter, 9)
