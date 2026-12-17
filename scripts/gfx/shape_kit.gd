class_name ShapeKit
extends RefCounted
## Rounded meshes and small procedural surface textures for vehicles and weapons (visuals only).
## Everything is cached by parameters so a fleet shares meshes, textures and materials, and the
## textures are tiny (64 px, mipmapped, greyscale-ish detail) to stay web friendly.
## Meshes keep the exact bounding box of the box they replace, so silhouettes, footprints and
## cabin clearances are unchanged.

static var _meshes := {}
static var _texes := {}


# ------------------------------------------------------------------ rounded box
## A box of size (sx,sy,sz) with edges rounded to radius r (clamped), smooth normals, metre-scaled UVs.
static func rbox(sx: float, sy: float, sz: float, r: float, seg := 1) -> ArrayMesh:
	var k := "rb%.3f,%.3f,%.3f,%.3f,%d" % [sx, sy, sz, r, seg]
	if _meshes.has(k):
		return _meshes[k]
	var h := Vector3(sx, sy, sz) * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.95)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stops: Array[Array] = [_stops(h.x, r, seg), _stops(h.y, r, seg), _stops(h.z, r, seg)]
	for axis in 3:
		for sign in [-1.0, 1.0]:
			var a1 := (axis + 1) % 3
			var a2 := (axis + 2) % 3
			var s1: Array = stops[a1]
			var s2: Array = stops[a2]
			for i in s1.size() - 1:
				for j in s2.size() - 1:
					var q := []
					for c in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
						var v := Vector3.ZERO
						v[axis] = sign * h[axis]
						v[a1] = s1[c[0]]
						v[a2] = s2[c[1]]
						q.append(_round(v, h, r))
					# winding: flip for negative faces so normals point outward
					var order := [0, 1, 2, 0, 2, 3] if sign < 0.0 else [0, 2, 1, 0, 3, 2]
					for idx in order:
						var p: Vector3 = q[idx][0]
						st.set_normal(q[idx][1])
						st.set_uv(Vector2(p[a1], p[a2]))
						st.add_vertex(p)
	var mesh := st.commit()
	_meshes[k] = mesh
	return mesh


static func _stops(h: float, r: float, seg: int) -> Array:
	var out := []
	for i in range(seg, 0, -1):
		out.append(-(h - r) - r * float(i) / float(seg))
	out.append(-(h - r))
	out.append(h - r)
	for i in range(1, seg + 1):
		out.append((h - r) + r * float(i) / float(seg))
	return out


static func _round(v: Vector3, h: Vector3, r: float) -> Array:
	var inner := h - Vector3(r, r, r)
	var p := Vector3(clampf(v.x, -inner.x, inner.x), clampf(v.y, -inner.y, inner.y), clampf(v.z, -inner.z, inner.z))
	var d := v - p
	var n := d.normalized() if d.length() > 0.0001 else Vector3.UP
	return [p + n * r, n]


