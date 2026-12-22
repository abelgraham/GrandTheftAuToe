extends CanvasLayer
## Small generic conversation box: a speaker, a line of text and up to four choice buttons.
## open(speaker, text, options) shows it; `chosen(index)` fires when a button is pressed, and
## `closed` when the box is dismissed (Esc or Leave). Pure view: callers own the conversation.

signal chosen(index: int)
signal closed

var take_mouse := true   # false: keys only, the camera keeps the mouse (street chatter)

var _panel: PanelContainer
var _speaker: Label
var _text: Label
var _options: VBoxContainer
var _buttons: Array[Button] = []
var _speech := AudioStreamPlayer.new()


func _ready() -> void:
	_speech.bus = &"Voice"
	add_child(_speech)
	layer = 30
	visible = false
	_panel = PanelContainer.new()
	_panel.theme = UiKit.theme()
	var sb := UiKit.flat(Color(UiKit.STEEL_900, 0.94), Color(0, 0, 0, 0.7), 1, 16)
	sb.border_width_left = 4
	sb.border_color = UiKit.GOLD
	sb.content_margin_left = 22
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -UiKit.safe_margins(Vector2(1280, 720)).y - 8
	var vw := 1280.0
	if get_viewport() != null:
		vw = get_viewport().get_visible_rect().size.x
	var width := clampf(vw * 0.5, 560.0, 760.0)
	_panel.custom_minimum_size = Vector2(width, 0)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	_speaker = Label.new()
	UiKit.style_label(_speaker, "kicker")
	_speaker.add_theme_font_size_override("font_size", 16)
	box.add_child(_speaker)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 21)
	_text.add_theme_color_override("font_color", UiKit.SNOW)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(width - 50.0, 0)
	box.add_child(_text)
	UiKit.rule(box, 48)
	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 4)
	box.add_child(_options)


func open(speaker: String, text: String, options: Array) -> void:
	_speech.stop()
	_speech.stream = MissionData.voice_for(speaker, text)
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
		b.custom_minimum_size = Vector2(0, 38)
		b.add_theme_font_size_override("font_size", 18)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var idx := i
		b.pressed.connect(func() -> void: chosen.emit(idx))
		_options.add_child(b)
		_buttons.append(b)
	visible = true
	if take_mouse:
		add_to_group("dialogue_open")   # the input keeper must not grab the mouse back from these choices
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_menu() -> void:
	_speech.stop()
	if not visible:
		return
	visible = false
	remove_from_group("dialogue_open")
	if take_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func option_count() -> int:
	return _buttons.size()


func press(index: int) -> void:
	if index >= 0 and index < _buttons.size():
		_buttons[index].pressed.emit()
