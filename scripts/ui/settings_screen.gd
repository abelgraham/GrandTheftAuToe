class_name SettingsScreen
extends Control
## Real settings screen (Audio / Graphics / Display / Controls / Subtitles & UI / Keys). Used from the main menu and the
## pause menu. Reads and writes GameSettings (user://settings.cfg) and applies every change immediately.
## Display changes (fullscreen/resolution) get a 15-second keep-or-revert confirmation and are only saved once kept.
## Key bindings are a READ-ONLY list (rebinding was judged too risky: several actions share keys and the web build).
signal closed

const REVERT_SECS := 15.0
const TABS := ["Audio", "Graphics", "Display", "Controls", "Subtitles & UI", "Keys"]

var _tabs: HBoxContainer
var _pages: Array[VBoxContainer] = []
var _tab_buttons: Array[Button] = []
var _panel: PanelContainer
var _scroll: ScrollContainer
var _confirm: PanelContainer
var _confirm_label: Label
var _confirm_t := 0.0
var _prev: Dictionary = {}
var _dirty := false
var _save_t := 0.0
var _fs_check: CheckButton
var _res_opt: OptionButton
var _syncing := false
var _preset_opt: OptionButton
var _quality := {}   # settings key -> its control on the Graphics page
var current_tab := 0


func _ready() -> void:
	theme = UiKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	GameSettings.load_all_if_needed()
	var dim := ColorRect.new()
	dim.color = Color(UiKit.BANDANA, 0.86)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mc := MarginContainer.new()
	add_child(mc)
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UiKit.bind_safe_margins(mc, self)
	var center := CenterContainer.new()
	mc.add_child(center)
	_panel = PanelContainer.new()
	center.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UiKit.SP_M)
	_panel.add_child(col)
	UiKit.label(col, "Settings", "kicker")
	UiKit.label(col, "Options", "h2")
	UiKit.rule(col)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", UiKit.SP_S)
	col.add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_scroll)
	var host := VBoxContainer.new()
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(host)
	for i in TABS.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", UiKit.SP_M)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		host.add_child(page)
		_pages.append(page)
		var b := UiKit.button(_tabs, TABS[i], _show_tab.bind(i))
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.custom_minimum_size.x = 0
		b.toggle_mode = false
		_tab_buttons.append(b)
	_build_audio(_pages[0])
	_build_graphics(_pages[1])
	_build_display(_pages[2])
	_build_controls(_pages[3])
	_build_access(_pages[4])
	_build_keys(_pages[5])
	if GameSettings.is_web():
		_tab_buttons[2].hide()
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiKit.SP_M)
	col.add_child(foot)
	UiKit.button(foot, "Back", close)
	UiKit.button(foot, "Reset to defaults", _reset)
	_build_confirm()
	resized.connect(_fit)
	_fit()
	remember_display()
	_show_tab(0)
	hide()


func _fit() -> void:
	var s := size
	_panel.custom_minimum_size = Vector2(clampf(s.x * 0.7, 720.0, 1100.0), clampf(s.y * 0.86, 520.0, 900.0))
	_scroll.custom_minimum_size.y = _panel.custom_minimum_size.y - 230.0


func open(tab := 0) -> void:
	show()
	_show_tab(tab)


func close() -> void:
	if _confirm.visible:
		_revert_display()
	_flush_save()
	hide()
	UiKit.sfx(self, "back")
	closed.emit()


func _show_tab(i: int) -> void:
	current_tab = i
	for k in _pages.size():
		_pages[k].visible = k == i
		_tab_buttons[k].add_theme_color_override("font_color", UiKit.GOLD_HI if k == i else UiKit.SNOW)
		_tab_buttons[k].add_theme_stylebox_override("normal", _tab_box(k == i))
	_scroll.scroll_vertical = 0
	if is_visible_in_tree():
		_focus_page.call_deferred()


func _tab_box(active: bool) -> StyleBoxFlat:
	var b := UiKit.button_box(Color(UiKit.STEEL_700, 0.9) if active else Color(UiKit.STEEL_900, 0.55), UiKit.GOLD, UiKit.GOLD if active else Color(UiKit.STEEL_500, 0.6), 0, 2 if active else 1)
	b.content_margin_left = UiKit.SP_M
	b.content_margin_right = UiKit.SP_M
	return b


func _focus_page() -> void:
	if not UiKit.focus_first(_pages[current_tab]):
		_tab_buttons[current_tab].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		if _confirm.visible:
			_revert_display()
		else:
			close()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()   # menu input never reaches gameplay


