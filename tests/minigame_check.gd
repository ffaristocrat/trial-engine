extends SceneTree
## Tests the last four minigames of phase 4 without a display: team debate, rhythm, driving and blocks.
## Run: godot --headless --path . --fixed-fps 60 -s tests/minigame_check.gd

const GAME := "res://sample_game/"
const TRIAL := GAME + "chapters/ch2_quiet/mock_trial.toml"
const Rhythm := preload("res://addons/trial_engine/segments/rhythm/rhythm.gd")
const Options := preload("res://addons/trial_engine/ui/options.gd")
const Calibrate := preload("res://addons/trial_engine/ui/calibrate.gd")

var failures := 0
var passed := 0
var player: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	player = load("res://addons/trial_engine/player.tscn").instantiate()
	player.game_file = GAME + "game.toml"
	root.add_child(player)
	Options.reset()  # not whatever this computer's player has chosen
	await _frames(3)
	Options.sound_delay = 0.0
	# These tests set the clock by hand, which a song would put right again.
	for stage: Dictionary in player.content.get_named("rhythm", "eight_strokes").stage:
		stage.erase("song")
	await _check_team_debate()
	await _check_rhythm()
	await _check_calibration()
	await _check_drive()
	await _check_blocks()
	player.queue_free()
	await _frames(3)
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "nothing is left behind")
	print("%d passed, %d failed" % [passed, failures])
	quit(1 if failures else 0)


func check(good: bool, what: String) -> void:
	if good:
		passed += 1
	else:
		failures += 1
		print("FAILED: ", what)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _until(done: Callable, frames := 2500) -> bool:
	for i in frames:
		if done.call():
			return true
		await process_frame
	return false


func _press(action: String) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(1)


func _open(segment: String) -> Control:
	check(player.play_from(TRIAL + "/" + segment), "%s opens" % segment)
	await _frames(3)
	return player.screen


func _check_team_debate() -> void:
	var game: Control = await _open("sides")
	check(game.is_listening() and game.court.speaker == "jonas", "the other side speaks first")
	check(game._prompt.text == "Jonas Pike: It's bad luck to start it again.", "and can be read: " + game._prompt.text)
	game.choose("mira")
	check(game.is_listening() and game.mistakes == 0, "nobody answers before they have finished")
	check(await _until(func() -> bool: return not game.is_listening(), 300), "then it is the player's turn")
	check(game.people() == ["wren", "mira"], "only the player's side can be chosen")
	game.select("mira")
	check(game._selector.title == "Mira Voss: Luck / log", "the marker shows what each can say: " + game._selector.title)
	await _frames(40)
	check(game._selector.visible and absf(game._selector.at.x - game.size.x / 2) < 60, "and stands over them")
	game.select("wren")
	await _press("ui_accept")
	check(game.mistakes == 1 and game.clash == 0, "the wrong person is a mistake")
	game.step(1)
	await _press("ui_accept")
	check(game._answered and game._prompt.text.begins_with("Mira Voss"), "the right one is heard")
	await _frames(30)
	await _press("ui_accept")
	check(game.clash == 1 and game.is_listening(), "a press moves on to the next clash")
	game._listening = 0.01
	await _frames(3)
	check(game.offers("mira") == ["log"], "what has been said is gone")
	game.time_left = 0.02
	check(await _until(func() -> bool: return not player.screen.has_method("offers"), 200), "running out of time loses")
	game = await _open("sides")
	for who: String in ["mira", "wren", "mira"]:
		game._listening = 0.01
		await _frames(3)
		game.choose(who)
		game._listening = 0.01
		await _frames(3)
	check(await _until(func() -> bool: return player.runner.segment_id() == "in_time", 200), "answering every clash wins")


