extends SceneTree
## Plays both feel tests without a display, through real input events.
## Run: godot --headless --path . --fixed-fps 60 -s tests/feel_tests_check.gd

const SCRATCH := "user://feel_tests_check.cfg"

var failures := 0
var Tuning: GDScript


func _initialize() -> void:
	Tuning = load("res://feel_tests/tuning.gd")
	_run.call_deferred()


func _run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	Tuning.load_values(SCRATCH)
	for section: String in Tuning.DEFS:
		for def: Array in Tuning.DEFS[section]:
			check(def[2] >= def[3] and def[2] <= def[4], "%s default is inside its range" % def[0])
	await _check_aiming()
	await _check_walking()
	await _check_panel()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	print("%d failed" % failures if failures else "all passed")
	quit(1 if failures else 0)


func _check_aiming() -> void:
	var test: Node = await _open("aiming_test")
	# Every statement in turn: its phrase is on screen half way through, and a shot there hits.
	for i in test.DEBATE.size():
		check(await _until(func() -> bool: return test.current == i and test.statement != null \
				and test.statement.age > test.statement.lifetime / 2.0), "statement %d appears" % i)
		_aim(test, test.statement.marked_areas[0])
		await process_frame
		check(test.get_viewport().get_visible_rect().has_point(test.reticle.at), "statement %d phrase is on screen" % i)
		check(test.aimed_at().kind == "marked", "statement %d phrase is under the reticle" % i)
		var before: int = test.hits
		await _pad_button(JOY_BUTTON_RIGHT_SHOULDER)
		check(await _until(func() -> bool: return test.hits == before + 1, 60), "statement %d is hit" % i)
	# Time follows length, and an average line keeps the time that was set.
	var syllables: Callable = test.Styles.syllables
	for pair: Array in [["Liar", 2], ["The lamp was still warm", 5], ["stopped", 1], ["wanted", 2], ["table", 2], ["evening", 3]]:
		check(absi(syllables.call(pair[0]) - pair[1]) <= (1 if pair[0] in ["Liar", "evening"] else 0), "syllables in '%s'" % pair[0])
	var times: Array = test.DEBATE.map(func(line: Array) -> float: return test.time_for(line))
	print("times: ", times.map(func(t: float) -> float: return snappedf(t, 0.1)))
	check(times.min() >= Tuning.value("aiming/shortest_time") and times.max() > 8.0, "short and long lines differ")
	# The hit area steps down along "The": T and h are tall, e is short.
	var sample: Node3D = test.Statement.new()
	sample.build("[a]The[/a] end", 0.22, test._look())
	var boxes: Array = sample.marked_areas
	check(boxes.size() == 3 and boxes[2].size.y < boxes[0].size.y * 0.85 and boxes[2].size.y < boxes[1].size.y * 0.85, "letters have their own heights")
	check(is_equal_approx(boxes[0].end.x, boxes[1].position.x) and is_equal_approx(boxes[1].end.x, boxes[2].position.x), "letter boxes join up")
	sample.build("[a]one [whisper]two[/whisper] [color=red]three[/color][/a]", 0.22, test._look())
	var colors := {}
	for word: Dictionary in sample._words:
		colors[word.label.text.strip_edges()] = Color(word.label.modulate, 1.0)
	check(colors.two.is_equal_approx(colors.one) and colors.three == Color.RED, "only [color] changes a target's colour")
	sample.free()
	# Marks: nested styles, targets, plain brackets and mistakes.
	var marks: Dictionary = test.Markup.parse("[a]So [big]very[/big][/a] [[sic]", test.Styles.TEXT_STYLES)
	check(marks.text == "So very [sic]" and marks.errors.is_empty(), "marks are removed from the text")
	check(marks.spans[0].get("target") == "a" and marks.spans[0].to == 7 and marks.spans[1].from == 3, "marks know where they are")
	for wrong: String in ["[big]open", "shut[/big]", "[a][big]x[/a][/big]", "[size]x[/size]"]:
		check(not test.Markup.parse(wrong, test.Styles.TEXT_STYLES).errors.is_empty(), "'%s' is reported" % wrong)
	# Overrides: the line beats the speaker, which beats the default.
	var line: Array = [8, "x", Vector2.ZERO, Vector3.ZERO, {}]
	check(test._changes(line).font == "Typewriter" and test.motion_for(line).enter == "fade", "a speaker's style applies")
	line[4] = { font = "Serif", motion = { style = "spring", exit = "dash", angle = 20 } }
	var mixed: Dictionary = test.motion_for(line)
	check(test._changes(line).font == "Serif", "a line beats its speaker")
	check(mixed.enter == "spring" and mixed.exit == "dash" and mixed.angle == 20 and mixed.travel == "drift", "a line changes part of a motion")
	# Every motion starts out of sight or see-through, and settles at its normal size.
	for style: String in test.Motion.STYLES:
		var motion: Dictionary = test.motion_for([0, "x", Vector2.ZERO, Vector3.ZERO, { motion = style }])
		var first: Dictionary = test.Motion.whole(motion, 0.0, 5.0)
		var last: Dictionary = test.Motion.whole(motion, 5.0, 5.0)
		var middle: Dictionary = test.Motion.whole(motion, 2.5, 5.0)
		for pose: Dictionary in [first, last]:
			check(pose.seen < 0.01 or pose.scale < 0.02 or pose.offset.length() > 4.0, "%s begins and ends out of sight" % style)
		check(middle.seen == 1.0 and middle.offset.length() < 0.01 and absf(middle.turn) < 0.01 and middle.scale > 0.8, "%s settles" % style)
	# Every look builds, and the phrase can still be hit.
	for key: String in ["font", "sizes", "colors", "strip", "room", "show_areas", "motion", "by_word"]:
		for def: Array in Tuning.DEFS.aiming:
			if def[0] != key:
				continue
			Tuning.change("aiming/own_styles", 0.0 if key in ["motion", "by_word"] else 1.0)
			for choice in def[6].size():
				await _until(func() -> bool: return test.statement != null and test.statement.age > 0.5 and not test.statement.broken)
				Tuning.change("aiming/" + key, choice)
				# A new motion starts the line again, so wait for the middle of it.
				await process_frame
				await _until(func() -> bool: return test.statement != null and test.statement.age > test.statement.lifetime / 2.0)
				_aim(test, test.statement.marked_areas[0])
				check(test.aimed_at().kind == "marked", "%s '%s' can be hit" % [key, def[6][choice]])
			Tuning.change("aiming/" + key, 0.0)
	Tuning.change("aiming/own_styles", 1.0)
	# Plain words are blocked, and empty air is neither.
	await _until(func() -> bool: return test.current == 0 and test.statement != null and test.statement.age > 1.0)
	_aim(test, test.statement.text_areas[0])
	var before: int = test.hits
	check(test.aimed_at().kind == "text", "plain words are not a target")
	test.fire()
	await _frames(40)
	check(test.hits == before and not test.statement.broken, "plain words block a shot")
	test.reticle.at = Vector2(5, 5)
	check(test.aimed_at().kind == "", "empty air is not a target")
	# Stick aiming.
	test.reticle.at = Vector2(400, 300)
	_stick(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(20)
	_stick(JOY_AXIS_RIGHT_X, 0.0)
	check(test.reticle.at.x > 500.0 and absf(test.reticle.at.y - 300.0) < 1.0, "the stick moves the reticle")
	# Trigger: one pull is one shot.
	await _frames(40)
	var shots: int = test.shots
	for amount: float in [0.3, 0.6, 0.8, 1.0, 1.0]:
		_stick(JOY_AXIS_TRIGGER_RIGHT, amount)
		await process_frame
	await _frames(40)
	_stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	check(test.shots == shots + 1, "one trigger pull fires once")
	await _close(test)


func _check_walking() -> void:
	var test: Node = await _open("walking_test")
	# The shut door blocks the way.
	_put(test, Vector3(2.8, 0, 0), Vector3(4, 1.2, 0))
	await _walk(60)
	check(test.player.position.x < 3.9, "the shut door blocks the player")
	check(test.focused.has("door"), "the door is in focus")
	await _key(KEY_E)
	await _frames(40)
	check(test.door_open, "the door opens")
	await _walk(60)
	check(test.player.position.x > 4.8, "the player walks through the open door")
	var speed: float = Vector2(test.player.velocity.x, test.player.velocity.z).length()
	await _frames(40)
	check(Vector2(test.player.velocity.x, test.player.velocity.z).length() < 0.01, "the player stops (was %.1f m/s)" % speed)
	# Examine the clock: read both lines, then get control back.
	_put(test, Vector3(10.2, 0, -0.5), Vector3(10.6, 1.09, -1.5))
	await _frames(5)
	check(test.focused.get("title") == "clock", "the clock is in focus")
	await _key(KEY_E)
	await _frames(40)
	check(test.talking.get("title") == "clock", "the clock is examined")
	var still: Vector3 = test.player.position
	await _walk(10)
	check(test.player.position.distance_to(still) < 0.01, "the player stays put while examining")
	for i in 4:
		if not test.talking.is_empty():
			await _pad_button(JOY_BUTTON_A)
	check(test.talking.is_empty(), "examining ends after the last line")
	await _frames(40)
	# Everyone can be talked to and has turned to face the camera.
	for thing: Dictionary in test.things:
		if not thing.has("person"):
			continue
		var at: Vector3 = thing.node.position
		var from := at + Vector3(0, 0, 1.5 if at.z < 0.0 else -1.5)
		_put(test, from, at + Vector3.UP * 1.4)
		await _frames(60)
		check(test.focused.get("title") == thing.title, "%s is in focus" % thing.title)
		var facing: Vector3 = thing.node.global_basis.z
		check(facing.dot((from - at).normalized()) > 0.98, "%s faces the camera" % thing.title)
	# Stick look.
	var yaw: float = test.yaw
	_stick(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(30)
	_stick(JOY_AXIS_RIGHT_X, 0.0)
	check(test.yaw < yaw - 1.0, "the stick turns the view")
	await _close(test)


func _check_panel() -> void:
	var test: Node = await _open("aiming_test")
	var before: float = Tuning.value("aiming/text_speed")
	await _key(KEY_TAB)
	check(test.shell.is_open(), "the panel opens")
	while test.shell._rows[test.shell._selected].label.text != "Motion: slide speed (m/s)":
		await _key(KEY_DOWN)
	await _key(KEY_RIGHT)
	check(is_equal_approx(Tuning.value("aiming/text_speed"), before + 0.05), "an arrow key changes the number")
	await _close(test)
	Tuning.load_values(SCRATCH)
	check(is_equal_approx(Tuning.value("aiming/text_speed"), before + 0.05), "the number is saved")


func check(passed: bool, what: String) -> void:
	if not passed:
		failures += 1
		print("FAILED: ", what)


func _open(scene: String) -> Node:
	var test: Node = load("res://feel_tests/%s.tscn" % scene).instantiate()
	root.add_child(test)
	await _frames(2)
	return test


func _close(test: Node) -> void:
	test.queue_free()
	await _frames(2)


func _aim(test: Node, area: Rect2) -> void:
	# Turning towards the reticle moves the camera, so settle in a few steps.
	for i in 8:
		var centre := area.get_center()
		test.reticle.at = test.camera.unproject_position(test.statement.to_global(Vector3(centre.x, centre.y, 0)))
		test._place_camera()


func _put(test: Node, at: Vector3, looking_at: Vector3) -> void:
	test.player.position = at
	test.player.velocity = Vector3.ZERO
	test._was_at = at
	test._now_at = at
	var way: Vector3 = looking_at - (at + Vector3.UP * Tuning.value("walking/eye_height"))
	test.yaw = atan2(-way.x, -way.z)
	test.pitch = atan2(way.y, Vector2(way.x, way.z).length())


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _until(done: Callable, limit := 1500) -> bool:
	for i in limit:
		if done.call():
			return true
		await process_frame
	return false


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		_press_key(code, pressed)
		await _frames(2)


func _walk(frames: int) -> void:
	_press_key(KEY_W, true)
	await _frames(frames)
	_press_key(KEY_W, false)


func _press_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _pad_button(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(2)


func _stick(axis: JoyAxis, amount: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = amount
	Input.parse_input_event(event)