# ------------------------------------------------------------------ rows
func _row(page: Control, caption: String, hint := "") -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", UiKit.SP_L)
	page.add_child(r)
	var l := UiKit.label(r, caption)
	l.custom_minimum_size.x = 260
	if hint != "":
		l.tooltip_text = hint
	return r


func _slider(page: Control, caption: String, key: String, lo: float, hi: float, step: float, fmt: Callable, on_change := Callable()) -> HSlider:
	var r := _row(page, caption)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(GameSettings.get_value(key))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(240, 28)
	s.focus_mode = Control.FOCUS_ALL
	var track := UiKit.flat(UiKit.STEEL_600, Color(0, 0, 0, 0), 0, 0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fillb := UiKit.flat(UiKit.GOLD, Color(0, 0, 0, 0), 0, 0)
	fillb.content_margin_top = 4
	fillb.content_margin_bottom = 4
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fillb)
	s.add_theme_stylebox_override("grabber_area_highlight", fillb)
	r.add_child(s)
	var val := UiKit.label(r, str(fmt.call(s.value)), "dim")
	val.custom_minimum_size.x = 64
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(x: float) -> void:
		if _syncing:
			return
		GameSettings.set_value(key, x)
		val.text = str(fmt.call(x))
		if on_change.is_valid():
			on_change.call()
		_mark())
	return s


func _check(page: Control, caption: String, key: String, on_change := Callable()) -> CheckButton:
	var r := _row(page, caption)
	var c := CheckButton.new()
	c.button_pressed = bool(GameSettings.get_value(key))
	c.focus_mode = Control.FOCUS_ALL
	r.add_child(c)
	c.toggled.connect(func(on: bool) -> void:
		if _syncing:
			return
		GameSettings.set_value(key, on)
		UiKit.sfx(c, "ok")
		if on_change.is_valid():
			on_change.call()
		_mark())
	return c


func _option(page: Control, caption: String, key: String, names: Array, on_change := Callable()) -> OptionButton:
	var o := _row_options(page, caption, names, int(GameSettings.get_value(key)))
	o.item_selected.connect(func(i: int) -> void:
		if _syncing:
			return
		GameSettings.set_value(key, i)
		if on_change.is_valid():
			on_change.call()
		_mark())
	return o


func _row_options(page: Control, caption: String, names: Array, selected: int) -> OptionButton:
	var r := _row(page, caption)
	var o := OptionButton.new()
	for n in names:
		o.add_item(str(n))
	o.selected = selected
	o.custom_minimum_size = Vector2(220, 40)
	r.add_child(o)
	return o


func _pct(x: float) -> String:
	return "%d%%" % roundi(x * 100.0)


func _mult(x: float) -> String:
	return "%.2fx" % x


func _note(page: Control, text: String) -> void:
	var l := UiKit.label(page, text, "dim")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 400
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL


# ------------------------------------------------------------------ pages
func _build_audio(p: Control) -> void:
	var f := _pct
	_slider(p, "Master volume", "master", 0.0, 1.0, 0.05, f, GameSettings.apply_audio)
	_slider(p, "Music and radio", "music", 0.0, 1.0, 0.05, f, GameSettings.apply_audio)
	_slider(p, "Sound effects", "sfx", 0.0, 1.0, 0.05, f, GameSettings.apply_audio)
	_slider(p, "Voices", "voice", 0.0, 1.0, 0.05, f, GameSettings.apply_audio)
	_note(p, "Music covers the radio and score; SFX covers engines, sirens, barks and menu blips; Voices covers dialogue.")


