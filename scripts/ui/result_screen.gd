class_name ResultScreen
extends CanvasLayer
## Non-blocking result overlays above the HUD: BUSTED (arrest), WASTED (death; no health system exists yet, so it is
## only reachable through show_wasted()), and the mission/job results card. Never takes input or focus.
##   show_busted(sub)   show_wasted(sub)   show_mission(headline, detail, reward, cash, show_ratio)

var _veil: ColorRect
var _title: Label
var _sub: Label
var _stripe: HBoxContainer
var _card: PanelContainer
var _card_head: Label
var _card_title: Label
var _card_reward: Label
var _card_cash: Label
var _card_fund: ProgressBar
var _veil_t := 0.0
var _card_t := 0.0


func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.theme = UiKit.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil = ColorRect.new()
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", UiKit.SP_M)
	c.add_child(v)
	_title = UiKit.label(v, "", "display")
	_title.add_theme_font_size_override("font_size", 120)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stripe = HBoxContainer.new()
	_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stripe.custom_minimum_size = Vector2(520, 6)
	_stripe.add_theme_constant_override("separation", 0)
	v.add_child(_stripe)
	_sub = UiKit.label(v, "", "h2")
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size.x = 720
	_sub.add_theme_font_size_override("font_size", 24)
	_veil.hide()
	# mission card: lower left, clear of the centre banner and the subtitle strip
	var mc := MarginContainer.new()
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_theme_constant_override("margin_left", 40)
	mc.add_theme_constant_override("margin_bottom", 160)
	root.add_child(mc)
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(col)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_card.custom_minimum_size.x = 420
	col.add_child(_card)
	var cv := VBoxContainer.new()
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_theme_constant_override("separation", UiKit.SP_S)
	_card.add_child(cv)
	_card_head = UiKit.label(cv, "", "kicker")
	_card_title = UiKit.label(cv, "", "h2")
	UiKit.rule(cv, 64)
	_card_reward = UiKit.label(cv, "")
	_card_reward.add_theme_color_override("font_color", UiKit.GOLD_HI)
	_card_cash = UiKit.label(cv, "", "dim")
	_card_fund = ProgressBar.new()
	_card_fund.custom_minimum_size.y = 6
	_card_fund.max_value = 1.0
	_card_fund.show_percentage = false
	_card_fund.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_card_fund)
	_card.hide()


func _style(title: String, tint: Color, sub: String, stripe := true) -> void:
	_title.text = title
	_title.add_theme_color_override("font_color", tint)
	_sub.text = sub
	for ch in _stripe.get_children():
		_stripe.remove_child(ch)
		ch.queue_free()
	if stripe:   # police red/blue: wanted-state screens only
		for col: Color in [UiKit.WANTED_RED, UiKit.WANTED_BLUE]:
			var r := ColorRect.new()
			r.color = col
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r.custom_minimum_size.y = 6
			_stripe.add_child(r)
	_veil.show()
	_veil_t = 4.2


func show_busted(sub := "") -> void:
	_veil.color = Color(0.02, 0.03, 0.06, 0.62)
	_style("BUSTED", UiKit.SNOW, sub)


func show_wasted(sub := "") -> void:
	_veil.color = Color(0.1, 0.01, 0.01, 0.7)
	_style("WASTED", UiKit.DANGER, sub, false)


func show_mission(headline: String, detail: String, reward: int, cash: int, fund: float) -> void:
	_card_head.text = headline
	_card_title.text = detail
	_card_reward.text = "+$%d" % reward if reward > 0 else "No payout"
	_card_cash.text = "Cash on hand $%d   /   Steel Toe Morning Show $%d / $%d" % [cash, Economy.show_earned, GameConfig.SHOW_GOAL]
	_card_fund.value = fund
	_card.show()
	_card_t = 5.0


func hide_all() -> void:
	_veil.hide()
	_card.hide()
	_veil_t = 0.0
	_card_t = 0.0


func _process(delta: float) -> void:
	if _veil.visible:
		_veil_t -= delta
		if _veil_t <= 0.0:
			_veil.hide()
	if _card.visible:
		_card_t -= delta
		if _card_t <= 0.0:
			_card.hide()
