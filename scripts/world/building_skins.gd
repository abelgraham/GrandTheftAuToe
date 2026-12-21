class_name BuildingSkins
extends RefCounted
## Textured, grimed building skins: world-triplanar wall/roof shader with a dirt gradient near the ground,
## per-building tint variety hashed from position, and window MultiMesh groups (dark-blue glass, warm lit, curtained).

static var _mats := {}
static var _shader: Shader

const CODE := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tile = 3.0;
uniform float grime = 0.5;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 w = abs(wnrm); w /= (w.x + w.y + w.z);
	vec3 c = texture(tex, wpos.zy / tile).rgb * w.x + texture(tex, wpos.xz / tile).rgb * w.y + texture(tex, wpos.xy / tile).rgb * w.z;
	float g = mix(1.0 - grime, 1.0, smoothstep(0.0, 2.6, wpos.y));
	float streak = texture(tex, vec2(wpos.x + wpos.z, wpos.y * 0.15) * 0.37).r;
	g *= mix(0.88, 1.0, smoothstep(0.1, 0.9, streak) + smoothstep(8.0, 1.0, wpos.y) * 0.0);
	ALBEDO = c * tint.rgb * g;
	ROUGHNESS = 0.92;
}
"""


static func _skin(kind: String, tint: Color, tile: float, grime: float) -> Material:
	var k := "%s|%s|%s|%s" % [kind, tint.to_html(false), tile, grime]
	if not _mats.has(k):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = CODE
		var m := ShaderMaterial.new()
		m.shader = _shader
		var t := TextureKit.texture(kind)
		if t == null:
			return null
		m.set_shader_parameter("tex", t)
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("tile", tile)
		m.set_shader_parameter("grime", grime)
		_mats[k] = m
	return _mats[k]


static func _h(x: float, z: float, salt := 0) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233 + salt * 37.719) * 43758.5453, 1.0)


## Body material for a building of base `color` at (x, z).
static func body(color: Color, x: float, z: float, shop: bool) -> Material:
	var r := _h(x, z)
	var kind := "brick"
	if not shop:
		kind = ["clapboard", "stucco", "brick", "concrete"][int(r * 4.0) % 4]
	var v := 0.8 + _h(x, z, 3) * 0.35
	var tint := Color(color.r * v * 1.5 + 0.12, color.g * v * 1.4 + 0.1, color.b * v * 1.3 + 0.1).clamp()
	if kind == "brick":
		tint = Color(0.85 + _h(x, z, 5) * 0.4, 0.55 + _h(x, z, 6) * 0.25, 0.45 + _h(x, z, 7) * 0.2).lerp(tint, 0.25)
	return _skin(kind, tint, 3.0, 0.55)


static func roof(x: float, z: float) -> Material:
	var r := _h(x, z, 9)
	if r < 0.4:
		return _skin("shingle", Color(0.5, 0.5, 0.55), 3.0, 0.0)
	if r < 0.7:
		return _skin("rust", Color(0.7, 0.62, 0.6), 3.0, 0.0)
	return _skin("concrete", Color(0.6, 0.62, 0.66), 3.0, 0.0)


## Window groups: windows that were queued lit become warm / curtained / one-in-six bright; unlit become tinted glass.
static func flush_windows(parent: Node3D, lit: Array, unlit: Array) -> void:
	var groups := {"warm": [], "curtain": [], "bright": [], "dark": [], "dark2": []}
	for t: Transform3D in lit:
		var r := _h(t.origin.x, t.origin.y + t.origin.z * 3.1, 11)
		if r < 0.15:
			groups["bright"].append(t)
		elif r < 0.55:
			groups["warm"].append(t)
		else:
			groups["curtain"].append(t)
	for t: Transform3D in unlit:
		groups["dark" if _h(t.origin.x, t.origin.z + t.origin.y, 13) < 0.5 else "dark2"].append(t)
	var cols := {
		"warm": [Color(0.62, 0.45, 0.24), true], "curtain": [Color(0.36, 0.22, 0.18), true],
		"bright": [Color(1.0, 0.8, 0.45), true], "dark": [Color(0.08, 0.11, 0.18), false], "dark2": [Color(0.14, 0.17, 0.22), false]}
	for key: String in groups:
		var arr: Array = groups[key]
		if arr.is_empty():
			continue
		var q := QuadMesh.new()
		q.size = Vector2(1.3, 1.7)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[key][0]
		m.roughness = 0.25
		m.metallic = 0.3 if not cols[key][1] else 0.0
		if cols[key][1]:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