# ------------------------------------------------------------------ lathe (tyres, knobs)
## Surface of revolution about Y. profile: Array of Vector2(radius, y) from bottom to top.
static func lathe(profile: Array, seg: int, key: String, uv_v_scale := 1.0) -> ArrayMesh:
	var k := "lathe" + key
	if _meshes.has(k):
		return _meshes[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var t := (b - a)
		var nr := Vector2(t.y, -t.x).normalized()   # outward in (radius, y)
		var na: Vector2 = nr
		for s in seg:
			var a0 := TAU * float(s) / float(seg)
			var a1 := TAU * float(s + 1) / float(seg)
			var pts := []
			for c in [[a, a0], [b, a0], [b, a1], [a, a1]]:
				var pr: Vector2 = c[0]
				var ang: float = c[1]
				var pos := Vector3(cos(ang) * pr.x, pr.y, sin(ang) * pr.x)
				var nn := Vector3(cos(ang) * na.x, na.y, sin(ang) * na.x)
				pts.append([pos, nn, Vector2(ang / TAU * 6.0, pr.y * uv_v_scale)])
			for idx in [0, 2, 1, 0, 3, 2]:
				st.set_normal(pts[idx][1])
				st.set_uv(pts[idx][2])
				st.add_vertex(pts[idx][0])
	var mesh := st.commit()
	_meshes[k] = mesh
	return mesh


## A tyre lying with its axle along X: rounded shoulders, flat tread. radius/width in metres.
static func tyre(radius: float, width: float) -> ArrayMesh:
	var hw := width * 0.5
	var rs := width * 0.38    # shoulder rounding
	var inner := radius * 0.55
	var prof := [
		Vector2(inner, -hw), Vector2(radius - rs * 0.9, -hw), Vector2(radius - rs * 0.35, -hw + rs * 0.2),
		Vector2(radius - rs * 0.05, -hw + rs * 0.7), Vector2(radius, -hw + rs),
		Vector2(radius, hw - rs), Vector2(radius - rs * 0.05, hw - rs * 0.7), Vector2(radius - rs * 0.35, hw - rs * 0.2),
		Vector2(radius - rs * 0.9, hw), Vector2(inner, hw)]
	return lathe(prof, 20, "tyre%.3f,%.3f" % [radius, width], 2.0)


# ------------------------------------------------------------------ procedural textures
static func _tex(key: String, size: int, painter: Callable) -> ImageTexture:
	if _texes.has(key):
		return _texes[key]
	var img := Image.create(size, size, true, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			img.set_pixel(x, y, painter.call(x, y, size))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_texes[key] = t
	return t


static func _hash(x: int, y: int, s: int) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 2246822519) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0


## Fine paint/vinyl grain: multiplies the albedo by 0.9..1.0.
static func grain(strength := 0.1) -> ImageTexture:
	return _tex("grain%.2f" % strength, 64, func(x, y, _s) -> Color:
		var v := 1.0 - strength * _hash(x, y, 1)
		return Color(v, v, v))


## Tyre tread blocks: dark grooves across and along the circumference.
static func tread() -> ImageTexture:
	return _tex("tread", 64, func(x, y, s) -> Color:
		var groove: bool = (x % 16) < 3 or (y % 32) < 3
		var v := 0.42 if groove else 0.95 - 0.1 * _hash(x, y, 2)
		return Color(v, v, v))


## Fabric weave for seats and door panels.
static func weave() -> ImageTexture:
	return _tex("weave", 32, func(x, y, _s) -> Color:
		var v := 0.8 + 0.2 * (1.0 if ((x / 2) + (y / 2)) % 2 == 0 else 0.0) - 0.06 * _hash(x, y, 3)
		return Color(v, v, v))


## Diamond-checkered grip.
static func checker() -> ImageTexture:
	return _tex("checker", 32, func(x, y, _s) -> Color:
		var d := absi((x % 8) - 4) + absi((y % 8) - 4)
		var v := 1.0 if d > 3 else 0.55
		return Color(v, v, v))


## Wood grain running along V.
static func wood() -> ImageTexture:
	return _tex("wood", 64, func(x, y, _s) -> Color:
		var ring := sin(float(x) * 0.55 + 2.0 * _hash(x / 4, 0, 4)) * 0.5 + 0.5
		var v := 0.78 + 0.22 * ring - 0.08 * _hash(x, y / 8, 5)
		return Color(v, v * 0.97, v * 0.93))


## Fine horizontal slats for grilles.
static func slats() -> ImageTexture:
	return _tex("slats", 32, func(_x, y, _s) -> Color:
		var v := 0.25 if (y % 6) < 2 else 1.0
		return Color(v, v, v))


## Brushed metal.
static func brushed() -> ImageTexture:
	return _tex("brushed", 64, func(x, y, _s) -> Color:
		var v := 0.86 + 0.14 * _hash(x, y / 16, 6)
		return Color(v, v, v))


## Shared textured material. `tex` multiplies the colour; uv scale is repeats per metre.
static func tmat(key: String, color: Color, tex: Texture2D, scale: Vector3, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var k := "tm" + key
	if _texes.has(k):
		return _texes[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = tex
	m.uv1_scale = scale
	m.roughness = rough
	m.metallic = metal
	_texes[k] = m
	return m
