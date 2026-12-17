extends RefCounted
## The engine's input actions. They are added when a game starts, unless the project already has an
## action of the same name, so a game can change any of them in its project settings.

const DEADZONE := 0.15
const CURVE := 1.8


static func setup() -> void:
	_add("trial_use", [_key(KEY_E), _mouse(MOUSE_BUTTON_LEFT), _pad(JOY_BUTTON_A)])
	_add("trial_run", [_key(KEY_SHIFT), _pad(JOY_BUTTON_LEFT_SHOULDER), _pad(JOY_BUTTON_LEFT_STICK)])
	_add("trial_forward", [_key(KEY_W), _key(KEY_UP)])
	_add("trial_back", [_key(KEY_S), _key(KEY_DOWN)])
	_add("trial_left", [_key(KEY_A), _key(KEY_LEFT)])
	_add("trial_right", [_key(KEY_D), _key(KEY_RIGHT)])
	_add("trial_handbook", [_key(KEY_TAB), _pad(JOY_BUTTON_Y)])
	_add("trial_pause", [_key(KEY_ESCAPE), _key(KEY_P), _pad(JOY_BUTTON_START)])
	_add("trial_fire", [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT), _pad(JOY_BUTTON_A)])
	_add("trial_slow", [_key(KEY_SPACE), _axis(JOY_AXIS_TRIGGER_LEFT)])
	_add("trial_hurry", [_key(KEY_SHIFT), _pad(JOY_BUTTON_LEFT_STICK)])
	_add("trial_next", [_key(KEY_E), _mouse(MOUSE_BUTTON_WHEEL_DOWN), _pad(JOY_BUTTON_RIGHT_SHOULDER), _pad(JOY_BUTTON_DPAD_RIGHT)])
	_add("trial_previous", [_key(KEY_Q), _mouse(MOUSE_BUTTON_WHEEL_UP), _pad(JOY_BUTTON_LEFT_SHOULDER), _pad(JOY_BUTTON_DPAD_LEFT)])
	_add("trial_lie", [_key(KEY_F), _pad(JOY_BUTTON_X)])
	_add("trial_absorb", [_key(KEY_R), _mouse(MOUSE_BUTTON_RIGHT), _pad(JOY_BUTTON_B)])
	_add("trial_beat_left", [_key(KEY_LEFT), _key(KEY_A), _pad(JOY_BUTTON_X), _pad(JOY_BUTTON_DPAD_LEFT)])
	_add("trial_beat_down", [_key(KEY_DOWN), _key(KEY_S), _pad(JOY_BUTTON_A), _pad(JOY_BUTTON_DPAD_DOWN)])
	_add("trial_beat_up", [_key(KEY_UP), _key(KEY_W), _pad(JOY_BUTTON_Y), _pad(JOY_BUTTON_DPAD_UP)])
	_add("trial_beat_right", [_key(KEY_RIGHT), _key(KEY_D), _pad(JOY_BUTTON_B), _pad(JOY_BUTTON_DPAD_RIGHT)])
	_add("trial_fever", [_key(KEY_SPACE), _pad(JOY_BUTTON_LEFT_SHOULDER), _pad(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("trial_stand_in", [_key(KEY_F2)])


## The stick pushed furthest on any gamepad, with a round dead zone and a curve. Length 0 to 1.
static func stick(x: JoyAxis, y: JoyAxis, curve := CURVE) -> Vector2:
	var raw := Vector2.ZERO
	for device in 4:
		var now := Vector2(Input.get_joy_axis(device, x), Input.get_joy_axis(device, y))
		if now.length() > raw.length():
			raw = now
	var amount := raw.length()
	if amount <= DEADZONE:
		return Vector2.ZERO
	return raw / amount * pow(minf((amount - DEADZONE) / (1.0 - DEADZONE), 1.0), curve)


static func _add(action: String, events: Array) -> void:
	if InputMap.has_action(action):
		return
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


static func _axis(axis: JoyAxis) -> InputEvent:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = 1.0
	return event


static func _pad(button: JoyButton) -> InputEvent:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event
