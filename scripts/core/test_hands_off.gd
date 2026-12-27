extends Node
## Test runs only (see boot.gd): the camera ignores the mouse unless it is captured.


func _init() -> void:
	process_priority = 1000


func _process(_delta: float) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
