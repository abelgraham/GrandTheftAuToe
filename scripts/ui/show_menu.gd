extends CanvasLayer
## The Steel Toe Morning Show: a live, real-time radio shift (about 75 seconds). Hit the right soundboard button
## as the marker crosses the gold, dump callers before they cost you money, pick which line to answer and decide
## whether to let Johnny cook. Pure view and rules; AaronHome owns money and saves (only the best score lives here).

signal finished(tips: int, rounds_done: int, complete: bool)
signal closed

const Lines := preload("res://scripts/ui/show_lines.gd")
const Sfx := preload("res://scripts/ui/show_sfx.gd")
const MAX_TIPS := 90
const DECK := {"beat": 12, "dump": 4, "call": 3, "johnny": 2}
const SOUNDS := [["AIRHORN", "big news", "horn"], ["RIMSHOT", "a joke", "rim"], ["CRICKETS", "a dud", "crickets"], ["TROMBONE", "tragedy", "trombone"]]
const TARGET := 0.75
const PERFECT := 0.05
const GOOD := 0.13
const BEST_PATH := "user://steel_toe_best.cfg"
const PAD_SOUNDS := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]
const PAD_LINES := [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]

static var _bags: Dictionary = {}   # draw without replacement, across shows

var state := "closed"    # closed, intro, live, end, ask
var event: Dictionary = {}   # the thing on air right now; empty between things
var tips := 0
var round_no := 0       # things resolved this show
var combo := 0
var best_combo := 0
var score := 0
var listeners := 20
var grade := ""
var rng := RandomNumberGenerator.new()

var _money := 0.0
var _queue: Array = []
var _gap := 0.0
var _shake := 0.0
var _clock := 0.0
var _shown := 20.0
var _on_choice := Callable()
var _voice := AudioStreamPlayer.new()
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_i := 0

var _root: Control
var _panel: PanelContainer
var _head: Label
var _onair: Label
var _count: Label
var _money_lbl: Label
var _combo_lbl: Label
var _speaker: Label
var _text: Label
var _track: Control
var _sub: Label
var _lines_row: HBoxContainer
var _board: HBoxContainer
var _buttons_box: VBoxContainer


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
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -16
	_panel.custom_minimum_size = Vector2(880, 0)
	_root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	box.add_child(top)
	_onair = _lbl(top, 24, Color(1.0, 0.3, 0.25))
	_count = _lbl(top, 24, UiKit.SNOW)
	_money_lbl = _lbl(top, 24, UiKit.GOLD_HI)
	_combo_lbl = _lbl(top, 24, UiKit.GOLD_HI)
	_head = UiKit.label(box, "", "kicker")
	_speaker = _lbl(box, 16, UiKit.GOLD_HI)
	_text = _lbl(box, 22, UiKit.SNOW)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(840, 62)
	_track = Control.new()
	_track.custom_minimum_size.y = 30
	_track.draw.connect(_draw_track)
	box.add_child(_track)
	_sub = _lbl(box, 17, UiKit.GOLD_HI)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size = Vector2(840, 46)
	_lines_row = HBoxContainer.new()
	box.add_child(_lines_row)
	for i in 3:
		var idx := i
		_pad_button(_lines_row, "", func() -> void: pick_line(idx))
	_board = HBoxContainer.new()
	box.add_child(_board)
	for i in 4:
		var idx := i
		_pad_button(_board, "%d  %s\n%s" % [i + 1, SOUNDS[i][0], SOUNDS[i][1]], func() -> void: hit_sound(idx))
	_pad_button(_board, "DUMP\nSpace / RB", func() -> void: dump())
	_pad_button(_board, "CUT JOHNNY\nQ / LB", func() -> void: cut())
	_buttons_box = VBoxContainer.new()
	box.add_child(_buttons_box)


func _lbl(parent: Node, size: int, col: Color) -> Label:
	var l := UiKit.label(parent, "")
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


## Live buttons never take focus, so Space and the pad face buttons can't press them by accident.
func _pad_button(parent: Node, text: String, cb: Callable) -> void:
	var b := UiKit.button(parent, text, cb)
	b.focus_mode = Control.FOCUS_NONE
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 14)
	b.custom_minimum_size.y = 52
	b.clip_text = true


