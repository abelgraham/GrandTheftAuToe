extends CanvasLayer
## Screen effect for intoxication: pulsing warm vignette and a soft double-image tint. Driven by
## set_level(0..1); invisible at 0 so it costs nothing when sober.

var _rect: ColorRect
var _mat: ShaderMaterial
var _t := 0.0


func _ready() -> void:
	layer = 4
	visible = false
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float level = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	float v = smoothstep(0.25, 0.85, length(uv * vec2(1.0, 1.2)));
	float pulse = 0.75 + 0.25 * sin(t * 2.2);
	COLOR = vec4(0.95, 0.55, 0.25, level * (0.10 + 0.55 * v * pulse));
}"""
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect.material = _mat
	add_child(_rect)


func set_level(l: float) -> void:
	visible = l > 0.02
	_mat.set_shader_parameter("level", l)


func _process(delta: float) -> void:
	if visible:
		_t += delta
		_mat.set_shader_parameter("t", _t)
