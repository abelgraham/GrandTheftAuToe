class_name Hud
extends CanvasLayer
## Story HUD. Layout: top-left money + conditions, top-centre objective, top-right wanted (overlay),
## centre interaction prompt, bottom-centre subtitles, bottom-left weapon/radio and bottom-right
## minimap/vehicle (overlay). All text blocks live in containers inside a 5% safe-area margin.
## Hierarchy: urgent (arrest, witnessed crime, new objective) is large, bright and gold/red edged;
## ordinary hints are small, grey and fade quickly; secondary readouts fade when idle.

const K = preload("res://scripts/ui/ui_kit.gd")
const OBJ_DIM_AFTER := 9.0   # seconds a new objective stays at full brightness
const SPEAKERS := {
	"Johnny": Color("#aab5c0"), "Aaron": Color("#f3cb63"), "Doris": Color("#e3b3c6"),
	"Oz": Color("#d9b98a"), "Cheeto": Color("#cfd8a8"), "Clerk": Color("#aab5c0"),
}

var player: Player
var overlay: HudOverlay

var _safe: MarginContainer
var _root: Control
var _cash: Label
var _ticks: VBoxContainer
var _fund_box: VBoxContainer
var _fund_bar: ProgressBar
var _fund_lbl: Label
var _chips: HBoxContainer
var _obj_plate: PanelContainer
var _obj_kicker: Label
var _obj: Label
var _hint_plate: PanelContainer
var _sub_plate: PanelContainer
var _sub_speaker: Label
var _sub: RichTextLabel
var _prompt_box: VBoxContainer
var _prompt_row: HBoxContainer
var _cap: PanelContainer
var _cap_lbl: Label
var _verb: Label
var _prompt: Label            # the prompt string as the player reports it (tests read .text); never shown itself
var _hold: ProgressBar
var _banner_box: VBoxContainer
var _banner: Label
var _banner_sub: Label
var _hint: Label
var _fade: ColorRect
var _sub_t := 0.0
var _banner_t := 0.0
var _hint_t := 0.0
var _hint_urgent := false
var _obj_t := 99.0
var _fund_t := 99.0
var _last_cash := -1
var _prompt_sig := ""
var _oz_samples := PackedByteArray()
var _voice := AudioStreamPlayer.new()
var _blip: AudioStreamPlayer


func _ready() -> void:
	layer = 5
	overlay = HudOverlay.new()
	add_child(overlay)
	_safe = MarginContainer.new()
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe.theme = K.theme()
	add_child(_safe)
	K.bind_safe_margins(_safe, _safe)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe.add_child(_root)
	_build_money()
	_build_objective()
	_build_prompt()
	_build_banner()
	_build_subtitle()
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_blip = AudioStreamPlayer.new()
	_blip.stream = AudioGen.blip()
	_blip.volume_db = -14.0
	add_child(_blip)
	GameSettings.ensure_buses()
	_voice.bus = &"Voice"
	add_child(_voice)
	_safe.resized.connect(_fit_widths)
	Economy.changed.connect(_refresh_money)
	Missions.objective_changed.connect(_on_objective)
	Missions.subtitle.connect(show_subtitle)
	Missions.banner.connect(show_banner)
	Wanted.crime_result.connect(_on_crime_result)
	_refresh_money()
	_fit_widths.call_deferred()


# ------------------------------------------------------------------ construction
func _lbl(parent: Node, size_px: int, col: Color, bold := false) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	if bold:
		l.add_theme_font_override("font", K.bold_font())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _plate(parent: Node, accent: Color, bg_a := 0.78, pad := 10) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := K.flat(Color(K.STEEL_900, bg_a), Color(0, 0, 0, 0), 0, pad)
	sb.border_width_left = 3
	sb.border_color = accent
	sb.content_margin_left = pad + 4
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	return pc


func _set_plate_accent(pc: PanelContainer, accent: Color) -> void:
	(pc.get_theme_stylebox("panel") as StyleBoxFlat).border_color = accent


func _build_money() -> void:
	var tl := VBoxContainer.new()
	tl.add_theme_constant_override("separation", 4)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(tl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(row)
	_cash = _lbl(row, 32, K.SNOW)
	_cash.add_theme_font_override("font", K.display_font())
	_ticks = VBoxContainer.new()
	_ticks.add_theme_constant_override("separation", 0)
	_ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_ticks)
	_fund_box = VBoxContainer.new()
	_fund_box.add_theme_constant_override("separation", 3)
	_fund_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(_fund_box)
	_fund_lbl = _lbl(_fund_box, 16, K.SNOW, true)
	_fund_lbl.add_theme_constant_override("outline_size", 5)   # it sits over sky and snow with no plate
	_fund_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_fund_bar = ProgressBar.new()
	_fund_bar.custom_minimum_size = Vector2(230, 6)
	_fund_bar.show_percentage = false
	_fund_bar.max_value = 1.0
	_fund_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fund_box.add_child(_fund_bar)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 6)
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(_chips)


