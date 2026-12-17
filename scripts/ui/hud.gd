class_name Hud
extends CanvasLayer
## Cash, fund progress, objective, subtitles, prompts, banners and fades.

var player: Player
var overlay: HudOverlay

var _cash: Label
var _fund_bar: ProgressBar
var _fund_lbl: Label
var _obj: Label
var _sub: RichTextLabel
var _prompt: Label
var _hold: ProgressBar
var _banner: Label
var _banner_sub: Label
var _hint: Label
var _fade: ColorRect
var _sub_t := 0.0
var _banner_t := 0.0
var _hint_t := 0.0
var _oz_samples := PackedByteArray()
var _voice := AudioStreamPlayer.new()
var _blip: AudioStreamPlayer


func _ready() -> void:
	layer = 5
	overlay = HudOverlay.new()
	add_child(overlay)
	var tl := VBoxContainer.new()
	tl.position = Vector2(16, 12)
	add_child(tl)
	_cash = _mk_label(tl, 28, Color(0.55, 1.0, 0.6))
	_fund_lbl = _mk_label(tl, 14, Color(1, 1, 1))
	_fund_bar = ProgressBar.new()
	_fund_bar.custom_minimum_size = Vector2(240, 14)
	_fund_bar.show_percentage = false
	_fund_bar.max_value = 1.0
	tl.add_child(_fund_bar)
	_obj = _mk_label(self, 18, Color(1, 0.95, 0.7))
	_place_label(_obj, Control.PRESET_CENTER_TOP, Rect2(-300, 14, 600, 50))
	_obj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub = RichTextLabel.new()
	_sub.bbcode_enabled = true
	_sub.fit_content = true
	_sub.scroll_active = false
	_sub.custom_minimum_size = Vector2(760, 0)
	_sub.add_theme_font_size_override("normal_font_size", 22)
	_sub.add_theme_color_override("font_outline_color", Color.BLACK)
	_sub.add_theme_constant_override("outline_size", 6)
	_sub.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sub.position = Vector2(-380, -110)
	_sub.size = Vector2(760, 60)
	add_child(_sub)
	_prompt = _mk_label(self, 22, Color(1, 1, 1))
	_place_label(_prompt, Control.PRESET_CENTER, Rect2(-250, 120, 500, 30))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hold = ProgressBar.new()
	_hold.set_anchors_preset(Control.PRESET_CENTER)
	_hold.position = Vector2(-100, 155)
	_hold.size = Vector2(200, 12)
	_hold.show_percentage = false
	_hold.max_value = 1.0
	_hold.visible = false
	add_child(_hold)
	_banner = _mk_label(self, 54, Color(1, 0.9, 0.4))
	_place_label(_banner, Control.PRESET_CENTER, Rect2(-400, -120, 800, 70))
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub = _mk_label(self, 24, Color(1, 1, 1))
	_place_label(_banner_sub, Control.PRESET_CENTER, Rect2(-400, -40, 800, 40))
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint = _mk_label(self, 18, Color(1, 0.8, 0.6))
	_place_label(_hint, Control.PRESET_CENTER, Rect2(-350, 70, 700, 30))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_blip = AudioStreamPlayer.new()
	_blip.stream = AudioGen.blip()
	_blip.volume_db = -14.0
	add_child(_blip)
	add_child(_voice)
	Economy.changed.connect(_refresh_money)
	Missions.objective_changed.connect(func(t: String) -> void: _obj.text = ("OBJECTIVE: " + t) if t != "" else "")
	Missions.subtitle.connect(show_subtitle)
	Missions.banner.connect(show_banner)
	Wanted.crime_result.connect(_on_crime_result)
	_refresh_money()


