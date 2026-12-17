extends CanvasLayer
## Small generic conversation box: a speaker, a line of text and up to four choice buttons.
## open(speaker, text, options) shows it; `chosen(index)` fires when a button is pressed, and
## `closed` when the box is dismissed (Esc or Leave). Pure view: callers own the conversation.

signal chosen(index: int)
signal closed

var _panel: PanelContainer
var _speaker: Label
var _text: Label
var _options: VBoxContainer
var _buttons: Array[Button] = []
var _speech := AudioStreamPlayer.new()


func _ready() -> void:
	add_child(_speech)
	layer = 30
	visible = false
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.12, 0.96)
	sb.border_color = Color(0.55, 0.8, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -40
	_panel.custom_minimum_size = Vector2(640, 0)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	_speaker = Label.new()
	_speaker.add_theme_font_size_override("font_size", 20)
	_speaker.add_theme_color_override("font_color", Color(0.55, 0.8, 1.0))
	box.add_child(_speaker)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 17)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(600, 0)
	box.add_child(_text)
	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 6)
	box.add_child(_options)


func open(speaker: String, text: String, options: Array) -> void:
	_speech.stop()
	_speech.stream = NpcLines.for_subtitle(speaker, text)
	if _speech.stream:
		_speech.play()
	_speaker.text = speaker
	_text.text = text
	for b in _buttons:
		_options.remove_child(b)
		b.queue_free()
	_buttons.clear()
	for i in options.size():
		var b := Button.new()
		b.text = "%d. %s" % [i + 1, options[i]]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 34)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var idx := i
		b.pressed.connect(func() -> void: chosen.emit(idx))
		_options.add_child(b)
		_buttons.append(b)
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_menu() -> void:
	_speech.stop()
	if not visible:
		return
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func option_count() -> int:
	return _buttons.size()


func press(index: int) -> void:
	if index >= 0 and index < _buttons.size():
		_buttons[index].pressed.emit()
