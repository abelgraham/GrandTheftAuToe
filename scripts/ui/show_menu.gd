extends CanvasLayer
## The Steel Toe Morning Show segment: a read-the-room minigame. Five rounds; each time the chat tells you
## (indirectly) what it wants and Aaron picks one of three bits. A sweeping applause light gives a small timing
## bonus. Johnny cohosts and his remarks move the meter. Pure view and rules; AaronHome owns money and saves.

signal finished(tips: int, rounds_done: int, complete: bool)
signal closed

const ROUNDS := 5
const MAX_TIPS := 90
const STYLES := ["rant", "story", "stunt"]
# Chat lines hint at the mood. Several per mood, so it is read, not memorised.
const MOODS := {
	"rant": ["chat: somebody be mad about something, it's Monday", "chat: I shoveled twice already and I want blood",
		"Caller Deb: 'I'm fired up and I don't know why yet.'", "chat: yell. respectfully. but yell"],
	"story": ["chat: keep it cozy, I'm still in my robe", "chat: tell us one of those long ones",
		"Caller Arne: 'I'm parked at Coborn's with nowhere to be.'", "chat: my coffee is hot and my expectations are low"],
	"stunt": ["chat: do something dumb", "chat: radio is not a visual medium. prove it wrong",
		"Caller Tyler: 'I will tip if something falls over.'", "chat: less talking, more consequences"],
}
# topic, then one bit per style (rant, story, stunt)
const TOPICS := [
	["The city plow buried a man's mailbox. Again.", "Demand the plow driver's home address be his own snowbank", "The year Dad's mailbox made it to April", "Rebuild a mailbox live, using only hotdish pans"],
	["Caller says ketchup on a hotdish is fine.", "Declare it a crime under county ordinance", "Explain what happened at Aunt Bev's funeral lunch", "Eat one on air and narrate the regret"],
	["The Vikings have signed a new kicker.", "Refuse to learn his name until February", "Where you were for the last missed kick", "Have Johnny field a kick with the soundboard"],
	["Gas station coffee went up a dime.", "Call it what it is: the end of the republic", "The clerk who knew your order for nine years", "Blind taste test, one cup is windshield fluid. Don't drink that one"],
	["Somebody in Sartell owns an emu.", "Sartell has been getting away with too much", "The emu you met and the understanding you reached", "Do an emu call until it answers or a neighbor does"],
	["Ice fishing house reportedly has a chandelier.", "Ice fishing is supposed to be miserable, that's the deal", "Your one perfect winter in a shack with no fish", "Fish off the desk with a microphone cable"],
	["A listener's boot has been missing since Saturday.", "Name the three bars that owe this man a boot", "Every boot has a journey, and this is one", "Put out a BOLO with a police voice you can't do"],
	["The HOA says no inflatable walleye.", "Read the bylaws aloud in a tone of rising disgust", "Your neighbor's inflatable and what it meant to the block", "Inflate something in studio until Johnny objects"],
]
const REACT := {
	"great": ["Phones light up. All four of them.", "Chat is typing in capitals.", "A man in Waite Park pulls over to laugh."],
	"ok": ["A polite Minnesota chuckle.", "Somebody types 'huh.' Approvingly.", "Decent. Nobody left."],
	"flop": ["You can hear the furnace.", "Chat: 'oh.'", "A listener switches to the farm report."],
}
# Johnny, the cohost: [line, meter change]. The voiced ones reuse his existing recordings word for word.
const JOHNNY := {
	"great": [["Three hundred. Exactly. I'm... genuinely impressed.", 3], ["That one I'd have paid for. Not me. Somebody.", 4], ["See, that's why I roll in here.", 3]],
	"ok": [["That's a solid B-minus of a bit.", 1], ["I've heard worse. From you. Tuesday.", 2], ["Keep going, the meter's not dead.", 1]],
	"flop": [["You deal in unemployment. Go get the money.", -2], ["I'll save it: anyway, the roads are bad.", 6], ["My chair squeaked and that got a bigger reaction.", 3]],
}