# Labels are already in the tree, so use offsets relative to their anchor.
func _place_label(label: Label, preset: Control.LayoutPreset, bounds: Rect2) -> void:
	label.set_anchors_preset(preset)
	label.offset_left = bounds.position.x
	label.offset_top = bounds.position.y
	label.offset_right = bounds.end.x
	label.offset_bottom = bounds.end.y
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _mk_label(parent: Node, size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func bind(p: Player, rig: CameraRig, oz: DogCompanion) -> void:
	player = p
	overlay.player = p
	overlay.cam_rig = rig
	overlay.oz = oz
	p.prompt_changed.connect(func(t: String) -> void: _prompt.text = t)
	p.hint.connect(show_hint)


func _refresh_money() -> void:
	_cash.text = "$%d" % Economy.cash
	_fund_lbl.text = "Johnny's chair fund: $%d / $%d" % [Economy.fund, GameConfig.FUND_GOAL]
	_fund_bar.value = Economy.fund_ratio()


func show_subtitle(speaker: String, text: String, dur: float) -> void:
	var cols := {"Johnny": "#6fd0ff", "Aaron": "#ffd75e", "Doris": "#ff9ad0", "Oz": "#d9b98a"}
	var col: String = cols.get(speaker, "#ffffff")
	_sub.text = "[center][color=%s][b]%s:[/b][/color] %s[/center]" % [col, speaker, text]
	_sub_t = dur
	_voice.stop()
	_animate_speech(0.0)  # Close the mouth if another line interrupts Oz.
	_voice.stream = MissionData.voice_for(speaker, text)
	if _voice.stream and _voice.stream.has_meta("dialogue_id"):
		_sub_t = _voice.stream.get_length() + 0.15
	_oz_samples = PackedByteArray()
	if speaker == "Oz" and _voice.stream is AudioStreamWAV:
		_oz_samples = (_voice.stream as AudioStreamWAV).data
	if _voice.stream:
		_voice.play()
	else:
		_blip.play()


func show_banner(title: String, sub: String) -> void:
	_banner.text = title
	_banner_sub.text = sub
	_banner_t = 3.5


func show_hint(text: String) -> void:
	_hint.text = text
	_hint_t = 3.0


func fade_to(alpha: float, time: float) -> void:
	create_tween().tween_property(_fade, "color:a", alpha, time)


func _on_crime_result(kind: String, witnessed: bool, who: String) -> void:
	var label: String = GameConfig.CRIMES.get(kind, {}).get("label", kind)
	if witnessed:
		show_hint("%s seen by %s - the cops are being called!" % [label, who])
	else:
		show_hint("%s - nobody saw it. No heat." % label)


# Follow the recorded speech envelope, including pauses between words.
func _animate_speech(delta: float) -> void:
	if _oz_samples.is_empty() or not is_instance_valid(overlay.oz):
		return
	var mouth: Node3D = overlay.oz.model.get_meta("parts")["mouth"]
	var peak := 0.0
	if _voice.playing:
		var start := int(_voice.get_playback_position() * (_voice.stream as AudioStreamWAV).mix_rate) * 2
		for i in range(start, mini(start + 1320, _oz_samples.size() - 1), 12):
			peak = maxf(peak, absf(_oz_samples.decode_s16(i)) / 12000.0)
	else:
		_oz_samples = PackedByteArray()
	var opening := lerpf(mouth.scale.y - 1.0, minf(peak, 1.0) * 3.0, 1.0 - exp(-22.0 * delta)) if _voice.playing else 0.0
	mouth.scale.y = 1.0 + opening
	mouth.position.y = -0.125 - opening * 0.007


func _process(delta: float) -> void:
	_animate_speech(delta)
	if player:
		_hold.visible = player.hold_progress > 0.0
		_hold.value = player.hold_progress
	_sub_t -= delta
	if _sub_t <= 0.0:
		_sub.text = ""
	_banner_t -= delta
	if _banner_t <= 0.0:
		_banner.text = ""
		_banner_sub.text = ""
	_hint_t -= delta
	if _hint_t <= 0.0:
		_hint.text = ""
