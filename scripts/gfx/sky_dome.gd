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



static func make_sky() -> Sky:
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var sky := Sky.new()
	sky.sky_material = mat
	return sky

# The old camera-following tree ring is gone: the world runs far past 190 m, so it stood across the map like a wall
# between St. Cloud and Rockville. Real forests (Dressing) make the horizon now.
