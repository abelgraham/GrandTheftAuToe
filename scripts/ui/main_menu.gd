extends Control
## Title screen: cover art backdrop (TitleArt) + left menu column. One persistent scene; submenus
## (Settings, Credits) and the New Game confirm swap pages in place without rebuilding anything.

const ART := preload("res://scripts/ui/title_art.gd")
const SAVE_PATH := "user://save.json"   # same as SaveManager.PATH
var settings_scene := "res://scenes/settings.tscn"   # built by the settings worker; "" or missing -> inline page

var page := "home"
var _pages: Dictionary = {}
var _col: VBoxContainer
var _stack: VBoxContainer
var _art: Control
var _continue: Button
var _continue_note: Label
var _new_btn: Button
var _modal: Control
var _modal_yes: Button
var _modal_no: Button
var _scale_btns: Array[Button] = []
var _retro_btn: Button
var _quit: Button
var _fade: Tween


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	UiKit.apply_scale(get_window())
	_art = ART.new()
	add_child(_art)
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mc := MarginContainer.new()
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mc)
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UiKit.bind_safe_margins(mc, self)
	_col = VBoxContainer.new()
	_col.custom_minimum_size.x = 400
	_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_col.add_theme_constant_override("separation", 0)
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(_col)
	_build_header()
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_child(grow)
	_stack = VBoxContainer.new()
	_stack.add_theme_constant_override("separation", 0)
	_col.add_child(_stack)
	_build_home()
	_build_settings()
	_build_credits()
	UiKit.spacer(_col, UiKit.SP_M)
	var hint := UiKit.label(_col, "W / S or D-pad   move        Enter or A   select        Esc or B   back", "dim")
	hint.add_theme_font_size_override("font_size", 11)
	_build_modal()
	_show_page("home", false)


func _build_header() -> void:
	var parts := GameConfig.TITLE.split(":", false, 1)
	UiKit.label(_col, "Welcome to Minnesota", "kicker")
	UiKit.spacer(_col, UiKit.SP_S)
	var first := parts[0].strip_edges().to_upper() if parts.size() > 1 else GameConfig.TITLE.to_upper()
	var t1 := UiKit.label(_col, first, "display")
	t1.name = "Title"
	if parts.size() > 1:
		var t2 := UiKit.label(_col, parts[1].strip_edges().to_upper(), "display")
		t2.name = "TitleSub"
		t2.add_theme_font_size_override("font_size", 50)
		t2.add_theme_color_override("font_color", UiKit.GOLD)
	UiKit.spacer(_col, UiKit.SP_M)
	UiKit.rule(_col, 96)
	UiKit.spacer(_col, UiKit.SP_S)
	UiKit.label(_col, "Cold nights. Hot takes. Zero chill.", "dim").add_theme_font_size_override("font_size", 15)


func _new_page(id: String) -> VBoxContainer:
	var p := VBoxContainer.new()
	p.name = id
	p.add_theme_constant_override("separation", 6)
	_stack.add_child(p)
	_pages[id] = p
	return p


func _build_home() -> void:
	var p := _new_page("home")
	_continue = UiKit.button(p, "Continue", _continue_game)
	_new_btn = UiKit.button(p, "New Game", _new_pressed)
	UiKit.button(p, "Multiplayer", _multiplayer)
	UiKit.button(p, "Settings", _settings_pressed)
	UiKit.button(p, "Credits", func() -> void: _show_page("credits"))
	_quit = UiKit.button(p, "Quit", func() -> void: get_tree().quit())
	_continue.name = "Continue"
	_new_btn.name = "NewGame"
	_quit.name = "Quit"
	_refresh_save_state()
	_continue_note = UiKit.label(p, "", "dim")
	_continue_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not has_valid_save():
		_continue_note.text = "No saved game yet. Start a New Game."
	if OS.has_feature("web"):
		_quit.disabled = true
		_continue_note.text = (_continue_note.text + "\n" if _continue_note.text != "" else "") + "Quit is unavailable in the browser. Close the tab to leave."


## A save counts only if it parses and has the fields SaveManager.load_game requires.
static func has_valid_save() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var js := JSON.new()
	if js.parse(FileAccess.get_file_as_string(SAVE_PATH)) != OK:
		return false
	var d: Variant = js.data
	if typeof(d) != TYPE_DICTIONARY:
		return false
	var v := int(d.get("version", -1))
	var sp: Variant = d.get("spawn", null)
	return v >= 1 and v <= GameConfig.SAVE_VERSION and typeof(d.get("cash")) == TYPE_FLOAT \
		and typeof(d.get("fund")) == TYPE_FLOAT and typeof(sp) == TYPE_ARRAY and (sp as Array).size() == 3


func _refresh_save_state() -> void:
	_continue.disabled = not has_valid_save()