func _build_objective() -> void:
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.add_child(top)
	_obj_plate = _plate(top, K.GOLD)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	_obj_plate.add_child(v)
	_obj_kicker = _lbl(v, 12, K.GOLD, true)
	_obj_kicker.text = "OBJECTIVE"
	_obj = _lbl(v, 19, K.SNOW)
	_obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj_plate.visible = false
	_hint_plate = _plate(top, K.STEEL_300, 0.7, 7)
	_hint = _lbl(_hint_plate, 15, K.STEEL_200)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_plate.visible = false


func _build_prompt() -> void:
	_prompt = Label.new()   # data holder only: not in the tree
	_prompt_box = VBoxContainer.new()
	_prompt_box.add_theme_constant_override("separation", 6)
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_box.set_anchors_preset(Control.PRESET_CENTER)
	_prompt_box.anchor_top = 0.63
	_prompt_box.anchor_bottom = 0.63
	_prompt_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_root.add_child(_prompt_box)
	var plate := _plate(_prompt_box, K.GOLD, 0.8, 8)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prompt_row = HBoxContainer.new()
	_prompt_row.add_theme_constant_override("separation", 12)
	plate.add_child(_prompt_row)
	_cap = PanelContainer.new()
	_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_row.add_child(_cap)
	_cap_lbl = _lbl(_cap, 18, K.BANDANA, true)
	_cap_lbl.add_theme_constant_override("outline_size", 0)
	_cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_verb = _lbl(_prompt_row, 22, K.SNOW)
	_verb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hold = ProgressBar.new()
	_hold.custom_minimum_size = Vector2(0, 5)
	_hold.show_percentage = false
	_hold.max_value = 1.0
	_hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_box.add_child(_hold)
	_hold.visible = false
	_prompt_box.modulate.a = 0.0
	_prompt_box.set_meta("plate", plate)


func _build_banner() -> void:
	_banner_box = VBoxContainer.new()
	_banner_box.add_theme_constant_override("separation", 6)
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.set_anchors_preset(Control.PRESET_CENTER)
	_banner_box.anchor_top = 0.33
	_banner_box.anchor_bottom = 0.33
	_banner_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.add_child(_banner_box)
	_banner = _lbl(_banner_box, 52, K.GOLD_HI)
	_banner.add_theme_font_override("font", K.display_font())
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var rule := K.rule(_banner_box, 120, K.GOLD)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_banner_sub = _lbl(_banner_box, 22, K.SNOW)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_box.visible = false


func _build_subtitle() -> void:
	_sub_plate = _plate(_root, K.STEEL_200, 0.84, 12)
	_sub_plate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sub_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	_sub_plate.add_child(v)
	_sub_speaker = _lbl(v, 15, K.GOLD_HI, true)
	_sub_speaker.uppercase = true
	_sub = RichTextLabel.new()
	_sub.bbcode_enabled = true
	_sub.fit_content = true
	_sub.scroll_active = false
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.add_theme_font_size_override("normal_font_size", 23)
	_sub.add_theme_font_size_override("bold_font_size", 23)
	_sub.add_theme_color_override("default_color", K.SNOW)
	_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_sub.add_theme_constant_override("outline_size", 3)
	_sub.add_theme_constant_override("line_separation", 3)
	v.add_child(_sub)
	_sub_plate.visible = false


## Widths follow the viewport so wrapped text keeps a readable measure at 16:9, 21:9 and below.
func _fit_widths() -> void:
	var w := _safe.get_viewport().get_visible_rect().size
	_obj.custom_minimum_size.x = clampf(w.x * 0.32, 260.0, 520.0)
	_hint.custom_minimum_size.x = clampf(w.x * 0.32, 260.0, 520.0)
	_sub.custom_minimum_size.x = clampf(minf(w.x * 0.5, 720.0), 300.0, 720.0)
	_sub_plate.offset_bottom = -78.0 * clampf(w.y / 720.0, 1.0, 1.5)   # sits above the bottom-left / vehicle plates
	_banner.custom_minimum_size.x = clampf(w.x * 0.5, 320.0, 720.0)
	_banner_sub.custom_minimum_size.x = clampf(w.x * 0.5, 320.0, 720.0)


func bind(p: Player, rig: CameraRig, oz: DogCompanion) -> void:
	player = p
	overlay.player = p
	overlay.cam_rig = rig
	overlay.oz = oz
	p.prompt_changed.connect(func(t: String) -> void: _prompt.text = t)
	p.hint.connect(show_hint)


