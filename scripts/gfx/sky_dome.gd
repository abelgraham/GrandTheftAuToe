class_name SkyDome
extends Node3D
## Winter atmosphere: graded sky shader (pale horizon -> steel blue, soft cloud bands; Compatibility/web safe)
## and a one-draw-call conifer tree-line silhouette ring that follows the camera so the horizon is never empty.

const SHADER := """
shader_type sky;
uniform vec3 top_col = vec3(0.30, 0.42, 0.58);
uniform vec3 mid_col = vec3(0.56, 0.66, 0.77);
uniform vec3 hor_col = vec3(0.80, 0.84, 0.88);
float h2(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h2(i), h2(i+vec2(1,0)), f.x), mix(h2(i+vec2(0,1)), h2(i+vec2(1,1)), f.x), f.y); }
void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 c = mix(hor_col, mid_col, smoothstep(0.0, 0.25, h));
	c = mix(c, top_col, smoothstep(0.2, 0.9, h));
	if (EYEDIR.y > 0.0) {
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.3) * 1.6;
		float n = vn(uv * vec2(1.0, 3.2)) * 0.6 + vn(uv * vec2(2.3, 7.0)) * 0.4;
		float band = smoothstep(0.52, 0.8, n) * smoothstep(0.03, 0.25, h) * (1.0 - smoothstep(0.6, 0.95, h));
		c = mix(c, vec3(0.9, 0.92, 0.95), band * 0.4);
	} else {
		c = hor_col;
	}
	COLOR = c;
}
"""

var _ring: MeshInstance3D


static func make_sky() -> Sky:
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var sky := Sky.new()
	sky.sky_material = mat
	return sky


func _ready() -> void:
	_ring = MeshInstance3D.new()
	_ring.mesh = _tree_ring(190.0, 120)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.3, 0.38, 0.45)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring.material_override = m
	add_child(_ring)


func _process(_d: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		global_position = Vector3(cam.global_position.x, 0.0, cam.global_position.z)


## Ragged conifer line: jagged triangles of varying height, one surface.
static func _tree_ring(r: float, n: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var am := (a0 + a1) * 0.5
		var hgt := rng.randf_range(10.0, 30.0) * (0.6 + 0.4 * sin(am * 3.0))
		var p0 := Vector3(cos(a0) * r, -2.0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, -2.0, sin(a1) * r)
		var pt := Vector3(cos(am) * r, hgt, sin(am) * r)
		st.add_vertex(p0)
		st.add_vertex(pt)
		st.add_vertex(p1)
	return st.commit()