var meter := 45.0
var listeners := 20
var tips := 0
var round_no := 0       # rounds answered
var mood := ""
var options: Array = []  # [style, text] in shown order
var state := "closed"    # closed, intro, pick, react, end, ask
var rng := RandomNumberGenerator.new()

var _panel: PanelContainer
var _head: Label
var _meter_bar: ProgressBar
var _stats: Label
var _light: Control
var _light_t := 0.0
var _text: Label
var _sub: Label
var _buttons_box: VBoxContainer
var _topics: Array = []
var _shown_tips := 0.0
var _voice := AudioStreamPlayer.new()
var _on_choice := Callable()


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_PAUSABLE
	visible = false
	rng.randomize()
	_voice.bus = &"Voice"
	add_child(_voice)
	_panel = PanelContainer.new()
	_panel.theme = UiKit.theme()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -20
	_panel.custom_minimum_size = Vector2(760, 0)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	_head = UiKit.label(box, "", "kicker")
	_stats = UiKit.label(box, "")
	_meter_bar = ProgressBar.new()
	_meter_bar.max_value = 100.0
	_meter_bar.show_percentage = false
	_meter_bar.custom_minimum_size.y = 12
	box.add_child(_meter_bar)
	_light = Control.new()
	_light.custom_minimum_size.y = 14
	_light.draw.connect(_draw_light)
	box.add_child(_light)
	_text = UiKit.label(box, "")
	_text.add_theme_font_size_override("font_size", 20)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 710
	_sub = UiKit.label(box, "")
	_sub.add_theme_color_override("font_color", UiKit.GOLD_HI)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size.x = 710
	_buttons_box = VBoxContainer.new()
	_buttons_box.add_theme_constant_override("separation", 3)
	box.add_child(_buttons_box)


