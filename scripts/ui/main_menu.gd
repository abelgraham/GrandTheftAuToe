extends Control
## Title screen. Shows Aaron & Oz (procedural low-poly) over a snowy backdrop.
const UI := preload("res://scripts/online/ui_theme.gd")

var _home: VBoxContainer
var _story: VBoxContainer

var _spin: Node3D
var _controls: Label
var _continue: Button
var _title: Label
var _stage: Control   # 1280x720 design layout, centred: the window may be any aspect ratio (stretch aspect "expand")


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_backdrop()
	_build_models()
	_build_ui()


func _center_stage() -> void:
	if _stage:
		_stage.position = ((size - _stage.size) * 0.5).round()


func _build_backdrop() -> void:
	UI.backdrop(self)
	_stage = Control.new()
	_stage.size = Vector2(1280, 720)
	_stage.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_stage)
	resized.connect(_center_stage)
	_center_stage()
	var tr := UI.cover(_stage)
	tr.modulate = Color(1, 1, 1, 0.5)
	tr.position = Vector2(600, 44)
	tr.size = Vector2(650, 632)


func _build_models() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.size = Vector2i(560, 520)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.position = Vector2(640, 120)
	svc.size = Vector2(560, 520)
	svc.add_child(vp)
	_stage.add_child(svc)
	var root := Node3D.new()
	vp.add_child(root)
	_spin = Node3D.new()
	root.add_child(_spin)
	var aaron := CharacterBuilder.build_aaron()
	aaron.position = Vector3(-0.6, 0, 0)
	_spin.add_child(aaron)
	var oz := CharacterBuilder.build_oz()
	oz.position = Vector3(0.7, 0, 0.2)
	oz.scale = Vector3.ONE * 1.5
	_spin.add_child(oz)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.1, 3.6)
	root.add_child(cam)
	cam.look_at(Vector3(0, 0.95, 0))
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-30, 30, 0)
	l.light_color = Color(0.85, 0.9, 1.0)
	root.add_child(l)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.75)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)


func _build_ui() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(64, 52)
	box.custom_minimum_size = Vector2(510, 0)
	box.add_theme_constant_override("separation", 10)
	_stage.add_child(box)
	var parts := GameConfig.TITLE.split(":", false, 1)
	UI.label(box, "WELCOME TO MINNESOTA  /  ST. CLOUD EDITION", 13, UI.ICE)
	_title = UI.label(box, parts[0].strip_edges().to_upper() if parts.size() > 1 else GameConfig.TITLE, 78, UI.GOLD)
	if parts.size() > 1:
		var t2 := UI.label(box, parts[1].strip_edges().to_upper(), 46, Color("#eaf6ff"))
		t2.add_theme_color_override("font_outline_color", Color("#0a3b66"))
	UI.label(box, "Cold nights. Hot takes. Zero chill.", 18, UI.GOLD)
	var s := Label.new()
	s.text = GameConfig.SUBTITLE
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.add_theme_font_size_override("font_size", 14)
	s.add_theme_color_override("font_color", Color("#a9c8da"))
	box.add_child(s)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	_home = VBoxContainer.new()
	_home.add_theme_constant_override("separation", 10)
	box.add_child(_home)
	UI.button(_home, "Story Mode", _show_story, true)
	UI.button(_home, "Multiplayer", _multiplayer)
	UI.button(_home, "Controls", func() -> void: _controls.visible = not _controls.visible)
	UI.button(_home, "Quit", func() -> void: get_tree().quit())
	_story = VBoxContainer.new()
	_story.add_theme_constant_override("separation", 10)
	box.add_child(_story)
	UI.label(_story, "STORY MODE    /    OFFLINE", 16, UI.GOLD)
	UI.button(_story, "New Game", _new_game, true)
	_continue = UI.button(_story, "Continue", _continue_game)
	_continue.disabled = not SaveManager.has_save()
	UI.button(_story, "Back", _show_home)
	_story.hide()
	_controls = UI.label(_stage, GameConfig.CONTROLS_TEXT, 14, Color("#eaf4fb"))
	_controls.position = Vector2(614, 440)
	_controls.custom_minimum_size.x = 620
	_controls.size = Vector2(620, 0)
	_controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pad := UI.style(Color(0.03, 0.08, 0.13, 0.94), 14)
	pad.set_border_width_all(2)
	pad.border_color = UI.GOLD
	_controls.add_theme_stylebox_override("normal", pad)
	_controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_controls.hide()
	UI.finish(self)


func _show_home() -> void:
	_controls.hide()
	_story.hide()
	_home.show()


func _show_story() -> void:
	_controls.hide()
	_home.hide()
	_story.show()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_show_home()


func _multiplayer() -> void:
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _new_game() -> void:
	GameConfig.start_mode = "new"
	get_tree().change_scene_to_file("res://scenes/loading.tscn")


func _continue_game() -> void:
	GameConfig.start_mode = "continue"
	get_tree().change_scene_to_file("res://scenes/loading.tscn")


func _process(_delta: float) -> void:
	if _title:
		var g := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 900.0)
		_title.add_theme_color_override("font_outline_color", Color(0.04, 0.25 + 0.2 * g, 0.45 + 0.35 * g, 1.0))
	if _spin:
		_spin.rotation.y = PI + sin(Time.get_ticks_msec() / 1500.0) * 0.5
