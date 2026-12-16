class_name PauseMenu
extends CanvasLayer
## Pause overlay: resume, restart from checkpoint, unstick the car, controls, quit.

signal resume_requested
signal checkpoint_requested
signal unstick_requested
signal quit_requested

var _controls: Label
var _radio_btn: Button
var _radio_freq: Label
var _radio_vol: HSlider


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.06, 0.12, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-200, -180)
	box.custom_minimum_size = Vector2(400, 0)
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_button(box, "Resume", func() -> void: resume_requested.emit())
	_button(box, "Restart from checkpoint", func() -> void: checkpoint_requested.emit())
	_button(box, "Unstick Gary's Buick (return to street)", func() -> void: unstick_requested.emit())
	_radio_row(box)
	_button(box, "Show / hide controls", func() -> void: _controls.visible = not _controls.visible)
	_button(box, "Save and quit to title", func() -> void: quit_requested.emit())
	_controls = Label.new()
	_controls.text = GameConfig.CONTROLS_TEXT
	_controls.visible = false
	_controls.add_theme_font_size_override("font_size", 15)
	box.add_child(_controls)


func _radio() -> RadioPlayer:
	return get_tree().get_first_node_in_group("radio") as RadioPlayer if is_inside_tree() else null


## Radio controls: on/off, tuning and volume for WHMH-FM Rockin' 101.
func _radio_row(parent: Node) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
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


func _button(parent: Node, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(cb)
	parent.add_child(b)
