extends Control
## Story-mode loading screen. Progress is REAL: ResourceLoader.load_threaded_get_status on the game scene.
## No fake percentages and no artificial delays (two frames are drawn first so the screen is visible on single-thread web).
## The world itself is built inside Game._ready after the scene swap, which blocks one frame, so there is no finer
## per-builder progress to report here; the stage label names the real step we are on.

const STORY := "res://scenes/game.tscn"
const TIPS := [
	"Corey's Buick has a mind of its own. Press R while driving to put it back on the road.",
	"Hot tip: when it is below zero, the plug-in is not optional. Neither is the hotdish.",
	"Cops saw you? Break line of sight and stay out of sight until the heat cools off.",
	"Johnny pays better for jobs done quietly. Press J after the first job to ask for work.",
	"Oz is always judging you. Q calls him, Z tells him to stay, F sends him to cause a distraction.",
	"Ice on the road is not a suggestion. Brake early on the Veterans Memorial Bridge.",
	"Walleye Arms is cash only. Hold the weapon wheel (Tab) to pick what you carry.",
	"Cheese curds are currency in this town. Deliver them while they are still squeaky.",
	"Sprint with Shift, but a sweating Aaron is a noticed Aaron.",
	"Turn the radio on with T. Rockin' 101 has the best static on the Mississippi.",
	"Nobody saw it? No heat. Witnesses are what call the cops, not the crime itself.",
	"Busted costs you a fine, not your job. You respawn at the last checkpoint.",
	"Pause (Esc) to change settings, retune the radio, or unstick the car.",
	"Doris's pie is worth the detour. Ask nicely and say thanks.",
	"It is not a hill, it is a 'slight incline'. Take the sensible bridge, ope.",
]

var _stage: Label
var _pct: Label
var _bar: ProgressBar
var _tip: Label
var _box: VBoxContainer
var _loading := false
var _starting := false
var _tip_i := 0
var _tip_t := 0.0


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var art := preload("res://scripts/ui/title_art.gd").new()
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scrim := ColorRect.new()
	scrim.color = Color(UiKit.BANDANA, 0.35)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mc := MarginContainer.new()
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mc)
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UiKit.bind_safe_margins(mc, self)
	_box = VBoxContainer.new()
	_box.custom_minimum_size.x = 520
	_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_box.size_flags_vertical = Control.SIZE_SHRINK_END
	_box.add_theme_constant_override("separation", UiKit.SP_M)
	mc.add_child(_box)
	UiKit.label(_box, "Story mode", "kicker")
	var t := UiKit.label(_box, "ST. CLOUD", "display")
	t.add_theme_font_size_override("font_size", 64)
	UiKit.label(_box, "Aaron & Oz  /  Winter crime comedy", "dim")
	UiKit.rule(_box, 96)
	UiKit.spacer(_box, UiKit.SP_S)
	_stage = UiKit.label(_box, "Getting the car warmed up", "h2")
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 8
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_box.add_child(_bar)
	_pct = UiKit.label(_box, "", "dim")
	var tip_head := UiKit.label(_box, "Tip", "kicker")
	tip_head.add_theme_font_size_override("font_size", 12)
	_tip_i = randi() % TIPS.size()
	_tip = UiKit.label(_box, TIPS[_tip_i], "body")
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size = Vector2(520, 60)
	_tip.add_theme_font_size_override("font_size", 18)
	# Give the screen a frame before loading, including on single-thread Web.
	await get_tree().process_frame
	await get_tree().process_frame
	if ResourceLoader.load_threaded_request(STORY, "PackedScene") != OK:
		_failed()
	else:
		_loading = true
		_stage.text = "Reading the district"


func _process(delta: float) -> void:
	_tip_t += delta
	if _tip_t > 7.0:
		_tip_t = 0.0
		_tip_i = (_tip_i + 1) % TIPS.size()
		_tip.text = TIPS[_tip_i]
	if not _loading:
		return
	if _starting:
		_loading = false
		var scene := ResourceLoader.load_threaded_get(STORY) as PackedScene
		if not scene or get_tree().change_scene_to_packed(scene) != OK:
			_failed()
		return
	var prog: Array = []
	var status := ResourceLoader.load_threaded_get_status(STORY, prog)
	if not prog.is_empty():
		_bar.value = float(prog[0])
		_pct.text = "%d%%  of the district scene loaded" % roundi(float(prog[0]) * 100.0)
	match status:
		ResourceLoader.THREAD_LOAD_LOADED:
			_bar.value = 1.0
			_pct.text = "100%  loaded"
			_stage.text = "Building St. Cloud"   # Game._ready builds the town next frame
			_starting = true
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_failed()


func _failed() -> void:
	_loading = false
	_stage.text = "Could not load Story Mode."
	_stage.add_theme_color_override("font_color", UiKit.DANGER)
	UiKit.button(_box, "Back to title", func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