func _build_settings() -> void:
	var p := _new_page("settings")
	UiKit.label(p, "Settings", "h2")
	UiKit.spacer(p, UiKit.SP_S)
	UiKit.label(p, "UI SCALE", "kicker")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	p.add_child(row)
	var cur := UiKit.load_scale()
	for s in UiKit.SCALES:
		var b := UiKit.button(row, UiKit.scale_label(s), func() -> void: _set_scale(s))
		b.toggle_mode = true
		b.button_pressed = is_equal_approx(s, cur)
		_scale_btns.append(b)
	_retro_btn = UiKit.button(p, "", _toggle_retro)
	RetroLook.load_setting()
	_update_retro_text()
	var note := UiKit.label(p, "Audio, controls and accessibility options are coming soon.", "dim")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.button(p, "Back", func() -> void: _show_page("home")).name = "Back"


func _set_scale(s: float) -> void:
	UiKit.save_scale(s)
	UiKit.apply_scale(get_window(), s)
	for i in _scale_btns.size():
		_scale_btns[i].button_pressed = is_equal_approx(UiKit.SCALES[i], s)


func _toggle_retro() -> void:
	RetroLook.set_enabled(get_tree(), not RetroLook.enabled)
	_update_retro_text()


func _update_retro_text() -> void:
	_retro_btn.text = "Retro PS2 look:  %s" % ("on" if RetroLook.enabled else "off")


func _build_credits() -> void:
	var p := _new_page("credits")
	UiKit.label(p, "Credits", "h2")
	UiKit.spacer(p, UiKit.SP_S)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(520, 215)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.focus_mode = Control.FOCUS_NONE
	p.add_child(sc)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 3)
	sc.add_child(inner)
	for blk in CreditsData.blocks():
		UiKit.label(inner, blk[0], "kicker")
		var body := UiKit.label(inner, blk[1], "body")
		body.add_theme_font_size_override("font_size", 14)
		body.add_theme_color_override("font_color", UiKit.STEEL_200)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size.x = 500
		UiKit.spacer(inner, UiKit.SP_S)
	var back := UiKit.button(p, "Back", func() -> void: _show_page("home"))
	back.name = "Back"


func _build_modal() -> void:
	_modal = Control.new()
	_modal.visible = false
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(UiKit.BANDANA, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 480
	var sb := UiKit.panel_box(UiKit.STEEL_800, UiKit.GOLD)
	panel.add_theme_stylebox_override("panel", sb)
	cc.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	UiKit.label(v, "Start a new game?", "h2")
	var msg := UiKit.label(v, "You have saved progress. Starting a new game replaces it the next time you save.", "body")
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.spacer(v, UiKit.SP_S)
	_modal_no = UiKit.button(v, "Cancel", _close_modal)
	_modal_no.name = "Cancel"
	_modal_yes = UiKit.button(v, "Start new game", _start_new)
	_modal_yes.name = "Confirm"


# --- navigation ------------------------------------------------------------------
func _show_page(id: String, animate := true) -> void:
	page = id
	for k in _pages:
		(_pages[k] as Control).visible = (k == id)
	if id == "home":
		_refresh_save_state()
	var p: Control = _pages[id]
	if animate:
		if _fade and _fade.is_valid():
			_fade.kill()
		p.modulate.a = 0.0
		_fade = create_tween()
		_fade.tween_property(p, "modulate:a", 1.0, 0.14)
	else:
		p.modulate.a = 1.0
	_focus_page.call_deferred()


func _focus_page() -> void:
	if _modal.visible:
		return
	var p: Control = _pages[page]
	if page == "home":
		for b in [_continue, _new_btn]:
			if not (b as Button).disabled:
				(b as Button).grab_focus()
				return
	UiKit.focus_first(p)


func _back() -> bool:
	if _modal.visible:
		_close_modal()
		return true
	if page != "home":
		_show_page("home")
		return true
	return false


func _input(event: InputEvent) -> void:
	if not is_inside_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		if _back():
			UiKit.sfx(self, "back")
			get_viewport().set_input_as_handled()
		return
	UiKit.wrap_focus(_modal if _modal.visible else _pages[page], event, get_viewport())


func _process(_d: float) -> void:
	UiKit.keep_focus(_modal if _modal.visible else _pages[page], get_viewport())


func _new_pressed() -> void:
	if has_valid_save():
		_modal.visible = true
		_modal.modulate.a = 0.0
		create_tween().tween_property(_modal, "modulate:a", 1.0, 0.1)
		_modal_no.grab_focus()   # default to the safe choice
	else:
		_start_new()


func _close_modal() -> void:
	_modal.visible = false
	_new_btn.grab_focus()


func _settings_pressed() -> void:
	if settings_scene != "" and ResourceLoader.exists(settings_scene):
		get_tree().change_scene_to_file(settings_scene)
	else:
		_show_page("settings")


func _multiplayer() -> void:
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _start_new() -> void:
	GameConfig.start_mode = "new"
	get_tree().change_scene_to_file("res://scenes/loading.tscn")


func _continue_game() -> void:
	if _continue.disabled:
		return
	GameConfig.start_mode = "continue"
	get_tree().change_scene_to_file("res://scenes/loading.tscn")
