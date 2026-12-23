extends CanvasLayer
## The Steel Toe Morning Show: a push-your-luck party game. Pick one of three stunt cards, watch it happen in the
## studio, then go ONE MORE or CUT TO COMMERCIAL to bank the pot. Greed backfires and the pot is gone. Three
## segments a show and no timers. View and rules only; AaronHome stages the stunts and owns money and saves.

signal finished(tips: int, rounds_done: int, complete: bool)
signal closed
signal staged(id: String, backfire: bool)   # a stunt starts in the studio
signal calmed                               # the studio goes back to normal

const Lines := preload("res://scripts/ui/show_lines.gd")
const Sfx := preload("res://scripts/ui/show_sfx.gd")
const MAX_TIPS := 90
const SEGMENTS := 3
const MAX_STUNTS := 5                                    # per segment
const VALUE := [4, 7, 10]                                # by card risk
const CHANCE := [0.02, 0.06, 0.14, 0.26, 0.40, 0.55]     # backfire odds for 1..6 pips
const BEST_PATH := "user://steel_toe_best.cfg"
const RED := Color(1.0, 0.3, 0.25)
const GREEN := Color(0.45, 1.0, 0.55)

var state := "closed"    # closed, intro, pick, stunt, decide, wipe, end, ask
var tips := 0            # banked
var pot := 0
var segment := 0
var stunts := 0          # in this segment
var round_no := 0        # stunts this show
var cards: Array = []    # [id, ...] on offer
var picked := ""
var backfire := false
var rigged := -1         # tests: 0 never backfires, 1 always
var listeners := 4       # heads in the crowd
var mood := 0            # -1 boo, 0, 1 cheer
var grade := ""
var rng := RandomNumberGenerator.new()

var _fresh := 0
var _calls := 0          # callers heard this session
var _quote := ""
var _stunt_t := 0.0
var _clock := 0.0
var _flash := 0.0
var _shown_pot := 0.0
var _on_choice := Callable()
var _voice := AudioStreamPlayer.new()
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_i := 0

var _root: Control
var _hud: Control        # crowd, money, segments, alerts (all drawn)
var _bottom: VBoxContainer
var _caption: Label
var _cards_row: HBoxContainer
var _buttons_box: HBoxContainer
var _ask_panel: PanelContainer
var _ask_box: VBoxContainer


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_PAUSABLE
	visible = false
	rng.randomize()
	_voice.bus = &"Voice"
	add_child(_voice)
	for i in 4:
		var a := AudioStreamPlayer.new()
		a.bus = &"SFX"
		add_child(a)
		_sfx.append(a)
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_hud)
	_root.add_child(_hud)
	_bottom = VBoxContainer.new()
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.offset_bottom = -14
	_bottom.add_theme_constant_override("separation", 8)
	_root.add_child(_bottom)
	_caption = UiKit.label(_bottom, "")
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 34)
	_caption.add_theme_color_override("font_outline_color", Color.BLACK)
	_caption.add_theme_constant_override("outline_size", 10)
	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 22)
	_bottom.add_child(_cards_row)
	_buttons_box = HBoxContainer.new()
	_buttons_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons_box.add_theme_constant_override("separation", 30)
	_bottom.add_child(_buttons_box)
	# Johnny's side quest is a conversation, so it gets a plain panel
	_ask_panel = PanelContainer.new()
	_ask_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_ask_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ask_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ask_panel.offset_bottom = -16
	_ask_panel.custom_minimum_size.x = 760
	_root.add_child(_ask_panel)
	_ask_box = VBoxContainer.new()
	_ask_panel.add_child(_ask_box)


