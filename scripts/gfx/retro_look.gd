class_name RetroLook
extends RefCounted
## PS2-era GTA look: low internal 3D resolution (faster on web), pale winter haze, glow, colour grade,
## ordered dither + vignette post pass. HUD/UI stay full resolution (post layer sits below the HUD).
##   RetroLook.apply(world_env, viewport, enabled)   RetroLook.set_enabled(tree, on)   RetroLook.enabled

const CFG := "user://settings.cfg"
const TARGET_HEIGHT := 480.0   # internal 3D height in pixels: the soft, low-res PS2 picture (MSAA keeps edges calm)
const GROUP := "retro_look_env"

static var enabled := true
static var _loaded := false

const SHADER := """
shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear, repeat_disable;
uniform float levels = 28.0;
uniform float dither = 0.55;
uniform float saturation = 1.18;
uniform float contrast = 1.06;
uniform float vignette = 0.38;
uniform vec3 tint = vec3(1.03, 1.0, 0.95);
uniform float pixel_h = 540.0;   // dither cell grid only; the picture itself is sampled smoothly so antialiased edges stay smooth
const mat4 BAYER = mat4(vec4(0.0, 8.0, 2.0, 10.0), vec4(12.0, 4.0, 14.0, 6.0), vec4(3.0, 11.0, 1.0, 9.0), vec4(15.0, 7.0, 13.0, 5.0));
void fragment() {
	vec2 res = vec2(textureSize(scr, 0));
	vec2 grid = vec2(pixel_h * res.x / res.y, pixel_h);
	vec3 c = texture(scr, SCREEN_UV).rgb;
	ivec2 p = ivec2(floor(SCREEN_UV * grid)) & ivec2(3);
	float b = BAYER[p.x][p.y] / 16.0 - 0.5;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	c *= tint;
	c = floor(c * levels + b * dither + 0.5) / levels;   // posterise with ordered dither
	vec2 q = SCREEN_UV - 0.5;
	c *= 1.0 - vignette * smoothstep(0.25, 0.85, dot(q, q) * 2.0);
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
"""


static func load_setting() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(CFG) == OK:
		enabled = bool(cf.get_value("graphics", "retro_look", true))


static func save_setting() -> void:
	var cf := ConfigFile.new()
	cf.load(CFG)
	cf.set_value("graphics", "retro_look", enabled)
	cf.save(CFG)


## Toggle at runtime for every registered world environment (pause menu).
static func set_enabled(tree: SceneTree, on: bool) -> void:
	enabled = on
	_loaded = true
	save_setting()
	for n in tree.get_nodes_in_group(GROUP):
		apply(n as WorldEnvironment, n.get_viewport(), on)


static func apply(we: WorldEnvironment, vp: Viewport, on: bool = enabled) -> void:
	load_setting()
	if we == null:
		return
	if not we.is_in_group(GROUP):
		we.add_to_group(GROUP)
		we.tree_exiting.connect(func() -> void:
			var v := we.get_viewport()
			if v != null:
				v.scaling_3d_scale = 1.0)
	var env := we.environment
	if env != null:
		_env(env, on)
	var post := we.get_node_or_null("RetroPost") as CanvasLayer
	if on and post == null:
		post = CanvasLayer.new()
		post.name = "RetroPost"
		post.layer = -1
		var r := ColorRect.new()
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := Shader.new()
		sh.code = SHADER
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("pixel_h", TARGET_HEIGHT)
		r.material = m
		post.add_child(r)
		we.add_child(post)
	elif not on and post != null:
		post.queue_free()
	if vp != null:
		_scale(vp, on)
		var cb := Callable(RetroLook, "_scale_on_resize").bind(vp)
		if on and not vp.size_changed.is_connected(cb):
			vp.size_changed.connect(cb)
		elif not on and vp.size_changed.is_connected(cb):
			vp.size_changed.disconnect(cb)


static func _scale_on_resize(vp: Viewport) -> void:
	_scale(vp, enabled)


static func _scale(vp: Viewport, on: bool) -> void:
	var h := float(vp.get_window().size.y) if vp.get_window() != null else 720.0
	var s := 1.0
	if on:
		s = clampf(TARGET_HEIGHT * 1.15 / maxf(h, 1.0), 0.42, 1.0)
	s = minf(s, float(GameSettings.get_value("render_scale")))   # player's render-scale setting caps it
	if not is_equal_approx(vp.scaling_3d_scale, s):
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = s


static func _env(env: Environment, on: bool) -> void:
	if not env.has_meta("retro_orig"):
		env.set_meta("retro_orig", {
			"fog_color": env.fog_light_color, "fog_density": env.fog_density, "fog": env.fog_enabled,
			"glow": env.glow_enabled, "adj": env.adjustment_enabled, "amb": env.ambient_light_energy,
			"tone": env.tonemap_mode, "exp": env.tonemap_exposure})
	var o: Dictionary = env.get_meta("retro_orig")
	if on:
		env.fog_enabled = true
		env.fog_light_color = Color(0.78, 0.82, 0.88)   # pale winter haze
		env.fog_density = 0.0085
		env.glow_enabled = true
		env.glow_intensity = 0.18
		env.glow_strength = 0.9
		env.glow_bloom = 0.0
		env.glow_hdr_threshold = 1.5
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.1
		env.adjustment_contrast = 1.05
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 0.72
	else:
		env.fog_enabled = o["fog"]
		env.fog_light_color = o["fog_color"]
		env.fog_density = o["fog_density"]
		env.glow_enabled = o["glow"]
		env.adjustment_enabled = o["adj"]
		env.tonemap_mode = o["tone"]
		env.tonemap_exposure = o["exp"]
