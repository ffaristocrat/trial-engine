extends RefCounted
## Input actions for the feel tests, and stick reading with a round dead zone.


static func setup() -> void:
	if InputMap.has_action("fire"):
		return
	_add("fire", [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT), _pad(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("slow", [_mouse(MOUSE_BUTTON_RIGHT), _key(KEY_SPACE), _axis(JOY_AXIS_TRIGGER_LEFT), _pad(JOY_BUTTON_LEFT_SHOULDER)])
	_add("interact", [_mouse(MOUSE_BUTTON_LEFT), _key(KEY_E), _pad(JOY_BUTTON_A)])
	_add("run", [_key(KEY_SHIFT), _axis(JOY_AXIS_TRIGGER_LEFT), _pad(JOY_BUTTON_LEFT_SHOULDER)])
	_add("forward", [_key(KEY_W)])
	_add("back", [_key(KEY_S)])
	_add("left", [_key(KEY_A)])
	_add("right", [_key(KEY_D)])
	_add("tuning", [_key(KEY_TAB), _pad(JOY_BUTTON_BACK)])
	_add("menu", [_key(KEY_ESCAPE), _pad(JOY_BUTTON_START)])
	_add("fullscreen", [_key(KEY_F)])
	_add("tune_up", [_key(KEY_UP), _pad(JOY_BUTTON_DPAD_UP)])
	_add("tune_down", [_key(KEY_DOWN), _pad(JOY_BUTTON_DPAD_DOWN)])
	_add("tune_less", [_key(KEY_LEFT), _pad(JOY_BUTTON_DPAD_LEFT)])
	_add("tune_more", [_key(KEY_RIGHT), _pad(JOY_BUTTON_DPAD_RIGHT)])
	_add("tune_reset", [_key(KEY_BACKSPACE), _pad(JOY_BUTTON_Y)])


## The stick pushed furthest on any gamepad, with the dead zone and curve applied. Length 0 to 1.
static func stick(x: JoyAxis, y: JoyAxis, deadzone: float, curve: float) -> Vector2:
	var raw := Vector2.ZERO
	for device in 4:
		var v := Vector2(Input.get_joy_axis(device, x), Input.get_joy_axis(device, y))
		if v.length() > raw.length():
			raw = v
	var amount := raw.length()
	if amount <= deadzone:
		return Vector2.ZERO
	return raw / amount * pow(minf((amount - deadzone) / (1.0 - deadzone), 1.0), curve)


static func _add(action: String, events: Array) -> void:
	InputMap.add_action(action, 0.4)
	for event: InputEvent in events:
		event.device = -1
		InputMap.action_add_event(action, event)


static func _key(code: Key) -> InputEvent:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event


static func _mouse(button: MouseButton) -> InputEvent:
	var event := InputEventMouseButton.new()
	event.button_index = button
	return event


static func _pad(button: JoyButton) -> InputEvent:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


static func _axis(axis: JoyAxis) -> InputEvent:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = 1.0
	return event