# ------------------------------------------------------------------ flow
func open(fresh: int) -> void:
	_fresh = fresh
	tips = 0
	pot = 0
	_shown_pot = 0.0
	segment = 0
	stunts = 0
	round_no = 0
	grade = ""
	mood = 0
	listeners = 4 + 2 * fresh
	visible = true
	offset = Vector2.ZERO
	state = "intro"
	_hud.visible = true
	_bottom.visible = true
	_ask_panel.visible = false
	_say("BANK IT BEFORE DISASTER")
	_clear(_cards_row)
	_set_buttons([["play", "GO LIVE", 0], ["door", "LEAVE", 0]])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A plain question with choices, using the same keys (Johnny's side quest).
func ask(head: String, text: String, choices: Array, on_choice: Callable) -> void:
	state = "ask"
	visible = true
	_on_choice = on_choice
	_hud.visible = false
	_bottom.visible = false
	_ask_panel.visible = true
	_clear(_ask_box)
	UiKit.label(_ask_box, head, "kicker")
	var l := UiKit.label(_ask_box, text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 720
	for i in choices.size():
		var idx := i
		UiKit.button(_ask_box, "%d. %s" % [i + 1, choices[i]], func() -> void: press(idx))
	UiKit.focus_first(_ask_box)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Every button in every state, by position (mouse, keys 1-3, Enter/Space, pad).
func press(i: int) -> void:
	match state:
		"intro":
			if i == 0:
				_voice_line(Lines.OPEN)
				_deal()
			elif i == 1:
				leave()
		"pick":
			if i >= 0 and i < cards.size():
				_pick(i)
		"stunt":
			if _stunt_t > 1.0:
				finish_stunt()   # seen it: skip to the result
		"decide":
			if i == 0:
				_voice_line(Lines.MORE)
				_deal()
			elif i == 1:
				_cut()
		"wipe":
			_next_segment()
		"end":
			leave()
		"ask":
			var cb := _on_choice
			leave()
			cb.call(i)


## Three different stunts, one of each risk level.
func _deal() -> void:
	state = "pick"
	mood = 0
	cards = []
	for risk in [1, 2, 3]:
		var pool: Array = Lines.STUNTS.keys().filter(func(k: String) -> bool: return Lines.STUNTS[k][1] == risk and k != picked)
		cards.append(pool[rng.randi_range(0, pool.size() - 1)])
	calmed.emit()
	_say("PICK A STUNT")
	_set_buttons([])
	_clear(_cards_row)
	for i in 3:
		var idx := i
		var id: String = cards[i]
		_card(_cards_row, id, Lines.STUNTS[id][0], pips(id), "+$%d" % value(id), Vector2(250, 250), func() -> void: press(idx))
	UiKit.focus_first(_cards_row)


## The danger shown on a card: its own risk plus one for every stunt already in this pot.
func pips(id: String) -> int:
	return clampi(int(Lines.STUNTS[id][1]) + stunts, 1, 6)


func multiplier() -> float:
	return 1.0 + 0.4 * stunts + 0.05 * _fresh


func value(id: String) -> int:
	return roundi(VALUE[int(Lines.STUNTS[id][1]) - 1] * multiplier())


func _pick(i: int) -> void:
	picked = cards[i]
	backfire = rng.randf() < CHANCE[pips(picked) - 1] if rigged < 0 else rigged == 1
	state = "stunt"
	_stunt_t = 0.0
	_clear(_cards_row)
	_quote = ""
	if picked == "caller":
		_quote = Lines.CALLERS[(Economy.shows_done * 2 + _calls) % Lines.CALLERS.size()]
		_calls += 1
	_say(_quote if _quote != "" else Lines.STUNTS[picked][0])
	_voice_line(["Aaron", Lines.CALL[picked]])
	_play({"horn": "horn", "oz": "woof", "caller": "ring", "guitar": "guitar", "confetti": "boom", "hotdish": "tick",
		"spin": "cash", "desk": "rim"}[picked])
	staged.emit(picked, backfire)


func finish_stunt() -> void:
	if state != "stunt":
		return
	var gain := value(picked)
	stunts += 1
	round_no += 1
	if backfire:
		state = "wipe"
		mood = -1
		pot = 0
		listeners = maxi(3, listeners - 8)
		_flash = 1.0
		_play("alarm")
		_voice_line(Lines.FAIL[rng.randi_range(0, Lines.FAIL.size() - 1)])
		_say("FCC! POT LOST!")
		_set_buttons([["play", "NEXT", 0]])
		return
	pot = mini(pot + gain, MAX_TIPS - tips)
	mood = 1
	listeners = mini(48, listeners + 2 + int(Lines.STUNTS[picked][1]) * 2 + stunts)
	_play("cheer")
	_voice_line(Lines.WIN_BY.get(picked, Lines.WIN[rng.randi_range(0, Lines.WIN.size() - 1)]))
	state = "decide"
	if stunts >= MAX_STUNTS or tips + pot >= MAX_TIPS:
		_say("MAXED! CASH IT!")
		_set_buttons([["tv", "COMMERCIAL", 0]])
	else:
		_say(_quote if _quote != "" else "PUSH YOUR LUCK?")   # the caller stays up: no reading against a clock
		_set_buttons([["play", "ONE MORE", mini(1 + stunts, 6)], ["tv", "COMMERCIAL", 0]])


func _cut() -> void:
	tips = mini(tips + pot, MAX_TIPS)
	pot = 0
	_play("cash")
	_voice_line(Lines.CUT if segment < SEGMENTS - 1 else Lines.BREAK)
	_next_segment()


func _next_segment() -> void:
	segment += 1
	stunts = 0
	picked = ""
	if segment >= SEGMENTS:
		_end()
	else:
		_deal()


func _end() -> void:
	state = "end"
	calmed.emit()
	grade = "S" if tips >= 75 else ("A" if tips >= 55 else ("B" if tips >= 30 else "C"))
	mood = 1 if tips >= 30 else -1
	if tips > best_score():
		var cfg := ConfigFile.new()
		cfg.set_value("show", "best_tips", tips)
		cfg.save(BEST_PATH)
	finished.emit(tips, round_no, true)
	_voice_line(Lines.END if tips >= 55 else Lines.BREAK)
	_play("cheer" if mood > 0 else "trombone")
	_say("THAT'S THE SHOW!")
	_clear(_cards_row)
	_set_buttons([["play", "DONE", 0]])


func best_score() -> int:
	var cfg := ConfigFile.new()
	return int(cfg.get_value("show", "best_tips", 0)) if cfg.load(BEST_PATH) == OK else 0


## Leaving at any point keeps banked money, once. An unbanked pot stays on the table.
func leave() -> void:
	if state == "closed":
		return
	var done := state == "end" or state == "ask"
	state = "closed"
	pot = 0
	visible = false
	offset = Vector2.ZERO
	_voice.stop()
	for a in _sfx:
		a.stop()
	if not done:
		finished.emit(tips, round_no, false)
	closed.emit()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ widgets
func _say(text: String) -> void:
	_caption.text = text


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _set_buttons(defs: Array) -> void:   # [icon, caption, die pips]
	_clear(_buttons_box)
	for i in defs.size():
		var idx := i
		var d: Array = defs[i]
		_card(_buttons_box, d[0], d[1], d[2], "+$%d" % pot if d[0] == "tv" and pot > 0 else "", Vector2(240, 190), func() -> void: press(idx))
	UiKit.focus_first(_buttons_box)


## A big button that is mostly picture: icon, one short name, a die for the danger and the money.
func _card(parent: Node, icon: String, caption: String, die: int, money: String, size: Vector2, cb: Callable) -> void:
	var b := UiKit.button(parent, "", cb)
	b.custom_minimum_size = size
	var art := Control.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(art)
	art.draw.connect(func() -> void:
		var font := art.get_theme_default_font()
		var w := art.size.x
		var h := art.size.y
		_draw_icon(art, icon, Vector2(w * (0.5 if die == 0 else 0.4), h * 0.4), h * 0.27)
		if die > 0:
			_draw_die(art, Rect2(w - 72, 12, 60, 60), die)
		art.draw_string(font, Vector2(0, h - (46 if money != "" else 22)), caption, HORIZONTAL_ALIGNMENT_CENTER, w, 22, UiKit.SNOW)
		if money != "":
			art.draw_string(font, Vector2(0, h - 12), money, HORIZONTAL_ALIGNMENT_CENTER, w, 34, GREEN))
	b.focus_entered.connect(func() -> void: _play("tick"))


func _draw_die(c: CanvasItem, r: Rect2, n: int) -> void:
	var col := Color(0.95, 0.95, 0.9).lerp(RED, clampf((n - 1) / 4.0, 0.0, 1.0))
	c.draw_rect(r, col)
	c.draw_rect(r, Color.BLACK, false, 4.0)
	var at: Array = [[4], [0, 8], [0, 4, 8], [0, 2, 6, 8], [0, 2, 4, 6, 8], [0, 2, 3, 5, 6, 8]][n - 1]
	for k: int in at:
		c.draw_circle(r.position + r.size * Vector2(0.22 + 0.28 * (k % 3), 0.22 + 0.28 * (k / 3)), r.size.x * 0.09, Color.BLACK)


func _draw_icon(c: CanvasItem, id: String, o: Vector2, s: float) -> void:
	var gold := UiKit.GOLD_HI
	var white := UiKit.SNOW
	var p := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var poly := func(pts: Array, col: Color) -> void:
		var v := PackedVector2Array()
		for q: Array in pts:
			v.append(o + Vector2(q[0], q[1]) * s)
		c.draw_colored_polygon(v, col)
	var line := func(a: Array, b: Array, col: Color, w: float) -> void:
		c.draw_line(o + Vector2(a[0], a[1]) * s, o + Vector2(b[0], b[1]) * s, col, w * s, true)
	match id:
		"horn":
			poly.call([[-0.5, -0.2], [0.55, -0.75], [0.55, 0.45], [-0.5, 0.1]], gold)
			c.draw_rect(Rect2(p.call(-0.75, -0.2), Vector2(0.3, 1.1) * s), RED)
			for k in 3:
				c.draw_arc(p.call(0.55, -0.15), s * (0.3 + 0.2 * k), -0.8, 0.8, 12, white, s * 0.08, true)
		"oz":
			c.draw_circle(p.call(0, 0.05), s * 0.68, Color(0.82, 0.68, 0.46))
			poly.call([[-0.85, -0.65], [-0.25, -0.55], [-0.65, 0.05]], Color(0.2, 0.14, 0.1))
			poly.call([[0.85, -0.65], [0.25, -0.55], [0.65, 0.05]], Color(0.2, 0.14, 0.1))
			c.draw_circle(p.call(0, 0.3), s * 0.32, Color(0.2, 0.14, 0.1))
			for x in [-0.27, 0.27]:
				c.draw_circle(p.call(x, -0.15), s * 0.15, Color.WHITE)
				c.draw_circle(p.call(x, -0.13), s * 0.09, Color.BLACK)
			c.draw_circle(p.call(0, 0.55), s * 0.11, Color(1.0, 0.45, 0.5))
		"spin":
			c.draw_arc(p.call(-0.1, 0.3), s * 0.5, 0, TAU, 24, white, s * 0.14, true)
			line.call([-0.35, -0.5], [-0.1, 0.3], white, 0.14)
			line.call([-0.1, 0.3], [0.6, 0.3], white, 0.14)
			c.draw_circle(p.call(-0.35, -0.7), s * 0.2, gold)
			c.draw_arc(o, s * 1.0, -1.2, 1.2, 18, gold, s * 0.1, true)
			poly.call([[0.2, 0.95], [0.55, 0.75], [0.5, 1.15]], gold)
		"caller":
			c.draw_arc(p.call(0, 0.25), s * 0.75, PI * 1.1, PI * 1.9, 18, RED, s * 0.3, true)
			c.draw_circle(p.call(-0.68, 0.05), s * 0.24, RED)
			c.draw_circle(p.call(0.68, 0.05), s * 0.24, RED)
			c.draw_rect(Rect2(p.call(-0.55, 0.25), Vector2(1.1, 0.55) * s), white)
			c.draw_circle(p.call(0, 0.52), s * 0.17, Color(0.15, 0.2, 0.3))
		"desk":
			c.draw_rect(Rect2(p.call(-0.9, 0.35), Vector2(1.8, 0.2) * s), Color(0.6, 0.4, 0.22))
			line.call([-0.75, 0.5], [-0.75, 1.0], Color(0.6, 0.4, 0.22), 0.14)
			line.call([0.75, 0.5], [0.75, 1.0], Color(0.6, 0.4, 0.22), 0.14)
			c.draw_circle(p.call(0, -0.75), s * 0.22, gold)
			line.call([0, -0.55], [0, -0.1], white, 0.16)
			line.call([0, -0.1], [-0.35, 0.33], white, 0.16)
			line.call([0, -0.1], [0.35, 0.33], white, 0.16)
			line.call([0, -0.45], [-0.55, -0.85], white, 0.14)
			line.call([0, -0.45], [0.55, -0.85], white, 0.14)
		"hotdish":
			poly.call([[-0.95, 0.0], [0.95, 0.0], [0.7, 0.65], [-0.7, 0.65]], Color(0.75, 0.3, 0.25))
			for k in 8:
				c.draw_circle(p.call(-0.7 + 0.2 * k, -0.05 - 0.08 * (k % 2)), s * 0.17, Color(0.95, 0.72, 0.25))
			for x in [-0.45, 0.05, 0.55]:
				c.draw_arc(p.call(x, -0.55), s * 0.2, -1.2, 1.2, 8, white, s * 0.08, true)
		"confetti":
			poly.call([[-0.85, 0.85], [-0.45, 1.0], [0.15, 0.05], [-0.25, -0.15]], white)
			var cols := [RED, gold, GREEN, Color(0.4, 0.65, 1.0), Color(1.0, 0.5, 0.9)]
			for k in 14:
				var a := -1.75 + 0.13 * k
				var d := 0.55 + 0.35 * ((k * 3) % 3) / 2.0
				c.draw_rect(Rect2(p.call(0.0 + cos(a) * d, -0.05 + sin(a) * d), Vector2(0.16, 0.16) * s), cols[k % 5])
		"guitar":
			line.call([-0.1, 0.2], [0.8, -0.75], Color(0.6, 0.4, 0.22), 0.18)
			c.draw_circle(p.call(-0.35, 0.45), s * 0.48, RED)
			c.draw_circle(p.call(0.05, 0.05), s * 0.3, RED)
			c.draw_circle(p.call(-0.25, 0.35), s * 0.14, Color.BLACK)
			c.draw_rect(Rect2(p.call(0.68, -0.98), Vector2(0.28, 0.28) * s), white)
		"tv":
			c.draw_rect(Rect2(p.call(-0.85, -0.5), Vector2(1.7, 1.25) * s), white)
			c.draw_rect(Rect2(p.call(-0.68, -0.34), Vector2(1.36, 0.93) * s), Color(0.1, 0.3, 0.2))
			line.call([0, -0.5], [-0.4, -1.0], white, 0.08)
			line.call([0, -0.5], [0.4, -1.0], white, 0.08)
			c.draw_string(c.get_theme_default_font(), p.call(-0.5, 0.45), "$", HORIZONTAL_ALIGNMENT_CENTER, s, int(s * 0.95), gold)
		"die":
			_draw_die(c, Rect2(p.call(-0.7, -0.7), Vector2(1.4, 1.4) * s), 5)
		"door":
			c.draw_rect(Rect2(p.call(-0.5, -0.8), Vector2(1.0, 1.6) * s), Color(0.6, 0.4, 0.22))
			c.draw_circle(p.call(0.25, 0.05), s * 0.1, gold)
		"play":
			poly.call([[-0.5, -0.75], [0.8, 0.0], [-0.5, 0.75]], gold)


func _draw_hud() -> void:
	var w := _hud.size.x
	var h := _hud.size.y
	var font := _hud.get_theme_default_font()
	if _flash > 0.0:
		_hud.draw_rect(Rect2(0, 0, w, h), Color(1, 0, 0, 0.35 * _flash * (0.6 + 0.4 * sin(_clock * 18.0))))
	# the listeners: a wall of heads that grows, cheers or boos
	for i in listeners:   # two bleachers, one each side, filling from the floor up
		var k := i / 2
		var x := 40.0 + (k % 3) * 48.0 + (k / 3 % 2) * 14.0
		if i % 2 == 1:
			x = w - x
		var bob := 0.0
		if mood > 0:
			bob = absf(sin(_clock * 7.0 + i * 1.7)) * 16.0
		elif mood < 0:
			x += sin(_clock * 14.0 + i) * 3.0
		var at := Vector2(x, h - 40.0 - (k / 3) * 50.0 - bob)
		var skin := Color.from_hsv(0.07 + 0.02 * (i % 3), 0.35 + 0.1 * (i % 2), 0.95 - 0.1 * (i % 4))
		if mood < 0:
			skin = skin.lerp(RED, 0.45)
		_hud.draw_circle(at + Vector2(0, 24), 17.0, Color.from_hsv(fposmod(i * 0.173, 1.0), 0.6, 0.6))
		_hud.draw_circle(at, 19.0, skin)
		for e in [-7.0, 7.0]:
			_hud.draw_circle(at + Vector2(e, -4), 3.0, Color.BLACK)
		if mood > 0:
			_hud.draw_circle(at + Vector2(0, 7), 7.0, Color(0.25, 0.05, 0.05))
		elif mood < 0:
			_hud.draw_arc(at + Vector2(0, 13), 7.0, PI * 1.15, PI * 1.85, 8, Color.BLACK, 3.0)
		else:
			_hud.draw_line(at + Vector2(-6, 8), at + Vector2(6, 8), Color.BLACK, 3.0)
	# banked money, left; the pot, centre; segments left, right
	_outlined(font, Vector2(40, 90), "$%d" % tips, 72, UiKit.GOLD_HI)
	_draw_icon(_hud, "tv", Vector2(70, 135), 24.0)
	if state != "intro" and state != "end":
		var size := 70 + mini(pot, 40)
		var s := "$%d" % int(round(_shown_pot))
		var tw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		_outlined(font, Vector2((w - tw) * 0.5, 115), s, size, GREEN if pot > 0 else UiKit.SNOW)
		if stunts > 0 and pot > 0:
			_outlined(font, Vector2((w + tw) * 0.5 + 24, 100), "x%.1f" % multiplier(), 44, UiKit.GOLD_HI)
	for i in SEGMENTS:
		var r := Rect2(w - 240 + i * 70, 46, 56, 44)
		_hud.draw_rect(r, UiKit.GOLD_HI if i == segment else (UiKit.STEEL_700 if i < segment else UiKit.SNOW))
		_hud.draw_rect(r, Color.BLACK, false, 4.0)
		if i < segment:
			_hud.draw_line(r.position, r.end, Color.BLACK, 6.0)
	if state == "wipe":
		var o := Vector2(w * 0.5, h * 0.36)
		_hud.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -90), o + Vector2(105, 80), o + Vector2(-105, 80)]), Color(1, 0.8, 0.1))
		_outlined(font, o + Vector2(-13, 55), "!", 100, Color.BLACK)
	if state == "end":
		_outlined(font, Vector2(w * 0.5 - 80, h * 0.45), grade, 240, UiKit.GOLD_HI)
		_outlined(font, Vector2(w * 0.5 - 190, h * 0.45 + 90), "$%d / $%d" % [Economy.show_earned, GameConfig.SHOW_GOAL], 64, GREEN)


