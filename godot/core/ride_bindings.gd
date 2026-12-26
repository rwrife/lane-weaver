extends RefCounted

# Primary physical keys and buttons are editable. Keep the arrows, stick and
# triggers independent so a remap never costs the rider proportional control.
const LABELS := {
	"left": "Steer left", "right": "Steer right", "throttle": "Throttle",
	"brake": "Brake", "wheelie": "Wheelie", "boost": "Boost",
	"pause": "Pause", "retry": "Retry", "history": "Run history",
}
const KEYS := {
	"left": KEY_A, "right": KEY_D, "throttle": KEY_W, "brake": KEY_SPACE,
	"wheelie": KEY_S, "boost": KEY_E, "pause": KEY_ESCAPE, "retry": KEY_R, "history": KEY_H,
}
const BUTTONS := {
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
	"throttle": JOY_BUTTON_RIGHT_SHOULDER, "brake": JOY_BUTTON_LEFT_SHOULDER,
	"wheelie": JOY_BUTTON_X, "boost": JOY_BUTTON_A, "pause": JOY_BUTTON_START,
	"retry": JOY_BUTTON_Y, "history": JOY_BUTTON_BACK,
}
const PAD_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Start",
}
const ARROWS := {"left": KEY_LEFT, "right": KEY_RIGHT, "throttle": KEY_UP, "wheelie": KEY_DOWN}

var pressed := {}


static func defaults() -> Dictionary:
	var bindings := {}
	for action in LABELS:
		bindings[action + "Key"] = KEYS[action]
		bindings[action + "Pad"] = BUTTONS[action]
	return bindings


static func name_for(code: int, pad: bool) -> String:
	if pad:
		return PAD_NAMES[code]
	if code == KEY_ESCAPE:
		return "Esc"
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(code)
	var key := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
	return OS.get_keycode_string(key if key else code)


static func validate(values: Dictionary) -> String:
	for suffix in ["Key", "Pad"]:
		var used := {}
		for action in LABELS:
			var value: Variant = values.get(action + suffix)
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) \
					or value < 0 or value > KEY_CODE_MASK or floorf(value) != value:
				return "Invalid binding for " + LABELS[action]
			var code := int(value)
			if suffix == "Pad":
				# A confirms menus, B goes back and the D-pad navigates.
				if not PAD_NAMES.has(code) or (code in [JOY_BUTTON_A, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT] \
						and code != BUTTONS[action]):
					return "Reserved or unsupported button."
			elif code < KEY_SPACE or (code > 126 and code < KEY_ESCAPE) or code == KEY_UNKNOWN \
					or code in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_BACKTAB] or code in ARROWS.values() \
					or (code == KEY_ESCAPE and action != "pause") \
					or OS.find_keycode_from_string(OS.get_keycode_string(code)) != code:
				return "Reserved or unsupported key."
			if used.has(code):
				return "%s and %s need different bindings." % [used[code], LABELS[action]]
			used[code] = LABELS[action]
	return ""


static func _key(action: String, code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	InputMap.action_add_event(action, event)


static func _button(action: String, code: int) -> void:
	var event := InputEventJoypadButton.new()
	event.device = -1
	event.button_index = code as JoyButton
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)


static func _axis(action: String, axis: JoyAxis, direction := 1.) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = -1
	event.axis = axis
	event.axis_value = direction
	InputMap.action_add_event(action, event)


static func apply(values: Dictionary) -> void:
	for action in LABELS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		InputMap.action_set_deadzone(action, .15 if action in ["left", "right"] else .05)
		_key(action, int(values[action + "Key"]))
		_button(action, int(values[action + "Pad"]))
	for action in ARROWS:
		_key(action, ARROWS[action])
	_axis("left", JOY_AXIS_LEFT_X, -1.)
	_axis("right", JOY_AXIS_LEFT_X)
	_axis("throttle", JOY_AXIS_TRIGGER_RIGHT)
	_axis("brake", JOY_AXIS_TRIGGER_LEFT)
	# The built-in navigation events can be limited to joypad zero.
	for action in ["ui_left", "ui_right", "ui_up", "ui_down"]:
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				event.device = -1
	# Space belongs to the ride, never to the focused Resume button.
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	InputMap.action_erase_event("ui_accept", space)
	_button("ui_accept", JOY_BUTTON_A)
	_button("ui_cancel", JOY_BUTTON_B)


# Input updates its global action state before _input. After clearing, an
# OS key repeat is not a new press and must not re-arm the old control.
func key_event(event: InputEventKey) -> void:
	if not event.pressed:
		pressed.erase(event.physical_keycode)
	elif not event.echo:
		pressed[event.physical_keycode] = true
	elif not pressed.has(event.physical_keycode):
		for action in LABELS:
			if event.is_action(action):
				Input.action_release(action)


func clear() -> void:
	pressed.clear()
	for action in LABELS:
		Input.action_release(action)
