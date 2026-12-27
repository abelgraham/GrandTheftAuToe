class_name InputGlyphs
extends RefCounted
## Which device the player used last, and the label of the real InputMap binding for an action on it.
## Text-drawn key caps only (no emoji, no images): "E", "Tab", "LMB", "A", "RT".

static var pad_active := false   # true after any gamepad button / stick input, false after key or mouse input

const PAD_BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "Up", JOY_BUTTON_DPAD_DOWN: "Down", JOY_BUTTON_DPAD_LEFT: "Left", JOY_BUTTON_DPAD_RIGHT: "Right",
}
const PAD_AXES := {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}


## Feed every input event; returns true when the active device changed.
static func note_event(event: InputEvent) -> bool:
	var was := pad_active
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		pad_active = true
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		pad_active = true
	elif event is InputEventKey and (event as InputEventKey).pressed:
		pad_active = false
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		pad_active = false
	return was != pad_active


static func key_text(ev: InputEventKey) -> String:
	var code: Key = ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
	var s := ""
	if ev.physical_keycode != KEY_NONE and DisplayServer.get_name() != "headless" and not OS.has_feature("web"):   # web cannot map layouts
		s = OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(ev.physical_keycode))
	if s == "":
		s = OS.get_keycode_string(code)
	return {"Escape": "Esc", "Comma": ",", "Period": ".", "Minus": "-", "Equal": "=", "BracketLeft": "[", "BracketRight": "]", "Space": "Space", "Shift": "Shift"}.get(s, s)


## {"text": "E", "pad": false}. Uses the active device's binding; falls back to the other device
## when the action has none there (so a prompt never shows an empty cap).
static func glyph(action: String) -> Dictionary:
	if not InputMap.has_action(action):
		return {"text": "?", "pad": false}
	var key_g := ""
	var pad_g := ""
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and key_g == "":
			key_g = key_text(ev)
		elif ev is InputEventMouseButton and key_g == "":
			key_g = {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB"}.get((ev as InputEventMouseButton).button_index, "Mouse")
		elif ev is InputEventJoypadButton and pad_g == "":
			pad_g = PAD_BUTTONS.get((ev as InputEventJoypadButton).button_index, "Pad")
		elif ev is InputEventJoypadMotion and pad_g == "":
			pad_g = PAD_AXES.get((ev as InputEventJoypadMotion).axis, "Stick")
	if pad_active and pad_g != "":
		return {"text": pad_g, "pad": true}
	if key_g != "":
		return {"text": key_g, "pad": false}
	if pad_g != "":
		return {"text": pad_g, "pad": true}
	return {"text": "?", "pad": false}


## Maps a "[E]" style token from legacy prompt strings to its action.
static func action_for_token(token: String) -> String:
	return {"E": "interact", "J": "call_johnny", "T": "radio_toggle", "Q": "call_oz", "F": "oz_distract", "Z": "oz_stay", "R": "reset_vehicle"}.get(token.to_upper(), "")