func _outlined(font: Font, at: Vector2, text: String, size: int, col: Color) -> void:
	_hud.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 12, Color.BLACK)
	_hud.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# ------------------------------------------------------------------ sound, frame, input
func _voice_line(line: Array) -> void:
	_voice.stream = MissionData.voice_for(line[0], line[1])
	if _voice.stream:
		_voice.play()


func _play(name: String) -> void:
	var a := _sfx[_sfx_i]
	_sfx_i = (_sfx_i + 1) % _sfx.size()
	a.stream = Sfx.get_stream(name)
	a.play()


## Animation only: nothing here ever takes a choice away from the player.
func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	_flash = move_toward(_flash, 0.0, delta * 0.5)
	_shown_pot = move_toward(_shown_pot, float(pot), delta * maxf(20.0, absf(pot - _shown_pot) * 4.0))
	if state == "stunt":
		_stunt_t += delta
		if _stunt_t >= (3.2 if backfire else 2.6):
			finish_stunt()
	_hud.queue_redraw()
	UiKit.keep_focus(_ask_box if state == "ask" else (_cards_row if state == "pick" else _buttons_box), get_viewport())


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel") \
			or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		leave()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if k >= KEY_1 and k <= KEY_3:
			press(k - KEY_1)
			get_viewport().set_input_as_handled()
			return
	if state == "stunt":
		if (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) \
				and event.is_pressed() and not event.is_echo():
			press(0)
		if not event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
		return
	if (event.is_action_pressed("interact") or event.is_action_pressed("move_back")) and not event.is_action("ui_accept"):
		get_viewport().set_input_as_handled()   # the E that opened the desk must not leak back into the world
