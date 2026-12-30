extends RefCounted
## The engine's input actions. They are added when a game starts, unless the project already has an
## action of the same name, so a game can change any of them in its project settings.

const DEADZONE := 0.15
const CURVE := 1.8
## What the player can change, by where it is used. Two actions in one group cannot share a button.
const GROUPS := {
	walking = ["trial_use", "trial_forward", "trial_back", "trial_left", "trial_right", "trial_run", "trial_handbook", "trial_pause"],
	arguing = ["trial_fire", "trial_next", "trial_previous", "trial_slow", "trial_hurry", "trial_lie", "trial_absorb"],
	keeping_time = ["trial_beat_left", "trial_beat_down", "trial_beat_up", "trial_beat_right", "trial_fever"],
}
const PAD_NAMES := { JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB",
		JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_START: "Start",
		JOY_BUTTON_BACK: "Back", JOY_BUTTON_DPAD_LEFT: "D-pad ←", JOY_BUTTON_DPAD_RIGHT: "D-pad →", JOY_BUTTON_DPAD_UP: "D-pad ↑",
		JOY_BUTTON_DPAD_DOWN: "D-pad ↓" }
const MOUSE_TERMS := { MOUSE_BUTTON_LEFT: "mouse_left", MOUSE_BUTTON_RIGHT: "mouse_right", MOUSE_BUTTON_MIDDLE: "mouse_middle",
		MOUSE_BUTTON_WHEEL_UP: "wheel_up", MOUSE_BUTTON_WHEEL_DOWN: "wheel_down" }

static var _first := {}  # action -> its events before the player changed any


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
	_add("trial_feedback", [_key(KEY_F3)])
	_add("trial_scenes", [_key(KEY_F4)])


## Puts the player's own buttons in place. `keys` is action -> { key, pad }, where each is [kind, number].
static func use(keys: Dictionary) -> void:
	setup()
	for group: String in GROUPS:
		for action: String in GROUPS[group]:
			if not _first.has(action):
				_first[action] = InputMap.action_get_events(action)
			InputMap.action_erase_events(action)
			var own: Dictionary = keys.get(action, {})
			for event: InputEvent in _first[action]:
				if not own.has("pad" if is_pad(event) else "key"):
					InputMap.action_add_event(action, event)
			for kind: String in own:
				var event := _read(own[kind])
				if event != null:
					event.device = -1
					InputMap.action_add_event(action, event)


## Gives an action another button. If something used at the same time has it already, the two swap.
static func change(keys: Dictionary, action: String, event: InputEvent) -> void:
	var kind := "pad" if is_pad(event) else "key"
	var before := first_event(action, kind == "pad")
	for group: String in GROUPS:
		if not action in GROUPS[group]:
			continue
		for other: String in GROUPS[group]:
			if other != action and before != null and event.is_action(other):
				keys.get_or_add(other, {})[kind] = _write(before)
	keys.get_or_add(action, {})[kind] = _write(event)
	use(keys)


static func is_pad(event: InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


static func first_event(action: String, pad: bool) -> InputEvent:
	if InputMap.has_action(action):
		for event in InputMap.action_get_events(action):
			if is_pad(event) == pad:
				return event
	return null


## What the button for an action is called.
static func name_of(content: RefCounted, action: String, pad: bool) -> String:
	var event := first_event(action, pad)
	if event is InputEventJoypadButton:
		return PAD_NAMES.get(event.button_index, str(event.button_index))
	if event is InputEventJoypadMotion:
		return content.term("trigger_left" if event.axis == JOY_AXIS_TRIGGER_LEFT else "trigger_right")
	if event is InputEventMouseButton:
		return content.term(MOUSE_TERMS.get(event.button_index, "mouse_other"))
	if event is InputEventKey:
		var code: Key = event.keycode
		if event.physical_keycode != 0:
			# The letter printed on that key, which differs between keyboards. A browser does not tell.
			code = event.physical_keycode
			if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
				code = DisplayServer.keyboard_get_keycode_from_physical(code)
		return OS.get_keycode_string(code)
	return "-"


## An on-screen term in which {fire} stands for the button that fires, and so on.
static func hint(content: RefCounted, term: String, pad := false, labels := {}) -> String:
	var out: String = content.term(term)
	for found in RegEx.create_from_string("\\{([a-z_]+)\\}").search_all(out):
		var action := found.get_string(1)
		out = out.replace(found.get_string(), labels.get(action, name_of(content, "trial_" + action, pad)))
	return out


static func _write(event: InputEvent) -> Array:
	if event is InputEventKey:
		return ["key", event.physical_keycode if event.physical_keycode != 0 else event.keycode]
	if event is InputEventMouseButton:
		return ["mouse", event.button_index]
	if event is InputEventJoypadButton:
		return ["pad", event.button_index]
	return ["axis", event.axis]


static func _read(saved: Variant) -> InputEvent:
	if not saved is Array or saved.size() != 2 or not saved[1] is int:
		return null
	match saved[0]:
		"key": return _key(saved[1])
		"mouse": return _mouse(saved[1])
		"pad": return _pad(saved[1])
		"axis": return _axis(saved[1])
	return null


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