func _input(event: InputEvent) -> void:
	if InputGlyphs.note_event(event):
		_prompt_sig = ""   # re-render the key cap for the new device


# ------------------------------------------------------------------ money
func _refresh_money() -> void:
	var cash := Economy.cash
	_cash.text = "$%d" % cash
	if _last_cash >= 0 and cash != _last_cash:
		_spawn_tick(cash - _last_cash)
		_fund_t = 0.0
	_last_cash = cash
	_fund_lbl.text = "STEEL TOE MORNING SHOW  $%d / $%d" % [Economy.show_earned, GameConfig.SHOW_GOAL]
	if absf(Economy.show_ratio() - _fund_bar.value) > 0.0001:
		_fund_t = 0.0
	_fund_bar.value = Economy.show_ratio()


func _spawn_tick(delta: int) -> void:
	var gain := delta > 0
	var col := Color("#9bd8a8") if gain else K.DANGER
	var l := _lbl(_ticks, 20, col, true)
	l.text = ("+$%d" if gain else "-$%d") % absi(delta)
	while _ticks.get_child_count() > 3:
		var old := _ticks.get_child(0)
		_ticks.remove_child(old)
		old.queue_free()
	var flash := create_tween()
	_cash.add_theme_color_override("font_color", K.GOLD_HI if gain else K.DANGER)
	flash.tween_method(func(t: float) -> void: _cash.add_theme_color_override("font_color", (K.GOLD_HI if gain else K.DANGER).lerp(K.SNOW, t)), 0.0, 1.0, 0.9)
	var tw := l.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func _update_conditions() -> void:
	var want: Array[String] = []
	if player != null:
		if player.drunk > 0.05:
			want.append("DRUNK %d%%" % roundi(player.drunk * 100.0))
		var tier := FoodShop.tier(SaveManager.weight)
		if tier >= 3:
			want.append("OVERSTUFFED")
		elif tier == 2:
			want.append("STUFFED")
	var sig := "|".join(want)
	if sig == str(_chips.get_meta("sig", "")):
		return
	_chips.set_meta("sig", sig)
	for c in _chips.get_children():
		_chips.remove_child(c)
		c.queue_free()
	for t in want:
		var pc := PanelContainer.new()
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_theme_stylebox_override("panel", K.flat(Color(K.STEEL_900, 0.8), K.STEEL_500, 1, 5))
		var l := _lbl(pc, 12, K.STEEL_200, true)
		l.text = t
		_chips.add_child(pc)


# ------------------------------------------------------------------ objective
func _on_objective(t: String) -> void:
	if t == "":
		_obj.text = ""
		_obj_plate.visible = false
		return
	var fresh := _obj.text != t
	_obj.text = t
	_obj_plate.visible = true
	if fresh:
		_obj_t = 0.0
		_obj_kicker.text = "NEW OBJECTIVE"
		_obj_plate.modulate = Color(1.7, 1.55, 1.2)
		create_tween().tween_property(_obj_plate, "modulate", Color.WHITE, 0.7)


# ------------------------------------------------------------------ subtitles / banner / hints
func show_subtitle(speaker: String, text: String, dur: float) -> void:
	var col: Color = SPEAKERS.get(speaker, K.STEEL_200)
	_sub_speaker.text = speaker
	_sub_speaker.add_theme_color_override("font_color", col)
	_set_plate_accent(_sub_plate, col)
	_sub.text = text.replace("[", "[lb]")
	_sub_plate.visible = true
	_sub_t = dur
	_voice.stop()
	_animate_speech(0.0)  # Close the mouth if another line interrupts Oz.
	var spatial := VoiceBank.is_spatial(speaker, text)  # a 3D player is already saying it
	_voice.stream = null if spatial else MissionData.voice_for(speaker, text)
	if _voice.stream and _voice.stream.has_meta("dialogue_id"):
		_sub_t = _voice.stream.get_length() + 0.15
	_oz_samples = PackedByteArray()
	if speaker == "Oz" and _voice.stream is AudioStreamWAV:
		_oz_samples = (_voice.stream as AudioStreamWAV).data
	if _voice.stream:
		_voice.play()
	elif not spatial:
		_blip.play()


func show_banner(title: String, sub: String) -> void:
	_banner.text = title
	_banner_sub.text = sub
	_banner_sub.visible = sub != ""
	_banner_box.visible = true
	_banner_t = 3.5


