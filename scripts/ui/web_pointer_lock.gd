extends Node
## Browsers can consume Escape without forwarding a key event to Godot.
## Pause on actual capture loss. Resume requests capture from the user's click.

signal released

var _document: JavaScriptObject
var _callback: JavaScriptObject
var _locked := false
## Some browsers also forward the Escape keydown that released the lock. Callers
## ignore a pause toggle that arrives right after a release so one press = one pause.
static var last_release_msec := -100000


static func just_released(window_msec := 300) -> bool:
	return Time.get_ticks_msec() - last_release_msec < window_msec


func _ready() -> void:
	_document = JavaScriptBridge.get_interface("document")
	_callback = JavaScriptBridge.create_callback(_on_change)
	_document.addEventListener("pointerlockchange", _callback)
	_locked = _document.pointerLockElement != null


func _on_change(_args: Array) -> void:
	var was_locked := _locked
	_locked = _document.pointerLockElement != null
	if was_locked and not _locked:
		last_release_msec = Time.get_ticks_msec()
		released.emit()


func _exit_tree() -> void:
	_document.removeEventListener("pointerlockchange", _callback)
