extends Node
## Nobody should need Esc + Resume to get the game back. While gameplay is live, the next click or key press
## retakes the mouse (browsers only grant pointer lock on a real input event) and drops stray button focus
## that would swallow Space, Enter or arrows.

## Returns true while the player should be in control (no menu, chat, dialogue or pause open).
var live: Callable
var _document: JavaScriptObject


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		_document = JavaScriptBridge.get_interface("document")


func _lost() -> bool:
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or (_document != null and _document.pointerLockElement == null)


func _input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed
	var key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode != KEY_ESCAPE
	if not (click or key) or not live.is_valid() or not live.call():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and not focus is LineEdit:
		focus.release_focus()
	if _lost():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if click:
			get_viewport().set_input_as_handled()   # that click was for taking the mouse back, not for punching
