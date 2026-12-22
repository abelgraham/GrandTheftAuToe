class_name TextureKit
extends RefCounted
## Cached StandardMaterial3D builders over the baked tiles in res://assets/textures (tools/bake_textures.py).
## Every builder returns a SHARED material (no extra draw calls); missing textures fall back to a flat colour.

const DIR := "res://assets/textures/"
static var _mats := {}
static var _texs := {}


static func texture(id: String) -> Texture2D:
	if _texs.has(id):
		return _texs[id]
	var t: Texture2D = null
	var p := DIR + id + ".png"
	if ResourceLoader.exists(p):
		t = load(p) as Texture2D
	_texs[id] = t
	return t


static func _make(id: String, tint: Color, uv: Vector3, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metal
	var t := texture(id)
	if t != null:
		m.albedo_texture = t
		m.uv1_scale = uv
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.texture_repeat = true
	return m


## Generic tiled material: id of a baked tile, multiplied by `tint`, `uv_scale` tiles per mesh UV unit.
static func tex(id: String, tint := Color.WHITE, uv_scale := 1.0, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var k := "%s|%s|%s|%s|%s" % [id, tint.to_html(true), uv_scale, roughness, metallic]
	if not _mats.has(k):
		_mats[k] = _make(id, tint, Vector3(uv_scale, uv_scale, uv_scale), roughness, metallic)
	return _mats[k]


## Car body paint: neutral grain/clearcoat tile tinted by the paint colour.
static func paint(color: Color, uv_scale := 2.0) -> StandardMaterial3D:
	return tex("car_paint", color, uv_scale, 0.38, 0.3)


static func glass() -> StandardMaterial3D:
	var k := "glass"
	if not _mats.has(k):
		var m := _make("glass", Color(0.62, 0.78, 0.9, 0.55), Vector3(1, 1, 1), 0.08, 0.2)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[k] = m
	return _mats[k]


static func tire() -> StandardMaterial3D:
	return tex("tire", Color(0.55, 0.55, 0.58), 3.0, 0.92)


static func chrome() -> StandardMaterial3D:
	return chrome_mat()


static func chrome_mat() -> StandardMaterial3D:
	var k := "chromebright"
	if not _mats.has(k):
		var m := _make("chrome", Color(0.95, 0.96, 1.0), Vector3.ONE, 0.22, 0.45)
		m.emission_enabled = true
		m.emission = Color(0.55, 0.57, 0.62)
		m.emission_energy_multiplier = 0.3
		_mats[k] = m
	return _mats[k]


static func plate() -> StandardMaterial3D:
	return tex("plate", Color.WHITE, 1.0, 0.55)


static func dirt(alpha := 0.5) -> StandardMaterial3D:
	var k := "dirt%s" % alpha
	if not _mats.has(k):
		var m := _make("car_dirt", Color(0.25, 0.2, 0.15, alpha), Vector3(2, 2, 2), 0.95, 0.0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats[k] = m
	return _mats[k]


## Building walls: kind = brick | clapboard | stucco | concrete | wood. `tint` multiplies the tile.
## World-space triplanar: metres_per_tile is the real size of one tile (box UVs are 0..1 per face, so this keeps scale uniform).
static func wall(kind: String, tint := Color.WHITE, metres_per_tile := 3.0) -> StandardMaterial3D:
	return world(kind, tint, metres_per_tile, 0.9)


## Roofs: kind = shingle | rust | concrete | snow
static func roof(kind: String, tint := Color.WHITE, metres_per_tile := 3.0) -> StandardMaterial3D:
	return world(kind, tint, metres_per_tile, 0.85)


## Ground: kind = asphalt | sidewalk | snow | winter_grass | concrete
static func ground(kind: String, tint := Color.WHITE, metres_per_tile := 6.0) -> StandardMaterial3D:
	return world(kind, tint, metres_per_tile, 0.95)


## Triplanar world-space tiling (for boxes whose UV is 0..1 per face regardless of size): metres_per_tile.
static func world(id: String, tint := Color.WHITE, metres_per_tile := 4.0, roughness := 0.9) -> StandardMaterial3D:
	var k := "w|%s|%s|%s|%s" % [id, tint.to_html(true), metres_per_tile, roughness]
	if not _mats.has(k):
		var m := _make(id, tint, Vector3.ONE / metres_per_tile, roughness, 0.0)
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		_mats[k] = m
	return _mats[k]


## Cloth/skin detail helper for characters: fine grain tile tinted.
static func cloth(tint: Color, id := "stucco", uv_scale := 3.0) -> StandardMaterial3D:
	return tex(id, tint, uv_scale, 0.9)