func open(fresh: int) -> void:
	tips = 0
	_money = 0.0
	round_no = 0
	combo = fresh
	best_combo = combo
	score = 0
	grade = ""
	listeners = 40 + 25 * fresh
	_shown = listeners
	event = {}
	state = "intro"
	visible = true
	_set_live(false)
	for l: Label in [_onair, _count, _money_lbl, _combo_lbl]:
		l.visible = true
	_head.text = "Steel Toe Morning Show  -  live"
	_speaker.text = "Best show so far: %d" % best_score()
	_text.text = "Play the right sound as the marker hits the gold. SPACE dumps a caller before they cost you. A / S / D answers a line. Q cuts Johnny off."
	_sub.text = "Johnny: Mics are hot. Try to be a professional. One of us should." \
		+ ("\nFresh material from your errands: you start on a combo." if fresh > 0 else "")
	_set_buttons(["Go live", "Leave (Esc)"])
	_refresh_top()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A plain question with choices, using the same keys and focus rules (Johnny's side quest).
func ask(head: String, text: String, choices: Array, on_choice: Callable) -> void:
	state = "ask"
	visible = true
	event = {}
	_on_choice = on_choice
	_set_live(false)
	for l: Label in [_onair, _count, _money_lbl, _combo_lbl]:
		l.visible = false
	_head.text = head
	_speaker.text = ""
	_text.text = text
	_sub.text = ""
	_set_buttons(choices)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _set_live(on: bool) -> void:
	_track.visible = on
	_board.visible = on
	_lines_row.visible = false


func _start_live() -> void:
	state = "live"
	_set_live(true)
	_set_buttons([])
	_queue = []
	for kind: String in DECK:
		for i in DECK[kind]:
			_queue.append(kind)
	for i in range(_queue.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: String = _queue[i]
		_queue[i] = _queue[j]
		_queue[j] = tmp
	_queue.erase("beat")
	_queue.erase("beat")
	_queue.push_front("beat")   # two easy ones to warm up
	_queue.push_front("beat")
	_speaker.text = ""
	_text.text = "And we're on in three... two..."
	_sub.text = ""
	_gap = 1.2


## Next unused entry from a pool; reshuffles only when the pool runs dry.
func _draw_from(key: String, pool: Array) -> Variant:
	var bag: Array = _bags.get(key, [])
	if bag.is_empty():
		bag = range(pool.size())
	var i := rng.randi_range(0, bag.size() - 1)
	var v: int = bag[i]
	bag.remove_at(i)
	_bags[key] = bag
	return pool[v]


func _next_event() -> void:
	if _queue.is_empty():
		_end()
		return
	var next: Variant = _queue.pop_front()
	var e: Dictionary = next if next is Dictionary else {"kind": next}
	e["t"] = 0.0
	_lines_row.visible = false
	_sub.text = ""
	var speed := clampf(1.0 - round_no * 0.012, 0.75, 1.0)
	match e.kind:
		"beat":
			var cue := rng.randi_range(0, 3)
			e["cue"] = cue
			e["dur"] = 2.9 * speed
			_speaker.text = e.get("who", "ON THE MIC")
			_text.text = _draw_from("beat%d" % cue, Lines.BEATS[cue])
		"dump":
			e["bad"] = e.get("bad", rng.randf() < 0.75)
			e["dur"] = 3.2 * speed
			e["full"] = _draw_from("dump", Lines.DUMPS) if e.bad else _draw_from("decoy", Lines.DECOYS)
			_speaker.text = e.get("who", "CALLER, LIVE") + "  -  FINGER ON THE DUMP BUTTON"
			_text.text = ""
			_play("ring")
		"call":
			e["dur"] = 4.0
			var picks: Array = []
			for tier in 3:
				var pool: Array = Lines.CALLERS.filter(func(c: Array) -> bool: return c[2] == tier)
				picks.append(_draw_from("caller%d" % tier, pool))
			picks.shuffle()
			e["callers"] = picks
			_speaker.text = "THE PHONES"
			_text.text = "Lines are lit. Who do you take?"
			_sub.text = "Steady pays a little. Loose cannons pay big, or swear."
			for i in 3:
				var c: Array = picks[i]
				(_lines_row.get_child(i) as Button).text = "%s  %s  [%s]\n%s" % [["A", "S", "D"][i], c[0], ["steady", "lively", "LOOSE"][c[2]], c[1]]
			_lines_row.visible = true
			_play("ring")
		"johnny":
			e["good"] = rng.randf() < 0.5
			e["dur"] = 6.0
			e["story"] = _draw_from("jg", Lines.JOHNNY_GOOD) if e.good else _draw_from("jb", Lines.JOHNNY_BAD)
			_speaker.text = "JOHNNY HAS THE MIC  -  let him cook, or Q to cut him off"
			_text.text = e.story[0]
	event = e


## Advances the show. _process calls this; tests call it with processing off.
func tick(delta: float) -> void:
	if state != "live":
		return
	if event.is_empty():
		_gap -= delta
		if _gap <= 0.0:
			_next_event()
		return
	event.t += delta
	var p: float = event.t / event.dur
	match event.kind:
		"dump":
			var full: String = event.full
			_text.text = full.left(int(full.length() * minf(1.0, p * 1.35)))
		"johnny":
			var s: Array = event.story
			_text.text = s[0] + (" " + s[1] if p > 0.22 else "") + (" " + s[3] if p > 0.75 else "")
			if p > 0.34:
				_sub.text = s[2]
			if not event.good and p > 0.34:
				listeners = maxi(3, listeners - (1 if rng.randf() < delta * 12.0 else 0))
	if p < 1.0:
		return
	match event.kind:
		"beat":
			_resolve(-2.0 if combo > 0 else 0.0, -12, "DEAD AIR", false)
		"dump":
			if event.bad:
				_play("buzz")
				_shake = 18.0
				_resolve(-8.0 * event.get("mult", 1.0), -45, "FCC FINE", false)
			else:
				_resolve(3.0, 14, "PERFECTLY LEGAL. You let 'em finish.", true)
		"call":
			_resolve(-2.0, -20, "THEY ALL HUNG UP", false)
		"johnny":
			if event.good:
				_play("horn")
				_resolve(6.0, 45, "JOHNNY COOKED", true)
			else:
				_resolve(-4.0, -30, "HE FINISHED THE WHOLE THING", false)


func hit_sound(i: int) -> void:
	if state != "live":
		return
	_play(SOUNDS[i][2])
	if event.get("kind", "") != "beat":
		return   # just noise
	var off: float = absf(event.t / event.dur - TARGET)
	var mult: float = event.get("mult", 1.0)
	if off > GOOD:
		_resolve(0.0, -8, "TOO EARLY" if event.t / event.dur < TARGET else "TOO LATE", false)
	elif i != event.cue:
		_resolve(0.0, -6, "WRONG BUTTON  (%s)" % SOUNDS[event.cue][0], false)
	elif off <= PERFECT:
		_resolve(3.0 * mult, 24, "PERFECT!", true)
	else:
		_resolve(1.8 * mult, 12, "NICE", true)


func dump() -> void:
	if state != "live" or event.get("kind", "") != "dump":
		return
	_play("bleep")
	if event.bad:
		var left: float = 1.0 - event.t / event.dur
		_resolve((3.0 + 2.0 * left) * event.get("mult", 1.0), 26, "DUMPED!  *BLEEEP*", true)
	else:
		_resolve(-2.0, -15, "THEY WERE BEING NICE", false)


func pick_line(i: int) -> void:
	if state != "live" or event.get("kind", "") != "call" or i < 0 or i > 2:
		return
	var c: Array = event.callers[i]
	var tier: int = c[2]
	var next := {"kind": "beat", "who": c[0], "mult": [0.8, 1.4, 2.4][tier]}
	if tier == 2 and rng.randf() < 0.45:
		next = {"kind": "dump", "who": c[0], "bad": true, "mult": 2.0}
	_queue.push_front(next)
	event = {}
	_lines_row.visible = false
	_text.text = "You're on the air, %s." % c[0]
	_sub.text = ""
	_gap = 0.55


func cut() -> void:
	if state != "live" or event.get("kind", "") != "johnny":
		return
	_play("buzz")
	if event.good:
		_resolve(0.0, -25, "YOU CUT THE GOOD PART", false)
	else:
		_resolve(4.0, 22, "MERCY CUT", true)


func multiplier() -> float:
	return minf(1.0 + 0.25 * (combo / 2), 2.0)


func _resolve(pay: float, crowd: int, word: String, hit: bool) -> void:
	var old := tips
	if hit:
		combo += 1
		best_combo = maxi(best_combo, combo)
		pay *= multiplier()
		score += 100 + int(pay * 20.0)
		_shake = maxf(_shake, 3.0 + minf(combo, 10.0))
	else:
		combo = 0
	_money = clampf(_money + pay, 0.0, MAX_TIPS)
	tips = int(_money)
	listeners = maxi(3, listeners + int(crowd * (multiplier() if hit else 1.0)) + rng.randi_range(-3, 3))
	round_no += 1
	var diff := tips - old
	_pop(word + ("  x%d" % combo if hit and combo > 1 else ""), UiKit.GOLD_HI if hit else Color(1.0, 0.4, 0.35), 34, Vector2(0, 0))
	if diff != 0:
		_pop("%s$%d" % ["+" if diff > 0 else "-", absi(diff)], Color(0.5, 1.0, 0.55) if diff > 0 else Color(1.0, 0.35, 0.3), 46, Vector2(250, -40))
		if diff > 0:
			_play("cash")
	_sub.text = word
	event = {}
	_lines_row.visible = false
	_gap = 0.9
	_refresh_top()


func _end() -> void:
	state = "end"
	event = {}
	grade = "S" if tips >= 75 else ("A" if tips >= 55 else ("B" if tips >= 30 else "C"))
	var best := best_score()
	if score > best:
		var cfg := ConfigFile.new()
		cfg.set_value("show", "best", score)
		cfg.save(BEST_PATH)
	finished.emit(tips, round_no, true)
	_set_live(false)
	_head.text = "That's the show"
	_speaker.text = "GRADE  %s" % grade
	_text.text = "You made $%d. Score %d%s. Best combo x%d, %d listeners." % [tips, score,
		"  -  NEW BEST" if score > best else "  (best %d)" % best, best_combo, listeners]
	var lines: Array = Lines.SIGN_OFF[grade]
	var line: String = lines[rng.randi_range(0, lines.size() - 1)]
	_sub.text = "Johnny: %s\nSteel Toe Morning Show total: $%d / $%d%s" % [line, Economy.show_earned, GameConfig.SHOW_GOAL,
		"  -  GOAL REACHED" if Economy.show_earned >= GameConfig.SHOW_GOAL else ""]
	_voice.stream = MissionData.voice_for("Johnny", line)
	if _voice.stream:
		_voice.play()
	_set_buttons(["Done"])


func best_score() -> int:
	var cfg := ConfigFile.new()
	return int(cfg.get_value("show", "best", 0)) if cfg.load(BEST_PATH) == OK else 0


## Leaving at any point keeps tips already received, once.
func leave() -> void:
	if state == "closed":
		return
	var done := state == "end" or state == "ask"
	state = "closed"
	event = {}
	visible = false
	offset = Vector2.ZERO
	_voice.stop()
	for a in _sfx:
		a.stop()
	if not done:
		finished.emit(tips, round_no, false)
	closed.emit()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Menu buttons (intro, sign-off and Johnny's question).
func press(i: int) -> void:
	match state:
		"intro":
			if i == 0:
				_start_live()
			else:
				leave()
		"end":
			leave()
		"ask":
			var cb := _on_choice
			leave()
			cb.call(i)


func _play(name: String) -> void:
	var a := _sfx[_sfx_i]
	_sfx_i = (_sfx_i + 1) % _sfx.size()
	a.stream = Sfx.get_stream(name)
	a.play()


func _pop(text: String, col: Color, size: int, off: Vector2) -> void:
	var l := _lbl(_root, size, col)
	l.text = text
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := _root.size
	l.position = Vector2(view.x * 0.5 - l.get_minimum_size().x * 0.5, maxf(70.0, view.y - _panel.size.y - 100.0)) + off
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 80.0, 0.9)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)


func _set_buttons(texts: Array) -> void:
	for b in _buttons_box.get_children():
		_buttons_box.remove_child(b)
		b.queue_free()
	for i in texts.size():
		var idx := i
		var b := UiKit.button(_buttons_box, "%d. %s" % [i + 1, texts[i]], func() -> void: press(idx))
		b.add_theme_font_size_override("font_size", 18)
		b.custom_minimum_size.y = 38
	UiKit.focus_first(_buttons_box)


func _refresh_top() -> void:
	_count.text = "%d LISTENERS" % int(_shown)
	_money_lbl.text = "TIPS $%d" % tips
	_combo_lbl.text = "COMBO %d  (x%.2f)" % [combo, multiplier()] if combo > 1 else ""


func _draw_track() -> void:
	var w := _track.size.x
	_track.draw_rect(Rect2(0, 10, w, 10), UiKit.STEEL_700)
	if event.is_empty():
		return
	var p: float = clampf(event.t / event.dur, 0.0, 1.0)
	match event.kind:
		"beat":
			_track.draw_rect(Rect2(w * (TARGET - GOOD), 6, w * GOOD * 2.0, 18), UiKit.GOLD_DIM)
			_track.draw_rect(Rect2(w * (TARGET - PERFECT), 3, w * PERFECT * 2.0, 24), UiKit.GOLD_HI)
			_track.draw_rect(Rect2(w * p - 5, 0, 10, 30), Color.WHITE if absf(p - TARGET) > PERFECT else Color(1.0, 0.3, 0.25))
		"dump":
			var left := (1.0 - p) * w
			_track.draw_rect(Rect2((w - left) * 0.5, 2, left, 26), Color(1.0, 0.25, 0.2))
		"call", "johnny":
			_track.draw_rect(Rect2(0, 10, w * (1.0 - p), 10), UiKit.GOLD_HI)


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	tick(delta)
	_shake = move_toward(_shake, 0.0, delta * 40.0)
	offset = Vector2(rng.randf_range(-_shake, _shake), rng.randf_range(-_shake, _shake))
	_shown = move_toward(_shown, float(listeners), delta * maxf(30.0, absf(listeners - _shown) * 4.0))
	if state == "live" or state == "end":
		_refresh_top()
	_onair.text = "● ON AIR" if state == "live" else "○ OFF AIR"
	_onair.modulate.a = 0.55 + 0.45 * sin(_clock * 7.0) if state == "live" else 1.0
	_track.queue_redraw()
	UiKit.keep_focus(_buttons_box, get_viewport())


func _input(event_in: InputEvent) -> void:
	if not visible:
		return
	var live := state == "live"
	# on the pad, B is the rimshot while live, so only Start/Esc leaves then
	if event_in.is_action_pressed("pause") or (not live and event_in.is_action_pressed("ui_cancel")) \
			or (event_in is InputEventKey and event_in.pressed and event_in.keycode == KEY_ESCAPE):
		leave()
		get_viewport().set_input_as_handled()
		return
	if event_in is InputEventKey and event_in.pressed and not event_in.echo:
		var k: int = event_in.physical_keycode if event_in.physical_keycode != 0 else event_in.keycode
		if live:
			if k >= KEY_1 and k <= KEY_4:
				hit_sound(k - KEY_1)
			elif k == KEY_SPACE:
				dump()
			elif k in [KEY_A, KEY_S, KEY_D]:
				pick_line([KEY_A, KEY_S, KEY_D].find(k))
			elif k == KEY_Q:
				cut()
			get_viewport().set_input_as_handled()
			return
		if k >= KEY_1 and k <= KEY_3:
			press(k - KEY_1)
			get_viewport().set_input_as_handled()
			return
	if live:
		if event_in is InputEventJoypadButton and event_in.pressed:
			var b: int = event_in.button_index
			if b in PAD_SOUNDS:
				hit_sound(PAD_SOUNDS.find(b))
			elif b == JOY_BUTTON_RIGHT_SHOULDER:
				dump()
			elif b == JOY_BUTTON_LEFT_SHOULDER:
				cut()
			elif b in PAD_LINES:
				pick_line(PAD_LINES.find(b))
		if not event_in is InputEventMouse:
			get_viewport().set_input_as_handled()
		return
	if UiKit.wrap_focus(_buttons_box, event_in, get_viewport()):
		return
	if event_in.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()   # the E that opened the desk must not leak back into the world