## `urgent` hints are large and edged in red (arrest, witnessed crime); ordinary ones are small and grey.
func show_hint(text: String, urgent := false) -> void:
	_hint.text = text
	_hint_urgent = urgent
	_hint_t = maxf(5.0 if urgent else 3.0, text.length() * 0.055)   # long lines stay long enough to read
	_hint.add_theme_font_size_override("font_size", 19 if urgent else 15)
	_hint.add_theme_color_override("font_color", K.SNOW if urgent else K.STEEL_200)
	_set_plate_accent(_hint_plate, K.WANTED_RED if urgent else K.STEEL_300)
	_hint_plate.visible = text != ""
	_hint_plate.modulate.a = 1.0


func fade_to(alpha: float, time: float) -> void:
	create_tween().tween_property(_fade, "color:a", alpha, time)


func _on_crime_result(kind: String, witnessed: bool, who: String) -> void:
	var label: String = GameConfig.CRIMES.get(kind, {}).get("label", kind)
	if witnessed:
		show_hint("%s seen by %s - the cops are being called!" % [label, who], true)
	else:
		show_hint("%s - nobody saw it. No heat." % label)


# ------------------------------------------------------------------ prompt
## Parses "[E] Enter Sedan" into key cap + verb; blocked prompts (no token) show as plain muted text.
func _refresh_prompt() -> void:
	var t := _prompt.text
	var g := InputGlyphs.glyph("interact")
	var sig := "%s|%s|%s" % [t, g["text"], g["pad"]]
	if sig == _prompt_sig:
		return
	_prompt_sig = sig
	var plate: PanelContainer = _prompt_box.get_meta("plate")
	var verb := t
	var has_cap := false
	if t.begins_with("["):
		var close := t.find("]")
		if close > 1:
			var token := t.substr(1, close - 1)
			verb = t.substr(close + 1).strip_edges()
			var act := InputGlyphs.action_for_token(token)
			var gl: Dictionary = InputGlyphs.glyph(act) if act != "" else {"text": token, "pad": false}
			_cap_lbl.text = gl["text"]
			var corner := 12 if gl["pad"] else 2
			var sb := K.flat(K.SNOW if not gl["pad"] else K.STEEL_500, K.STEEL_300 if not gl["pad"] else K.SNOW, 1, 4)
			sb.border_width_bottom = 3
			sb.set_corner_radius_all(corner)
			sb.content_margin_left = 9
			sb.content_margin_right = 9
			_cap.add_theme_stylebox_override("panel", sb)
			_cap_lbl.add_theme_color_override("font_color", K.SNOW if gl["pad"] else K.BANDANA)
			_cap.custom_minimum_size.x = 30
			has_cap = true
	_cap.visible = has_cap
	_verb.text = verb
	_verb.add_theme_color_override("font_color", K.SNOW if has_cap else K.STEEL_200)
	_set_plate_accent(plate, K.GOLD if has_cap else K.STEEL_300)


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
		_hold.custom_minimum_size.x = 160.0
	_update_conditions()
	_refresh_prompt()
	var want_prompt := _prompt.text != "" and (player == null or player.input_enabled)
	_prompt_box.modulate.a = move_toward(_prompt_box.modulate.a, 1.0 if want_prompt else 0.0, delta * 8.0)
	_prompt_box.visible = _prompt_box.modulate.a > 0.01
	# secondary readouts fade: the fund unless money just moved, the objective after it has been read
	_fund_t += delta
	_fund_box.modulate.a = move_toward(_fund_box.modulate.a, 1.0 if _fund_t < 6.0 else 0.92, delta * 2.0)
	_obj_t += delta
	if _obj_t > OBJ_DIM_AFTER and _obj_kicker.text != "OBJECTIVE":
		_obj_kicker.text = "OBJECTIVE"
	var obj_target := 1.0 if _obj_t < OBJ_DIM_AFTER else 0.85
	if Wanted.heat > 0 or Wanted.arrest_progress > 0.02:
		obj_target = minf(obj_target, 0.5)
	_obj.modulate.a = move_toward(_obj.modulate.a, obj_target, delta * 2.0)
	_obj_kicker.modulate.a = _obj.modulate.a
	_sub_t -= delta
	if _sub_t <= 0.0 and _sub_plate.visible:
		_sub.text = ""
		_sub_plate.visible = false
	_banner_t -= delta
	if _banner_t <= 0.0:
		_banner.text = ""
		_banner_sub.text = ""
		_banner_box.visible = false
	else:
		_banner_box.modulate.a = clampf(minf(_banner_t, 3.5 - _banner_t + 0.2) * 3.0, 0.0, 1.0)
	_hint_t -= delta
	if _hint_t <= 0.0:
		_hint.text = ""
		_hint_plate.visible = false
	elif _hint_t < 0.6:
		_hint_plate.modulate.a = _hint_t / 0.6