## Plays a stage perfectly until it ends, or until `until` holds, by moving the clock to each beat.
func _play_stage(game: Control, until := Callable()) -> void:
	var from: int = game.stage
	for i in 400:
		if game._over or game.assembling or game.stage != from or game._hold > 0.0 or (until.is_valid() and until.call()):
			return
		var waiting: Array = game.notes.filter(func(note: Dictionary) -> bool: return not note.done)
		if waiting.is_empty():
			game._add_pass()
			continue
		var note: Dictionary = waiting[0]
		game.time = note.time + Options.sound_delay
		if note.kind == "*":
			for j in note.need:
				game.press("l" if j % 2 == 0 else "r")
		else:
			game.press(note.kind)
			if note.end > note.time:
				game.time = note.end + 0.001 + Options.sound_delay
				game._judge_passed()
			game.release(note.kind)


func _order_of(game: Control) -> Array:
	var out := ["", "", "", ""]
	for button: String in game.order:
		out[game.order[button]] = button
	return out


func _check_rhythm() -> void:
	var notes := Rhythm.lay_out(["l . r -", "* - . d . . . ."], 0.5, 1.0, 4.0)
	check(notes.map(func(note: Dictionary) -> String: return note.kind) == ["l", "r", "*", "d"] and notes.map(func(note: Dictionary) -> float: return note.time) == [1.0, 2.0, 3.0, 3.75], "bars are laid out evenly")
	check(notes[0].end == 1.0 and notes[1].end == 3.0 and notes[2].end == 3.5 and notes[2].need == 2, "holds and mashes have a length: %s" % [notes[1]])
	var game: Control = await _open("in_time")
	check(game.stage == 0 and game.time < -2.0 and game._data.stage.size() == 3, "the first of three stages counts in")
	var from: float = game.time
	await _frames(60)
	check(absf(game.time - from - 1.0) < 0.05, "the clock runs true")
	# The first bars in real time, with real presses: taps, then a hold.
	for note: Dictionary in game.notes.slice(0, 6):
		await _until(func() -> bool: return game.time >= note.time - 0.02, 600)
		var action: String = "trial_beat_" + { l = "left", d = "down", u = "up", r = "right" }[note.kind]
		Input.parse_input_event(_button(action, true))
		if note.end > note.time:
			await _frames(5)
			check(note.started and not note.done, "a hold has to be held")
			await _until(func() -> bool: return game.time >= note.end - 0.03, 600)
		else:
			await _frames(1)
		Input.parse_input_event(_button(action, false))
		await _frames(2)
	check(game.combo == 6 and game.misses == 0, "taps and holds can be hit in time: %d, missed %d" % [game.combo, game.misses])
	check(game.opponent_health < 0.8 and game.opponent_health > 0.6, "each wears the opponent down: %.2f" % game.opponent_health)
	# The stage ends at its share, and the next is faster.
	var slow: float = game._beat
	_play_stage(game)
	check(is_equal_approx(game.opponent_health, 2.0 / 3.0), "a stage takes its share and no more")
	check(await _until(func() -> bool: return game.stage == 1, 200) and game._beat < slow, "the next stage is faster")
	# A wrong button, no button, and letting go too soon.
	game.time = game.notes[0].time
	game.press("u")
	check(game.misses == 1 and game.combo == 0, "the wrong button is a miss")
	game.time = game.notes[1].time + 0.3
	game._judge_passed()
	check(game.misses == 2, "so is no button at all")
	for note: Dictionary in game.notes.slice(2, 4):
		note.done = true
	game.time = game.notes[4].time
	game.press("u")
	game.time += 0.2
	game.release("u")
	check(game.misses == 3 and game.notes[4].done, "and letting go of a hold too soon")
	for note: Dictionary in game.notes.slice(5, 9):
		note.done = true
	# Mashing takes any button.
	var mash: Dictionary = game.notes[9]
	check(mash.kind == "*" and mash.need >= 8, "a mash wants many presses: %d" % mash.need)
	game.time = mash.time + 0.1
	for i in mash.need:
		game.press(["l", "d", "u", "r"][i % 4])
	check(mash.done and game.combo == 1, "any buttons will do for mashing")
	# A stage that is not won goes on, and the first beat of the next pass can be hit early.
	await _until(func() -> bool: return game._passes == 2, 60)
	var next: Dictionary = game.notes.filter(func(note: Dictionary) -> bool: return not note.done)[0]
	check(game._passes == 2 and absf(next.time - game._length - game._offset) < 0.001, "the stage repeats while the opponent holds out")
	game.time = next.time - 0.05
	game.press(next.kind)
	check(next.done and game.combo == 2, "without losing a beat at the join")
	# Fever.
	game.start_fever()
	check(not game.in_fever(), "fever has to be earned")
	game.fever = 1.0
	await _press("trial_fever")
	check(game.in_fever(), "and is then a button away")
	next = game.notes.filter(func(note: Dictionary) -> bool: return not note.done)[0]
	game.time = next.time + 0.1
	game.press("u" if next.kind != "u" else "d")
	check(next.done and game._verdict.text.begins_with("Perfect"), "in fever, any button is right")
	game.fever_left = 0.01
	await _frames(3)
	check(not game.in_fever(), "and it runs out")
	_play_stage(game)
	await _until(func() -> bool: return game.stage == 2, 200)
	_play_stage(game)
	check(await _until(func() -> bool: return game.assembling, 200) and game.opponent_health == 0.0, "three stages wear the opponent out")
	# The four pieces. A wrong one lets the opponent recover.
	check(game._pads.pieces.size() == 4 and game._slots.text == "___  ___  ___  ___", "four pieces, one on each button")
	var right := _order_of(game)
	var mistakes: int = game.mistakes
	game.press(right[0])
	check(game.placed == 1 and game._slots.text.begins_with("the only"), "the first piece goes in")
	game.press(right[2])
	check(not game.assembling and is_equal_approx(game.opponent_health, 0.25) and game.mistakes == mistakes + 1, "a wrong order fails, and the opponent recovers")
	check(await _until(func() -> bool: return game.stage == 2 and not game.assembling and game.notes.size() > 0, 200), "the last stage has to be played again")
	_play_stage(game)
	await _until(func() -> bool: return game.assembling, 200)
	game.time_left = 0.01
	await _frames(3)
	check(not game.assembling and not game._over and game.opponent_health > 0.2, "so does running out of time")
	await _until(func() -> bool: return game.notes.size() > 0, 200)
	_play_stage(game)
	await _until(func() -> bool: return game.assembling, 200)
	for button: String in _order_of(game):
		game.press(button)
	check(game._over and game._banner.text == "Library Key", "the right order makes the clue")
	check(await _until(func() -> bool: return player.runner.segment_id() != "in_time", 200), "and wins")
	# Misses cost the player, and the sound delay moves the judging.
	game = await _open("in_time")
	for i in 5:
		game._miss()
	check(game.mistakes == 1 and game.health() == 4, "five misses cost one health")
	check(not game.can_open_handbook(), "the top button keeps time instead of opening the handbook")
	Options.sound_delay = 0.2
	game.time = game.notes[0].time + 0.2
	game.press("l")
	check(game.notes[0].done and game._verdict.text.begins_with("Perfect"), "a late sound is allowed for")
	Options.sound_delay = 0.0


