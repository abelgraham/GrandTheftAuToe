class_name GameSettings
extends RefCounted
## Player settings: one place that loads/saves user://settings.cfg and applies it to the engine.
## Graphics quality: PRESETS (Low/Medium/High) over msaa, render_scale, shadows, draw_distance, texture_quality.
## Sections: [audio] [graphics] [display] [input] [subtitles] [ui] (+ [graphics] retro_look shared with RetroLook).
## Audio: master/music/sfx/voice are linear 0..1. Music/SFX/Voice buses live in default_bus_layout.tres (web playback needs
## them to exist from the start; ensure_buses only fills gaps)
## and players are routed by GameSettings.route_audio (node_added hook) or an explicit `bus` set by the owner.
##   GameSettings.load_all()  GameSettings.apply_all(tree)  GameSettings.save_all()

const DEFAULT_CFG := "user://settings.cfg"
static var cfg_path := DEFAULT_CFG
const BUSES := ["Music", "SFX", "Voice"]
const MSAA_VALUES := [0, 1, 2, 3]   # Viewport.MSAA_DISABLED / 2X / 4X / 8X
const MSAA_NAMES := ["Off", "2x", "4x", "8x"]
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440)]
const SUBTITLE_SIZES := [0.85, 1.0, 1.3]
const SUBTITLE_NAMES := ["Small", "Medium", "Large"]
const PRESET_NAMES := ["Low", "Medium", "High", "Custom"]
## What each preset writes. Medium is the default and matches the game's original picture.
const PRESETS := [
	{"msaa": 0, "render_scale": 0.75, "shadows": 1, "draw_distance": 0, "texture_quality": 0},
	{"msaa": 2, "render_scale": 1.0, "shadows": 2, "draw_distance": 1, "texture_quality": 1},
	{"msaa": 2, "render_scale": 1.0, "shadows": 3, "draw_distance": 2, "texture_quality": 2},
]
const SHADOW_NAMES := ["Off", "Low", "Medium", "High"]
const SHADOW_ATLAS := [2048, 2048, 4096, 4096]
const SHADOW_REACH := [0.0, 35.0, 55.0, 80.0]   # metres
const DISTANCE_NAMES := ["Near", "Normal", "Far"]
const DISTANCE_FAR := [300.0, 0.0, 0.0]         # camera far clamp; 0 = leave the camera alone
const DETAIL_RANGE := [0.65, 1.0, 1.5]          # multiplies every visibility_range_end in the world
const TEXTURE_NAMES := ["Low", "Medium", "High"]
const ANISO := [0, 2, 4]                        # Viewport.ANISOTROPY_DISABLED / 4X / 16X
const MIP_BIAS := [0.5, 0.0, -0.3]
const FPS_CAPS := [0, 30, 60, 90, 120, 144]
const FPS_NAMES := ["Off", "30", "60", "90", "120", "144"]

const DEFAULTS := {
	"master": 1.0, "music": 0.8, "sfx": 1.0, "voice": 1.0,
	"msaa": 2, "render_scale": 1.0, "vsync": true,
	"shadows": 2, "draw_distance": 1, "texture_quality": 1, "fps_cap": 0,
	"fullscreen": false, "resolution": 2,
	"mouse_sens": 1.0, "pad_sens": 1.0, "pad_invert_y": false,
	"subtitles": true, "subtitle_size": 1, "subtitle_speakers": true,
	"show_fps": false,   # test builds turn it on: see default_of
	"ui_scale": 1.0,
}
const RANGES := {
	"master": [0.0, 1.0], "music": [0.0, 1.0], "sfx": [0.0, 1.0], "voice": [0.0, 1.0],
	"render_scale": [0.5, 1.0], "mouse_sens": [0.25, 3.0], "pad_sens": [0.25, 3.0], "ui_scale": [1.0, 1.5],
}
const SECTIONS := {
	"master": "audio", "music": "audio", "sfx": "audio", "voice": "audio",
	"msaa": "graphics", "render_scale": "graphics", "vsync": "graphics",
	"shadows": "graphics", "draw_distance": "graphics", "texture_quality": "graphics", "fps_cap": "graphics",
	"fullscreen": "display", "resolution": "display",
	"mouse_sens": "input", "pad_sens": "input", "pad_invert_y": "input",
	"subtitles": "subtitles", "subtitle_size": "subtitles", "subtitle_speakers": "subtitles",
	"ui_scale": "ui", "show_fps": "ui",
}

static var v: Dictionary = DEFAULTS.duplicate()
static var _loaded := false
static var _hooked := false


static func is_web() -> bool:
	return OS.has_feature("web")


## The counter is on by default when running a test (debug) build or from source; players' exports start without it.
static func default_of(key: String) -> Variant:
	return OS.is_debug_build() if key == "show_fps" else DEFAULTS[key]