func open(fresh: int) -> void:
	meter = 42.0 + 6.0 * fresh
	tips = 0
	_shown_tips = 0.0
	round_no = 0
	_topics = TOPICS.duplicate()
	for i in range(_topics.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Array = _topics[i]
		_topics[i] = _topics[j]
		_topics[j] = tmp
	state = "intro"
	visible = true
	_stats.visible = true
	_meter_bar.visible = true
	_light.visible = true
	_update_listeners()
	_head.text = "Steel Toe Morning Show  -  on air"
	_text.text = "Read the chat, pick the bit. Hit it while the applause light is in the gold for a bonus." \
		+ ("\nFresh material from your errands: the room starts warmer." if fresh > 0 else "")
	_sub.text = "Johnny: Mics are hot. Try to be a professional. One of us should."
	_set_buttons(["Start the segment", "Leave (Esc)"])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A plain question with choices, using the same keys and focus rules (Johnny's side quest).
func ask(head: String, text: String, choices: Array, on_choice: Callable) -> void:
	state = "ask"
	visible = true
	_on_choice = on_choice
	_head.text = head
	_text.text = text
	_sub.text = ""
	_stats.visible = false
	_meter_bar.visible = false
	_light.visible = false
	_set_buttons(choices)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _next_round() -> void:
	state = "pick"
	mood = STYLES[rng.randi_range(0, 2)]
	var topic: Array = _topics[round_no]
	options = [["rant", topic[1]], ["story", topic[2]], ["stunt", topic[3]]]
	for i in range(2, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Array = options[i]
		options[i] = options[j]
		options[j] = tmp
	_head.text = "Segment %d of %d  -  %s" % [round_no + 1, ROUNDS, topic[0]]
	var lines: Array = MOODS[mood]
	_text.text = lines[rng.randi_range(0, lines.size() - 1)]
	_sub.text = ""
	_set_buttons(options.map(func(o: Array) -> String: return o[1]))


func light_pos() -> float:
	return 0.5 + 0.5 * sin(_light_t * 2.6)


func in_gold() -> bool:
	return absf(light_pos() - 0.5) < 0.17


## Index 0..2 into `options`. `timed` is exposed so tests are deterministic.
func pick(i: int, timed := in_gold()) -> void:
	if state != "pick" or i < 0 or i >= options.size():
		return
	var style: String = options[i][0]
	# matching the mood is great; one neighbour is merely fine; the other one dies
	var kind := "great" if style == mood else ("ok" if style == STYLES[(STYLES.find(mood) + 1) % 3] else "flop")
	var delta: float = {"great": 17.0, "ok": 5.0, "flop": -14.0}[kind] + rng.randf_range(-3.0, 3.0)
	if timed:
		delta += 5.0
	var lines: Array = JOHNNY[kind]
	var j: Array = lines[rng.randi_range(0, lines.size() - 1)]
	meter = clampf(meter + delta + float(j[1]), 0.0, 100.0)
	round_no += 1
	var tip := int(round(maxf(meter - 25.0, 0.0) / 75.0 * 14.0))
	tips = mini(MAX_TIPS, tips + tip)
	_update_listeners()
	state = "react"
	var react: Array = REACT[kind]
	_text.text = "%s%s  +$%d in tips." % [react[rng.randi_range(0, react.size() - 1)], "  Perfect timing!" if timed else "", tip]
	_sub.text = "Johnny: " + str(j[0])
	_voice.stream = MissionData.voice_for("Johnny", j[0])
	if _voice.stream:
		_voice.play()
	_set_buttons(["Next" if round_no < ROUNDS else "Sign off"])


func _end() -> void:
	state = "end"
	var bonus := 0
	if meter >= 80.0:
		bonus = mini(10, MAX_TIPS - tips)
		tips += bonus
	finished.emit(tips, round_no, true)
	_head.text = "That's the show"
	_text.text = "You made $%d%s from %d listeners." % [tips, " (with a $%d closing-bell bonus)" % bonus if bonus > 0 else "", listeners]
	_sub.text = "Steel Toe Morning Show total: $%d / $%d%s" % [Economy.show_earned, GameConfig.SHOW_GOAL,
		"\nGOAL REACHED. The show is real now. Keep doing it as long as you like." if Economy.show_earned >= GameConfig.SHOW_GOAL else ""]
	_set_buttons(["Done"])


## Leaving at any point keeps tips already received, once.
func leave() -> void:
	if state == "closed":
		return
	var done := state == "end" or state == "ask"
	state = "closed"
	visible = false
	_voice.stop()
	if not done:
		finished.emit(tips, round_no, false)
	closed.emit()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func press(i: int) -> void:
	match state:
		"intro":
			if i == 0:
				_next_round()
			else:
				leave()
		"pick":
			pick(i)
		"react":
			if round_no < ROUNDS:
				_next_round()
			else:
				_end()
		"end":
			leave()
		"ask":
			var cb := _on_choice
			leave()
			cb.call(i)


func _update_listeners() -> void:
	listeners = maxi(3, int(10.0 + meter * 1.7) + rng.randi_range(-4, 4))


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


func _draw_light() -> void:
	if state != "pick":
		return
	var w := _light.size.x
	_light.draw_rect(Rect2(0, 4, w, 6), UiKit.STEEL_700)
	_light.draw_rect(Rect2(w * 0.33, 4, w * 0.34, 6), UiKit.GOLD_DIM)
	_light.draw_rect(Rect2(w * light_pos() - 4, 0, 8, 14), UiKit.GOLD_HI if in_gold() else UiKit.SNOW)


func _process(delta: float) -> void:
	if not visible:
		return
	_light_t += delta
	_light.queue_redraw()
	_shown_tips = move_toward(_shown_tips, float(tips), delta * 25.0)
	_meter_bar.value = lerpf(_meter_bar.value, meter, minf(1.0, delta * 8.0))
	_stats.text = "AUDIENCE %d%%     LIVE LISTENERS %d     TIPS THIS SHOW $%d" % [int(meter), listeners, int(_shown_tips)]
	UiKit.keep_focus(_buttons_box, get_viewport())


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		leave()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if k >= KEY_1 and k <= KEY_3:
			press(k - KEY_1)
			get_viewport().set_input_as_handled()
			return
	if UiKit.wrap_focus(_buttons_box, event, get_viewport()):
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()   # the E that opened the desk must not leak back into the world
