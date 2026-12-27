extends Node
## Registers Input Map actions at startup so the project works without editor setup.

const ACTIONS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"jump": [KEY_SPACE],
	"interact": [KEY_E],
	"call_oz": [KEY_Q],
	"oz_distract": [KEY_F],
	"oz_stay": [KEY_Z],
	"toss_rooster": [KEY_T],   # the deliberate slapstick alternate at the Past Due delivery
	"reset_vehicle": [KEY_R],
	"call_johnny": [KEY_J],
	"pause": [KEY_ESCAPE, KEY_P],
	"attack": [KEY_X],
	"weapon_wheel": [KEY_TAB],
	"radio_toggle": [KEY_T],
	"radio_tune_down": [KEY_COMMA],
	"radio_tune_up": [KEY_PERIOD],
	"radio_vol_down": [KEY_MINUS],
	"radio_vol_up": [KEY_EQUAL],
}


func _enter_tree() -> void:
	# Physics interpolation is opt-in per scene (story world only). Menus and the online
	# free-roam scenes move nodes in _process and keep their existing behaviour.
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: int in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_mouse("wheel_cancel", MOUSE_BUTTON_RIGHT)
	GameSettings.apply_all(get_tree())
	_add_map.call_deferred()
	if get_tree().get_script() != null and DisplayServer.get_name() != "headless":
		_add_test_hands_off.call_deferred()
	get_tree().root.add_child.call_deferred(FpsCounter.new())
	_mouse("aim", MOUSE_BUTTON_RIGHT)   # hold to aim a gun; the weapon wheel still uses it to cancel


## A test script is driving: never grab the pointer, so a real mouse cannot steer the test's camera.
func _add_test_hands_off() -> void:
	var node := Node.new()
	node.name = "TestHandsOff"
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	node.set_script(load("res://scripts/core/test_hands_off.gd"))
	get_tree().root.add_child(node)


## Loaded at run time: the map reads the world scripts, which need the other autoloads to exist.
func _add_map() -> void:
	get_tree().root.add_child(load("res://scripts/ui/full_map.gd").new())


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
