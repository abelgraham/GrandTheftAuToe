class_name FpsCounter
extends CanvasLayer
## Frames per second, frame time and draw calls, top centre. Settings > FPS counter.

var _label := Label.new()
var _t := 0.0


func _init() -> void:
	name = "FpsCounter"
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_label.offset_top = 4
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _process(delta: float) -> void:
	visible = bool(GameSettings.get_value("show_fps"))
	_t -= delta
	if not visible or _t > 0.0:
		return
	_t = 0.25
	var fps := Engine.get_frames_per_second()
	_label.text = "%d fps   %.1f ms   %d draws" % [fps, 1000.0 / maxf(fps, 1.0),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
