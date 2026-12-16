extends Control
## Title screen. Shows Aaron & Oz (procedural low-poly) over a snowy backdrop.
## An optional cover image at res://assets/cover.jpg is used as a backdrop if present.

var _spin: Node3D
var _controls: Label
var _continue: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_backdrop()
	_build_models()
	_build_ui()


func _build_backdrop() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.17, 0.26)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var path := "res://assets/cover.jpg"
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			var tr := TextureRect.new()
			tr.texture = ImageTexture.create_from_image(img)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.modulate = Color(1, 1, 1, 0.35)
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			add_child(tr)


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
	add_child(svc)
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
	box.position = Vector2(80, 130)
	box.custom_minimum_size = Vector2(480, 0)
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	var t := Label.new()
	t.text = GameConfig.TITLE
	t.add_theme_font_size_override("font_size", 44)
	t.add_theme_color_override("font_color", Color(1, 0.88, 0.45))
	t.add_theme_color_override("font_outline_color", Color.BLACK)
	t.add_theme_constant_override("outline_size", 10)
	box.add_child(t)
	var s := Label.new()
	s.text = GameConfig.SUBTITLE
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.add_theme_font_size_override("font_size", 14)
	box.add_child(s)
	_btn(box, "New Game", _new_game)
	_continue = _btn(box, "Continue", _continue_game)
	_continue.disabled = not SaveManager.has_save()
	_btn(box, "Controls", func() -> void: _controls.visible = not _controls.visible)
	_btn(box, "Quit", func() -> void: get_tree().quit())
	_controls = Label.new()
	_controls.text = GameConfig.CONTROLS_TEXT
	_controls.visible = false
	_controls.add_theme_font_size_override("font_size", 14)
	box.add_child(_controls)


func _btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 42)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _new_game() -> void:
	GameConfig.start_mode = "new"
	get_tree().change_scene_to_file("res://scenes/game.tscn")


func _continue_game() -> void:
	GameConfig.start_mode = "continue"
	get_tree().change_scene_to_file("res://scenes/game.tscn")


func _process(delta: float) -> void:
	if _spin:
		_spin.rotation.y = PI + sin(Time.get_ticks_msec() / 1500.0) * 0.5
