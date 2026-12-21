class_name Interactable
extends Node3D
## World object the player can use with the interact key.
## Optional hold time (progress bar) and a dynamic availability check.

signal triggered(source: Interactable)

@export var id := ""
@export var prompt := "Interact"
@export var radius := 2.5
@export var hold_time := 0.0
@export var active := true             # whole object on/off (hidden when false)
var blocked_prompt := ""               # shown instead of `prompt` while unavailable
var available := true                  # may be flipped by game logic each frame
var availability_check: Callable = Callable()
var is_shown_override: Callable = Callable()   # optional extra gate for showing the blocked prompt


func _ready() -> void:
	add_to_group("interactables")


func is_shown() -> bool:
	if not active:
		return false
	if available_now():
		return true
	if blocked_prompt == "":
		return false
	return not is_shown_override.is_valid() or bool(is_shown_override.call())


func available_now() -> bool:
	if not active:
		return false
	if availability_check.is_valid():
		return bool(availability_check.call())
	return available


func current_prompt() -> String:
	return prompt if available_now() else blocked_prompt


func trigger() -> void:
	triggered.emit(self)
	var missions := get_node_or_null("/root/Missions")   # looked up at runtime so -s test scripts compile
	if missions:
		missions.notify("interact:" + id)
