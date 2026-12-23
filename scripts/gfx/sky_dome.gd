class_name SkyDome
extends Node3D
## Winter atmosphere: graded sky shader (pale horizon -> steel blue, soft cloud bands; Compatibility/web safe)
## and a one-draw-call conifer tree-line silhouette ring that follows the camera so the horizon is never empty.

const SHADER := """
shader_type sky;
uniform vec3 top_col = vec3(0.13, 0.21, 0.44);
uniform vec3 mid_col = vec3(0.36, 0.45, 0.70);
uniform vec3 hor_col = vec3(0.66, 0.65, 0.80);
uniform vec3 sun_col = vec3(1.0, 0.62, 0.38);
float h2(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h2(i), h2(i+vec2(1,0)), f.x), mix(h2(i+vec2(0,1)), h2(i+vec2(1,1)), f.x), f.y); }
float vn3(vec3 p){ float y = floor(p.y); float f = fract(p.y); f = f*f*(3.0-2.0*f);
	return mix(vn(p.xz + y * 17.3), vn(p.xz + (y + 1.0) * 17.3), f); }
void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 c = mix(hor_col, mid_col, smoothstep(0.0, 0.25, h));
	c = mix(c, top_col, smoothstep(0.2, 0.9, h));
	// sunset side: peach along the horizon, a soft halo round the low sun
	vec3 sd = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(-0.8, 0.4, 0.43);
	float toward = max(dot(normalize(EYEDIR.xz + vec2(1e-5)), normalize(sd.xz)), 0.0);
	float low = 1.0 - smoothstep(0.0, 0.34, h);
	c = mix(c, sun_col, pow(toward, 2.0) * low * 0.85);
	c = mix(c, vec3(0.95, 0.66, 0.64), low * low * 0.28);
	float halo = max(dot(EYEDIR, sd), 0.0);
	c += sun_col * (pow(halo, 60.0) * 0.35 + pow(halo, 900.0) * 0.8);
	if (EYEDIR.y > 0.0) {
		// long flat stratus: noise stretched along the horizon, same in every direction
		vec3 p = EYEDIR * vec3(2.4, 13.0, 2.4);
		float n = vn3(p) * 0.65 + vn3(p * 2.3) * 0.35;
		float band = smoothstep(0.50, 0.82, n) * smoothstep(0.03, 0.25, h) * (1.0 - smoothstep(0.6, 0.95, h));
		// cloud bellies catch the last light
		vec3 cloud = mix(vec3(0.80, 0.62, 0.72), vec3(1.0, 0.72, 0.52), toward);
		c = mix(c, cloud, band * 0.6);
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
