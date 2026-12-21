class_name UiKit
extends RefCounted
## Shared UI kit: palette, fonts, spacing, one Theme, scale + safe margins, focus helpers, blips.
## Usage:  control.theme = UiKit.theme()   /   UiKit.button(parent, "Text", callable)
## Design space is the project's 1280x720 logical viewport (stretch canvas_items, aspect expand).
## Cold steel / charcoal plaid, snow white, bandana black, Minnesota-sign gold. Red/blue = wanted only.

# --- palette -----------------------------------------------------------------
const BANDANA := Color("#050607")      # deepest black
const STEEL_900 := Color("#0a0d11")
const STEEL_800 := Color("#10151b")
const STEEL_700 := Color("#182028")
const STEEL_600 := Color("#232d38")
const STEEL_500 := Color("#36424f")
const STEEL_300 := Color("#7f8c9a")
const STEEL_200 := Color("#aab5c0")
const SNOW := Color("#eef3f7")
const GOLD := Color("#d9ac3f")         # Minnesota sign gold
const GOLD_HI := Color("#f3cb63")
const GOLD_DIM := Color("#8a6d28")
const SIGN_BLUE := Color("#16355f")    # the sign's blue, sparingly
const DANGER := Color("#d8584c")       # errors / destructive confirm
const WANTED_RED := Color("#d23a3a")   # police red: wanted level only
const WANTED_BLUE := Color("#3a6fd2")  # police blue: wanted level only

# --- spacing -----------------------------------------------------------------
const SP_XS := 4
const SP_S := 8
const SP_M := 14
const SP_L := 24
const SP_XL := 40
const BUTTON_H := 46
const FS_BODY := 17
const FS_SMALL := 13
const FS_BUTTON := 21
const FS_H2 := 28
const FS_DISPLAY := 76

const CFG := "user://settings.cfg"
const SCALES := [1.0, 1.25, 1.5]

static var _theme: Theme
static var _display_font: FontVariation
static var _bold_font: FontVariation
static var _sfx: Dictionary = {}
static var _sfx_player: AudioStreamPlayer
static var sfx_enabled := true


# --- fonts -------------------------------------------------------------------
## Bundled engine font (Open Sans, SIL OFL) only: identical on every platform incl. web. No extra font files.
static func display_font() -> Font:
	if _display_font == null:
		_display_font = FontVariation.new()
		_display_font.base_font = ThemeDB.fallback_font
		_display_font.variation_embolden = 0.9
		_display_font.spacing_glyph = 2
	return _display_font


static func bold_font() -> Font:
	if _bold_font == null:
		_bold_font = FontVariation.new()
		_bold_font.base_font = ThemeDB.fallback_font
		_bold_font.variation_embolden = 0.45
	return _bold_font


# --- styleboxes ----------------------------------------------------------------
static func flat(fill: Color, border := Color(0, 0, 0, 0), bw := 0, pad := SP_M) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = border
	b.set_border_width_all(bw)
	b.set_corner_radius_all(0)
	b.set_content_margin_all(pad)
	b.anti_aliasing = false
	return b


static func button_box(fill: Color, left: Color, underline: Color, left_w := 0, under_w := 1) -> StyleBoxFlat:
	var b := flat(fill, Color(0, 0, 0, 0), 0, SP_M)
	b.content_margin_left = SP_L
	b.content_margin_top = SP_S
	b.content_margin_bottom = SP_S
	b.border_width_left = left_w
	b.border_width_bottom = under_w
	b.border_color = underline
	# left bar is drawn via the same colour; keep it gold when set
	if left_w > 0:
		b.border_color = left
	return b


static func panel_box(fill := Color(STEEL_900, 0.88), border := STEEL_500) -> StyleBoxFlat:
	var b := flat(fill, border, 1, SP_L)
	b.border_width_top = 2
	b.border_color = border
	return b