func _button(action: String, pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _check_calibration() -> void:
	var page := Calibrate.new()
	page.setup(player.content)
	root.add_child(page)
	var found := [-9.0]
	page.done.connect(func(seconds: float) -> void: found[0] = seconds)
	page.set_process(false)
	for i in 12:
		page._time = (i + 1) * 0.6 + (0.08 if i != 4 else -0.25)
		page.tap()
	check(absf(found[0] - 0.08) < 0.001, "tapping along finds the delay, whatever one wild tap says: %s" % found[0])
	page.queue_free()
	await _frames(2)


func _check_drive() -> void:
	var game: Control = await _open("ride")
	check(game.court == null and game._question.text.replace(" ", "").replace("_", "") == "", "the question is hidden at first")
	check(game.options().size() == 3 and "greenhouse" in game.options(), "answers and decoys are mixed")
	# Steering.
	Input.action_press("trial_right")
	await _frames(60)
	Input.action_release("trial_right")
	check(game.across > 2.5 and game.across <= game.WIDTH, "the car steers, and stays on the road: %.1f" % game.across)
	# A thing on the road is met only by driving into it.
	for thing: Dictionary in game.things.duplicate():
		game._remove(thing)
	game._next_row = INF
	game.mistakes = 0
	game._safe = 0.0
	game._put(game._box(Vector3.ONE, Vector3.ZERO, Color.RED), "block", -2.4, 0.65, 10.0)
	await _frames(90)
	check(game.mistakes == 0, "a block in another lane is passed")
	game._put(game._box(Vector3.ONE, Vector3.ZERO, Color.RED), "block", 2.4, 0.65, 10.0)
	await _frames(60)
	check(game.mistakes == 1, "one in the way is a crash")
	var label := Label3D.new()
	game._put(label, "letter", 2.4, 0.4, 10.0)
	var before: int = game.collected
	await _frames(60)
	check(game.collected == before + 1 and game._question.text.replace("_", "").replace(" ", "").length() > 0, "a letter fills in part of the question: " + game._question.text)
	while not game.gates_open:
		game.collect()
	check(game._question.text == "Where was the page cut out?", "enough letters show all of it")
	check(await _until(func() -> bool: return game.things.size() == 3 and game.things[0].kind == "gate", 900), "then the gates come, one for each answer")
	# Drive through a wrong one, then the right one.
	for wanted: bool in [false, true]:
		await _until(func() -> bool: return game.things.size() == 3, 900)
		var gate: Dictionary = game.things.filter(func(thing: Dictionary) -> bool: return (thing.answer == "greenhouse") == wanted)[0]
		game._goal = clampf(gate.x, -game.WIDTH, game.WIDTH)
		var mistakes: int = game.mistakes
		await _until(func() -> bool: return game._over or game.mistakes > mistakes, 900)
		check(game._over == wanted, "the %s gate %s" % ["right" if wanted else "wrong", "answers it" if wanted else "is a mistake, and the gates come again"])
	check(await _until(func() -> bool: return player.runner.segment_id() == "sides", 200), "and the trial goes on")


func _check_blocks() -> void:
	var game: Control = await _open("uncover")
	check(game.board.cells.size() == 60 and game.cleared() == 0.0, "the board is full")
	# A small board whose outcome is known: clear the middle pair and its neighbours change.
	game.board.columns = 4
	game.board.rows = 2
	game.board.cells = [0, 1, 1, 2, 3, 0, 2, 3]
	check(game.group_at(Vector2i(1, 0)).size() == 2 and game.group_at(Vector2i(0, 0)).size() == 1, "joined blocks of a kind are a group")
	game.clear(Vector2i(1, 0))
	check(game.board.cells == [1, -1, -1, 3, 3, 1, 3, 3], "they go, and the blocks beside them change: %s" % [game.board.cells])
	var left: float = game.time_left
	game.clear(Vector2i(0, 0))
	check(game.board.cells[0] == -1 and left - game.time_left >= 3.9, "a single block can be broken, for time")
	# Any full board can be finished.
	for i in 5:
		game = await _open("uncover")
		while not game._over:
			var best := Vector2i(-1, -1)
			for j: int in game.board.cells.size():
				var at := Vector2i(j % game.board.columns, j / game.board.columns)
				if game.board.cells[j] >= 0 and (best.x < 0 or game.group_at(at).size() > game.group_at(best).size()):
					best = at
			game.clear(best)
		check(game.time_left > 40.0 and game.cleared() == 1.0, "a board can be cleared in time: %.0f seconds left" % game.time_left)
	check(game._prompt.text == "A page from last winter's log.", "and what was hidden is named")
	check(await _until(func() -> bool: return player.runner.segment_id() == "ride", 300), "the trial goes on")