func _build_graphics(p: Control) -> void:
	var r := _row(p, "Retro PS2 look")
	var c := CheckButton.new()
	c.button_pressed = RetroLook.enabled
	r.add_child(c)
	c.toggled.connect(func(on: bool) -> void:
		RetroLook.set_enabled(get_tree(), on)
		UiKit.sfx(c, "ok")
		_mark())
	_note(p, "Dithered, hazy, low-res 3D with a winter colour grade. Off gives clean modern rendering.")
	_preset_opt = _row_options(p, "Quality preset", GameSettings.PRESET_NAMES, GameSettings.preset())
	_preset_opt.set_item_disabled(GameSettings.PRESETS.size(), true)
	_preset_opt.item_selected.connect(func(i: int) -> void:
		if _syncing:
			return
		GameSettings.set_preset(i)
		GameSettings.apply_graphics(get_tree())
		_sync_graphics()
		_mark())
	var apply := func() -> void:
		GameSettings.apply_graphics(get_tree())
		_preset_opt.selected = GameSettings.preset()
	_quality = {
		"msaa": _option(p, "Anti-aliasing (MSAA)", "msaa", GameSettings.MSAA_NAMES, apply),
		"render_scale": _slider(p, "Render scale", "render_scale", 0.5, 1.0, 0.05, _pct, apply),
		"shadows": _option(p, "Shadows", "shadows", GameSettings.SHADOW_NAMES, apply),
		"draw_distance": _option(p, "Draw distance", "draw_distance", GameSettings.DISTANCE_NAMES, apply),
		"texture_quality": _option(p, "Texture quality", "texture_quality", GameSettings.TEXTURE_NAMES, apply),
	}
	_note(p, "Medium is the default. Lower render scale draws the 3D world at reduced resolution (HUD stays sharp); the retro look already caps it on tall screens. Texture quality sets sharpness and anisotropic filtering.")
	if not GameSettings.is_web():
		_check(p, "V-Sync", "vsync", func() -> void: GameSettings.apply_graphics(get_tree()))
	_check(p, "FPS counter", "show_fps")
	_option(p, "Frame rate cap", "fps_cap", GameSettings.FPS_NAMES, func() -> void: GameSettings.apply_graphics(get_tree()))


## Shows the values a preset just wrote.
func _sync_graphics() -> void:
	_syncing = true
	for key: String in _quality:
		var c: Control = _quality[key]
		if c is OptionButton:
			(c as OptionButton).selected = int(GameSettings.get_value(key))
		else:
			(c as HSlider).value = float(GameSettings.get_value(key))
			(c.get_parent().get_child(c.get_index() + 1) as Label).text = _pct((c as HSlider).value)
	_preset_opt.selected = GameSettings.preset()
	_syncing = false


func _build_display(p: Control) -> void:
	_fs_check = _check(p, "Fullscreen", "fullscreen", _display_changed)
	var names: Array = []
	for r: Vector2i in GameSettings.RESOLUTIONS:
		names.append("%d x %d" % [r.x, r.y])
	_res_opt = _option(p, "Window size", "resolution", names, _display_changed)
	_note(p, "Display changes ask you to confirm. If you do nothing for %d seconds they revert." % int(REVERT_SECS))


func _build_controls(p: Control) -> void:
	_slider(p, "Mouse sensitivity", "mouse_sens", 0.25, 3.0, 0.05, _mult)
	_slider(p, "Controller look sensitivity", "pad_sens", 0.25, 3.0, 0.05, _mult)
	_check(p, "Controller: invert look Y", "pad_invert_y")
	_note(p, "The right stick turns the camera. Movement and actions are keyboard and mouse today.")


func _build_access(p: Control) -> void:
	_check(p, "Subtitles", "subtitles")
	_option(p, "Subtitle size", "subtitle_size", GameSettings.SUBTITLE_NAMES)
	_check(p, "Show speaker names", "subtitle_speakers")
	var r := _row(p, "UI scale")
	var o := OptionButton.new()
	for s: float in UiKit.SCALES:
		o.add_item(UiKit.scale_label(s))
	o.selected = _scale_index()
	o.custom_minimum_size = Vector2(220, 40)
	r.add_child(o)
	o.item_selected.connect(func(i: int) -> void:
		if _syncing:
			return
		GameSettings.set_value("ui_scale", UiKit.SCALES[i])
		GameSettings.apply_ui(get_tree())
		_mark())
	_note(p, "Scales menus and HUD text (100 / 125 / 150%). Saved as [ui] ui_scale.")


func _scale_index() -> int:
	var best := 0
	for i in UiKit.SCALES.size():
		if absf(UiKit.SCALES[i] - float(GameSettings.get_value("ui_scale"))) < absf(UiKit.SCALES[best] - float(GameSettings.get_value("ui_scale"))):
			best = i
	return best


const KEY_LIST := [
	["Move", "move_forward"], ["Back", "move_back"], ["Left", "move_left"], ["Right", "move_right"],
	["Sprint", "sprint"], ["Jump", "jump"], ["Interact / enter / exit car", "interact"],
	["Call Oz", "call_oz"], ["Oz stay / follow", "oz_stay"], ["Oz distract", "oz_distract"],
	["Attack", "attack"], ["Weapon wheel", "weapon_wheel"], ["Aim", "aim"], ["Reset car", "reset_vehicle"],
	["Ask Johnny for work", "call_johnny"], ["Radio on/off", "radio_toggle"], ["Radio tune", "radio_tune_down"],
	["Pause", "pause"],
]