## Clamp/validate one value against DEFAULTS' type and RANGES.
static func sanitize(key: String, value: Variant) -> Variant:
	var d: Variant = DEFAULTS[key]
	if d is bool:
		return bool(value)
	if d is int:
		var n := int(value)
		match key:
			"msaa": return clampi(n, 0, MSAA_VALUES.size() - 1)
			"resolution": return clampi(n, 0, RESOLUTIONS.size() - 1)
			"subtitle_size": return clampi(n, 0, SUBTITLE_SIZES.size() - 1)
			"shadows": return clampi(n, 0, SHADOW_NAMES.size() - 1)
			"draw_distance": return clampi(n, 0, DISTANCE_NAMES.size() - 1)
			"texture_quality": return clampi(n, 0, TEXTURE_NAMES.size() - 1)
			"fps_cap": return clampi(n, 0, FPS_CAPS.size() - 1)
		return n
	var r: Array = RANGES.get(key, [0.0, 1.0])
	var f := float(value)
	if is_nan(f) or is_inf(f):
		f = float(d)
	return clampf(f, float(r[0]), float(r[1]))


static func get_value(key: String) -> Variant:
	if not _loaded:
		load_all()
	return v[key]


static func set_value(key: String, value: Variant) -> void:
	v[key] = sanitize(key, value)


static func load_all() -> void:
	_loaded = true
	v = DEFAULTS.duplicate()
	v["show_fps"] = default_of("show_fps")
	var cf := ConfigFile.new()
	if cf.load(cfg_path) != OK:
		return
	for key: String in DEFAULTS:
		v[key] = sanitize(key, cf.get_value(SECTIONS[key], key, default_of(key)))


static func save_all() -> void:
	var cf := ConfigFile.new()
	cf.load(cfg_path)   # keep unrelated keys (retro_look, future sections)
	for key: String in DEFAULTS:
		cf.set_value(SECTIONS[key], key, v[key])
	cf.set_value("graphics", "retro_look", RetroLook.enabled)
	cf.save(cfg_path)


static func reset_defaults() -> void:
	v = DEFAULTS.duplicate()
	v["show_fps"] = default_of("show_fps")
	_loaded = true


# ------------------------------------------------------------------ quality presets
## Index into PRESET_NAMES for the current values (3 = Custom).
static func preset() -> int:
	for i in PRESETS.size():
		var same := true
		for k: String in PRESETS[i]:
			same = same and is_equal_approx(float(get_value(k)), float(PRESETS[i][k]))
		if same:
			return i
	return PRESETS.size()


static func set_preset(i: int) -> void:
	if i >= 0 and i < PRESETS.size():
		for k: String in PRESETS[i]:
			set_value(k, PRESETS[i][k])


# ------------------------------------------------------------------ audio
static func ensure_buses() -> void:
	for bus_name: String in BUSES:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, &"Master")


static func _db(linear: float) -> float:
	return -80.0 if linear <= 0.001 else linear_to_db(linear)


static func apply_audio() -> void:
	ensure_buses()
	AudioServer.set_bus_volume_db(0, _db(float(get_value("master"))))
	for bus_name: String in BUSES:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus_name), _db(float(get_value(bus_name.to_lower()))))


## Routes players that still sit on Master: radio children -> Music, "Speech" -> Voice, everything else -> SFX.
static func route_audio(node: Node) -> void:
	if not (node is AudioStreamPlayer or node is AudioStreamPlayer3D):
		return
	if node.get("bus") != &"Master":
		return
	var bus := &"SFX"
	if node.get_parent() is RadioPlayer:
		bus = &"Music"
	elif node.name == &"Speech":
		bus = &"Voice"
	node.set("bus", bus)


# ------------------------------------------------------------------ graphics / display
static func apply_graphics(tree: SceneTree) -> void:
	var root := tree.root
	root.msaa_3d = MSAA_VALUES[int(get_value("msaa"))] as Viewport.MSAA
	if not is_web():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(get_value("vsync")) else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_CAPS[int(get_value("fps_cap"))]
	reapply_scale(tree)
	apply_quality(tree)


## Textures, shadows and draw distance: the viewport, every sun and everything already in the world.
static func apply_quality(tree: SceneTree) -> void:
	var tq := int(get_value("texture_quality"))
	tree.root.anisotropic_filtering_level = ANISO[tq] as Viewport.AnisotropicFiltering
	tree.root.texture_mipmap_bias = MIP_BIAS[tq]
	var sh := int(get_value("shadows"))
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLAS[sh], true)
	for n in tree.root.find_children("*", "DirectionalLight3D", true, false):
		apply_sun(n as DirectionalLight3D)
	for n in tree.root.find_children("*", "GeometryInstance3D", true, false):
		apply_range(n as GeometryInstance3D)
	if DISTANCE_FAR[int(get_value("draw_distance"))] > 0.0 and tree.root.get_node_or_null("FarClamp") == null:
		var clamp_node := FarClamp.new()
		clamp_node.name = "FarClamp"
		tree.root.add_child.call_deferred(clamp_node)


