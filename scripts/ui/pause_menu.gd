class_name PauseMenu
extends CanvasLayer
## Pause overlay: resume, restart from checkpoint, unstick the car, controls, quit.

signal resume_requested
signal checkpoint_requested
signal unstick_requested
signal quit_requested

var _root: Control
var _main: VBoxContainer
var _art: Control
var _settings: SettingsScreen
var _settings_btn: Button
var _resume: Button
var _radio_btn: Button
var _radio_freq: Label
var _radio_vol: HSlider


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP   # nothing under the pause menu receives clicks
	add_child(_root)
	# Cover art (cropped, faces in frame) behind a dark scrim; menu column on the left inside the safe area.
	_art = preload("res://scripts/ui/title_art.gd").new()
	_root.add_child(_art)
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(UiKit.BANDANA, 0.55)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mc := MarginContainer.new()
	_root.add_child(mc)
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UiKit.bind_safe_margins(mc, _root)
	_main = VBoxContainer.new()
	_main.custom_minimum_size.x = 460
	_main.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_main.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_main.add_theme_constant_override("separation", UiKit.SP_S)
	mc.add_child(_main)
	UiKit.label(_main, "Game paused", "kicker")
	var title := UiKit.label(_main, "PAUSED", "display")
	title.add_theme_font_size_override("font_size", 64)
	UiKit.rule(_main, 96)
	UiKit.spacer(_main, UiKit.SP_S)
	_resume = UiKit.button(_main, "Resume", func() -> void: resume_requested.emit())
	UiKit.button(_main, "Restart from checkpoint", func() -> void: checkpoint_requested.emit())
	UiKit.button(_main, "Unstick Corey's Buick (return to street)", func() -> void: unstick_requested.emit())
	_radio_row(_main)
	_settings_btn = UiKit.button(_main, "Settings", func() -> void: _open_settings(0))
	UiKit.button(_main, "Controls", func() -> void: _open_settings(5))
	UiKit.button(_main, "Save and quit to title", func() -> void: quit_requested.emit())
	_settings = SettingsScreen.new()
	_root.add_child(_settings)
	_settings.closed.connect(_on_settings_closed)
	visibility_changed.connect(_on_visibility)
	RetroLook.load_setting()


func _open_settings(tab: int) -> void:
	_main.hide()
	_art.hide()
	_settings.open(tab)


func _on_settings_closed() -> void:
	_main.show()
	_art.show()
	if visible:
		_settings_btn.grab_focus.call_deferred()


func _on_visibility() -> void:
	if visible:
		_main.show()
		_art.show()
		_resume.grab_focus.call_deferred()
	else:
		if _settings.visible:
			_settings.close()   # flushes pending settings; browser pointer-lock release can close the menu from outside
		get_viewport().gui_release_focus()   # nothing keeps keyboard focus (Space/Enter) once gameplay resumes


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _settings.visible:
		return
	# Menu input must not leak into gameplay: swallow everything except the pause key, which Game handles.
	if event.is_action_pressed("pause"):
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _radio() -> RadioPlayer:
	return get_tree().get_first_node_in_group("radio") as RadioPlayer if is_inside_tree() else null


## Radio controls: on/off, tuning and volume for WHMH-FM Rockin' 101.
func _radio_row(parent: Node) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.SP_S)
	parent.add_child(row)
	_radio_btn = Button.new()
	_radio_btn.custom_minimum_size = Vector2(86, 36)
	_radio_btn.pressed.connect(func() -> void:
		if _radio():
			_radio().toggle())
	row.add_child(_radio_btn)
	var down := Button.new()
	down.text = "<"
	down.pressed.connect(func() -> void:
		if _radio():
			_radio().tune_step(-1))
	row.add_child(down)
	_radio_freq = Label.new()
	_radio_freq.custom_minimum_size = Vector2(110, 0)
	_radio_freq.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio_freq.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_radio_freq)
	var up := Button.new()
	up.text = ">"
	up.pressed.connect(func() -> void:
		if _radio():
			_radio().tune_step(1))
	row.add_child(up)
	_radio_vol = HSlider.new()
	_radio_vol.min_value = 0.0
	_radio_vol.max_value = 1.0
	_radio_vol.step = 0.05
	_radio_vol.value = 0.7
	_radio_vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_radio_vol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_radio_vol.value_changed.connect(func(v: float) -> void:
		if _radio():
			_radio().set_volume(v))
	row.add_child(_radio_vol)
	_refresh_radio()


func _process(_d: float) -> void:
	if visible:
		_refresh_radio()


func _refresh_radio() -> void:
	var r := _radio()
	_radio_btn.get_parent().visible = r != null
	_radio_btn.text = "Radio " + ("ON" if r != null and r.enabled else "OFF")
	_radio_btn.disabled = r == null
	_radio_freq.text = "%s %.1f" % [GameConfig.STATION_BRAND if r == null or r.is_on_station() else "Static", r.frequency if r else RadioPlayer.STATION_FREQ]
	if r != null and not _radio_vol.has_focus():
		_radio_vol.set_value_no_signal(r.volume)