func _build_keys(p: Control) -> void:
	_note(p, "Read-only list. Rebinding is not offered: several actions deliberately share keys and the web build relies on fixed keys.")
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", UiKit.SP_XL)
	g.add_theme_constant_override("v_separation", UiKit.SP_S)
	p.add_child(g)
	for e: Array in KEY_LIST:
		var l := UiKit.label(g, e[0])
		l.custom_minimum_size.x = 300
		var k := UiKit.label(g, GameSettings.action_keys(e[1]))
		k.add_theme_color_override("font_color", UiKit.GOLD_HI)


# ------------------------------------------------------------------ display confirm
func _build_confirm() -> void:
	_confirm = PanelContainer.new()
	_confirm.add_theme_stylebox_override("panel", UiKit.panel_box(Color(UiKit.STEEL_800, 0.98), UiKit.GOLD))
	add_child(_confirm)
	_confirm.set_anchors_preset(Control.PRESET_CENTER)
	_confirm.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_confirm.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiKit.SP_M)
	_confirm.add_child(v)
	UiKit.label(v, "Keep these display settings?", "h2")
	_confirm_label = UiKit.label(v, "", "dim")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.SP_M)
	v.add_child(row)
	UiKit.button(row, "Keep", _keep_display)
	UiKit.button(row, "Revert", _revert_display)
	_confirm.hide()


func _display_changed() -> void:
	if GameSettings.is_web():
		return
	if not _confirm.visible:
		_prev = {"fullscreen": _prev_val("fullscreen"), "resolution": _prev_val("resolution")}
	GameSettings.apply_display(get_tree())
	_confirm_t = REVERT_SECS
	_confirm.show()
	_res_opt.disabled = bool(GameSettings.get_value("fullscreen"))
	UiKit.focus_first(_confirm)


var _last_display := {}


func _prev_val(key: String) -> Variant:
	return _last_display.get(key, GameSettings.DEFAULTS[key])


func remember_display() -> void:
	_last_display = {"fullscreen": GameSettings.get_value("fullscreen"), "resolution": GameSettings.get_value("resolution")}


func _keep_display() -> void:
	_confirm.hide()
	remember_display()
	_dirty = true
	_flush_save()
	UiKit.sfx(self, "ok")
	_focus_page()


func _revert_display() -> void:
	_confirm.hide()
	for k in _prev:
		GameSettings.set_value(k, _prev[k])
	GameSettings.apply_display(get_tree())
	_sync_controls()
	UiKit.sfx(self, "back")
	_focus_page()


func _sync_controls() -> void:
	_syncing = true
	_fs_check.button_pressed = bool(GameSettings.get_value("fullscreen"))
	_res_opt.selected = int(GameSettings.get_value("resolution"))
	_res_opt.disabled = _fs_check.button_pressed
	_syncing = false


func _reset() -> void:
	GameSettings.reset_defaults()
	RetroLook.set_enabled(get_tree(), true)
	GameSettings.apply_all(get_tree())
	_dirty = true
	_flush_save()
	for pg in _pages:
		for c in pg.get_children():
			pg.remove_child(c)
			c.queue_free()
	_build_audio(_pages[0])
	_build_graphics(_pages[1])
	_build_display(_pages[2])
	_build_controls(_pages[3])
	_build_access(_pages[4])
	_build_keys(_pages[5])
	remember_display()
	_show_tab(current_tab)


# ------------------------------------------------------------------ persistence
func _mark() -> void:
	_dirty = true
	_save_t = 0.4


func _process(delta: float) -> void:
	if not visible:
		return
	if _confirm.visible:
		_confirm_t -= delta
		_confirm_label.text = "Reverting in %d s unless you press Keep." % ceili(maxf(_confirm_t, 0.0))
		if _confirm_t <= 0.0:
			_revert_display()
	if _dirty and not _confirm.visible:
		_save_t -= delta
		if _save_t <= 0.0:
			_flush_save()


func _flush_save() -> void:
	if _dirty and not _confirm.visible:
		_dirty = false
		GameSettings.save_all()


func _exit_tree() -> void:
	_flush_save()