static func apply_sun(node: Variant) -> void:   # untyped: a deferred call may arrive after the sun is freed
	if not is_instance_valid(node):
		return
	var sun := node as DirectionalLight3D
	if not sun.has_meta("gs_shadow"):
		sun.set_meta("gs_shadow", sun.shadow_enabled)
	var sh := int(get_value("shadows"))
	sun.shadow_enabled = bool(sun.get_meta("gs_shadow")) and sh > 0
	if sun.shadow_enabled:
		sun.directional_shadow_max_distance = SHADOW_REACH[sh]


static func apply_range(node: Variant) -> void:
	if not is_instance_valid(node):
		return
	var g := node as GeometryInstance3D
	if g.visibility_range_end <= 0.0:
		return
	var f: float = DETAIL_RANGE[int(get_value("draw_distance"))]
	if not g.has_meta("gs_range"):
		if f == 1.0:
			return
		# not on car proxies or other begin..end pairs that must not cross over
		if g.visibility_range_end * f <= g.visibility_range_begin:
			return
		g.set_meta("gs_range", g.visibility_range_end)
	g.visibility_range_end = float(g.get_meta("gs_range")) * f


## Suns and ranged meshes that appear after the settings were applied (the world is built after boot).
static func _on_node_added(node: Node) -> void:
	route_audio(node)
	if node is DirectionalLight3D:
		apply_sun.call_deferred(node)
	elif node is GeometryInstance3D and int(get_value("draw_distance")) != 1:
		apply_range.call_deferred(node)


## Runs after the camera rig each frame and pulls the far plane in on short draw distance.
class FarClamp extends Node:
	func _init() -> void:
		process_priority = 1000
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		var limit: float = GameSettings.DISTANCE_FAR[int(GameSettings.get_value("draw_distance"))]
		var cam := get_viewport().get_camera_3d()
		if limit <= 0.0 or cam == null:
			return
		if cam.global_position.y > 12.0:
			limit *= 2.0   # flying: keep the town below in view
		cam.far = minf(cam.far, limit)


## Re-run RetroLook for every world environment (it combines retro scaling with render_scale).
static func reapply_scale(tree: SceneTree) -> void:
	var any := false
	for n in tree.get_nodes_in_group(RetroLook.GROUP):
		RetroLook.apply(n as WorldEnvironment, n.get_viewport(), RetroLook.enabled)
		any = true
	if not any:
		RetroLook._scale(tree.root, false)   # menus: plain render scale on the main viewport


static func apply_display(tree: SceneTree) -> void:
	if is_web() or DisplayServer.get_name() == "headless":
		return
	var w := tree.root
	if bool(get_value("fullscreen")):
		w.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	else:
		w.mode = Window.MODE_WINDOWED
		var res: Vector2i = RESOLUTIONS[int(get_value("resolution"))]
		var usable := DisplayServer.screen_get_usable_rect()
		res = Vector2i(mini(res.x, usable.size.x), mini(res.y, usable.size.y))
		w.size = res
		w.position = usable.position + (usable.size - res) / 2


static func apply_ui(tree: SceneTree) -> void:
	UiKit.apply_scale(tree.root, float(get_value("ui_scale")))


## Called once at startup (Boot autoload) and again by the settings screen after changes.
static func apply_all(tree: SceneTree, display := true) -> void:
	load_all_if_needed()
	apply_audio()
	RetroLook.load_setting()
	apply_graphics(tree)
	if display:
		# At startup, leave a window the player or compositor already made fullscreen or
		# maximized (niri, --fullscreen) instead of forcing it back to a small window.
		if bool(get_value("fullscreen")) or tree.root.mode in [Window.MODE_WINDOWED, Window.MODE_MINIMIZED]:
			apply_display(tree)
	apply_ui(tree)
	if not _hooked:
		_hooked = true
		tree.node_added.connect(_on_node_added)


static func load_all_if_needed() -> void:
	if not _loaded:
		load_all()


# ------------------------------------------------------------------ input / subtitles helpers
static func mouse_sens() -> float:
	return float(get_value("mouse_sens"))


static func subtitle_font(base: int) -> int:
	return roundi(base * float(SUBTITLE_SIZES[int(get_value("subtitle_size"))]))


## Human-readable keys for an action ("W / Up"), skipping duplicates.
static func action_keys(action: String) -> String:
	if not InputMap.has_action(action):
		return "-"
	var parts: PackedStringArray = []
	for e in InputMap.action_get_events(action):
		var s := e.as_text().replace(" (Physical)", "").replace(" - Physical", "")
		if not parts.has(s):
			parts.append(s)
	return " / ".join(parts)