# --- the shared theme ----------------------------------------------------------
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = ThemeDB.fallback_font
	t.default_font_size = FS_BODY
	# Label
	t.set_color("font_color", "Label", SNOW)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.0))
	# Button: sharp edges, thin gold underline on hover/focus, gold slab when pressed
	var normal := button_box(Color(STEEL_900, 0.55), GOLD, Color(STEEL_500, 0.6), 0, 1)
	var hover := button_box(Color(STEEL_700, 0.92), GOLD, GOLD, 3, 2)
	var focus := button_box(Color(STEEL_700, 0.96), GOLD_HI, GOLD_HI, 3, 2)
	var pressed := button_box(GOLD, GOLD_HI, GOLD_HI, 3, 2)
	var disabled := button_box(Color(STEEL_900, 0.35), GOLD, Color(STEEL_600, 0.4), 0, 1)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_color("font_color", "Button", SNOW)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", BANDANA)
	t.set_color("font_hover_pressed_color", "Button", BANDANA)
	t.set_color("font_disabled_color", "Button", Color(STEEL_300, 0.6))
	t.set_font_size("font_size", "Button", FS_BUTTON)
	t.set_font("font", "Button", bold_font())
	t.set_constant("h_separation", "Button", SP_M)
	# Panels
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())
	# Fields
	for cls in ["LineEdit", "OptionButton"]:
		t.set_stylebox("normal", cls, flat(STEEL_800, STEEL_500, 1, SP_S + 2))
		t.set_stylebox("focus", cls, flat(STEEL_700, GOLD, 2, SP_S + 1))
		t.set_color("font_color", cls, SNOW)
		t.set_font_size("font_size", cls, FS_BODY)
	t.set_stylebox("hover", "OptionButton", flat(STEEL_700, GOLD_DIM, 1, SP_S + 2))
	t.set_stylebox("pressed", "OptionButton", flat(STEEL_700, GOLD, 1, SP_S + 2))
	t.set_stylebox("read_only", "LineEdit", flat(STEEL_800, STEEL_600, 1, SP_S + 2))
	t.set_color("font_placeholder_color", "LineEdit", STEEL_300)
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_color("selection_color", "LineEdit", Color(GOLD, 0.35))
	t.set_stylebox("panel", "PopupMenu", flat(STEEL_800, STEEL_500, 1, SP_S))
	t.set_stylebox("hover", "PopupMenu", flat(STEEL_600, Color(0, 0, 0, 0), 0, SP_S))
	t.set_font_size("font_size", "PopupMenu", FS_BODY)
	# Progress / sliders
	t.set_stylebox("background", "ProgressBar", flat(STEEL_800, STEEL_600, 1, 0))
	t.set_stylebox("fill", "ProgressBar", flat(GOLD, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("slider", "HSlider", flat(STEEL_600, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("grabber_area", "HSlider", flat(GOLD_DIM, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", flat(GOLD, Color(0, 0, 0, 0), 0, 0))
	# CheckBox: text-only emphasis, gold when focused
	t.set_stylebox("focus", "CheckBox", flat(Color(0, 0, 0, 0), GOLD, 0, 2))
	t.set_color("font_color", "CheckBox", SNOW)
	_theme = t
	return t


## Style a Label as a heading ("display", "h2", "kicker", "dim"). Returns it for chaining.
static func style_label(l: Label, kind: String) -> Label:
	match kind:
		"display":
			l.add_theme_font_override("font", display_font())
			l.add_theme_font_size_override("font_size", FS_DISPLAY)
			l.add_theme_color_override("font_color", SNOW)
		"h2":
			l.add_theme_font_override("font", bold_font())
			l.add_theme_font_size_override("font_size", FS_H2)
			l.add_theme_color_override("font_color", SNOW)
		"kicker":
			l.add_theme_font_override("font", bold_font())
			l.add_theme_font_size_override("font_size", FS_SMALL)
			l.add_theme_color_override("font_color", GOLD)
			l.uppercase = true
		"dim":
			l.add_theme_font_size_override("font_size", FS_SMALL)
			l.add_theme_color_override("font_color", STEEL_300)
		"danger":
			l.add_theme_color_override("font_color", DANGER)
	return l


static func label(parent: Node, text: String, kind := "body") -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	style_label(l, kind)
	if parent:
		parent.add_child(l)
	return l


static func button(parent: Node, text: String, action: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = BUTTON_H
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if action.is_valid():
		b.pressed.connect(action)
	b.pressed.connect(func() -> void: sfx(b, "ok"))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and b.is_visible_in_tree() and not b.has_focus():
			b.grab_focus())
	b.focus_entered.connect(func() -> void: sfx(b, "move"))
	if parent:
		parent.add_child(b)
	return b


## Thin gold rule.
static func rule(parent: Node, width := 64.0, color := GOLD) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(width, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(r)
	return r


static func spacer(parent: Node, h := SP_M) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


# --- scale + safe margins ---------------------------------------------------------
static func load_scale() -> float:
	var cfg := ConfigFile.new()
	if cfg.load(CFG) != OK:
		return 1.0
	return clampf(float(cfg.get_value("ui", "ui_scale", 1.0)), 1.0, 1.5)


## Persists ui_scale in [ui] without touching other sections.
static func save_scale(s: float) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("ui", "ui_scale", clampf(s, 1.0, 1.5))
	cfg.save(CFG)


## Applies a UI scale through the window's content scale factor (text is re-rasterised, stays crisp).
static func apply_scale(window: Window, s := -1.0) -> float:
	if s < 0.0:
		s = load_scale()
	s = clampf(s, 1.0, 1.5)
	window.content_scale_factor = s
	return s


static func scale_label(s: float) -> String:
	return "%d%%" % roundi(s * 100.0)


## Title/action-safe inset for a given logical viewport size (TVs overscan; ~5% each side, never < 28).
static func safe_margins(viewport_size: Vector2) -> Vector2:
	return Vector2(maxf(28.0, viewport_size.x * 0.05), maxf(24.0, viewport_size.y * 0.06)).round()


## Keeps a MarginContainer inside the safe area as the viewport changes.
static func bind_safe_margins(mc: MarginContainer, host: Control, extra := Vector2.ZERO) -> void:
	var apply := func() -> void:
		var m := safe_margins(host.size) + extra
		mc.add_theme_constant_override("margin_left", int(m.x))
		mc.add_theme_constant_override("margin_right", int(m.x))
		mc.add_theme_constant_override("margin_top", int(m.y))
		mc.add_theme_constant_override("margin_bottom", int(m.y))
	host.resized.connect(apply)
	apply.call()


# --- focus helpers ---------------------------------------------------------------------
static func focusables(root: Node) -> Array[Control]:
	var out: Array[Control] = []
	_collect(root, out)
	return out


static func _collect(n: Node, out: Array[Control]) -> void:
	for c in n.get_children():
		if c is Control:
			var ctl := c as Control
			if not ctl.visible:
				continue
			if ctl.focus_mode == Control.FOCUS_ALL and not (ctl is BaseButton and (ctl as BaseButton).disabled):
				out.append(ctl)
		_collect(c, out)


static func focus_first(root: Node) -> bool:
	var f := focusables(root)
	if f.is_empty():
		return false
	f[0].grab_focus()
	return true


## Predictable wrap for up/down: moves focus within `root`'s enabled controls, wrapping at the ends.
## Returns true if it handled the event.
static func wrap_focus(root: Node, event: InputEvent, viewport: Viewport) -> bool:
	var step := 0
	if event.is_action_pressed("ui_down"):
		step = 1
	elif event.is_action_pressed("ui_up"):
		step = -1
	if step == 0:
		return false
	var f := focusables(root)
	if f.is_empty():
		return false
	var cur := viewport.gui_get_focus_owner()
	var i := f.find(cur)
	if cur is Control and i == -1:
		return false   # focus is in some unrelated control (e.g. a slider row); let the engine handle it
	var next := 0 if i == -1 else posmod(i + step, f.size())
	f[next].grab_focus()
	viewport.set_input_as_handled()
	return true


## Call every frame: if focus was lost (mouse click on empty space), put it back.
static func keep_focus(root: Node, viewport: Viewport) -> void:
	var cur := viewport.gui_get_focus_owner()
	if cur != null and cur.is_visible_in_tree() and not (cur is BaseButton and (cur as BaseButton).disabled):
		return
	focus_first(root)


# --- sound hooks ---------------------------------------------------------------------
static func _blip(freq: float, dur: float, vol := 0.25, slide := 0.0) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		var f := freq + slide * t
		ph += TAU * f / rate
		var env := (1.0 - t) * minf(1.0, float(i) / 80.0)
		var v := (signf(sin(ph)) * 0.35 + sin(ph) * 0.65) * env * vol
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


## Hooks: "move", "ok", "back", "deny". Tiny synth blips, generated once.
static func sfx(node: Node, kind: String) -> void:
	if not sfx_enabled or node == null or not node.is_inside_tree():
		return
	if _sfx.is_empty():
		_sfx = {
			"move": _blip(880.0, 0.035, 0.12),
			"ok": _blip(660.0, 0.09, 0.2, 440.0),
			"back": _blip(520.0, 0.08, 0.18, -240.0),
			"deny": _blip(180.0, 0.12, 0.2),
		}
	if _sfx_player == null or not is_instance_valid(_sfx_player):
		_sfx_player = AudioStreamPlayer.new()
		_sfx_player.process_mode = Node.PROCESS_MODE_ALWAYS
		_sfx_player.volume_db = -8.0
		node.get_tree().root.add_child(_sfx_player)
	_sfx_player.stream = _sfx.get(kind, _sfx["move"])
	_sfx_player.play()
