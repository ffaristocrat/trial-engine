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
	await _frames(3)
	Options.sound_delay = 0.0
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


func _check_rhythm() -> void:
	var notes := Rhythm.lay_out(["x . o .", "x.xo.xo."], 0.5, 1.0)
	check(notes.map(func(note: Dictionary) -> float: return note.time) == [1.0, 2.0, 3.0, 3.5, 3.75, 4.25, 4.5], "bars are laid out evenly: %s" % [notes.map(func(note: Dictionary) -> float: return note.time)])
	var game: Control = await _open("in_time")
	check(game.time < -2.0, "four beats are counted in")
	# The clock keeps real time.
	var from: float = game.time
	await _frames(60)
	check(absf(game.time - from - 1.0) < 0.05, "the clock runs true")
	# Play it all in time, with real presses.
	for note: Dictionary in game.notes:
		await _until(func() -> bool: return game.time >= note.time - 0.02, 600)
		await _press("trial_fire" if note.kind == "x" else "trial_absorb")
	check(game.misses == 0 and game.combo == game.notes.size(), "every note can be hit: %d missed, %d in a row of %d" % [game.misses, game.combo, game.notes.size()])
	check(await _until(func() -> bool: return game.last_phrase != null, 600), "then comes the last phrase")
	game.choose(1)
	game.answer_last_phrase()
	check(game.mistakes == 1, "which needs the right clue")
	game.choose(1)
	game.answer_last_phrase()
	check(await _until(func() -> bool: return player.runner.segment_id() != "in_time", 200), "and wins")
	# Missing and wrong buttons.
	game = await _open("in_time")
	game.time = game.notes[0].time
	game.press("o")
	check(game.misses == 1 and game.combo == 0, "the wrong button is a miss")
	game.time = game.notes[1].time + 0.5
	await _frames(2)
	check(game.misses == 2 and game.mistakes == 0, "so is no button at all")
	game.time = game.notes[6].time + 0.3
	await _frames(2)
	check(game.mistakes == 1 and game.health() == 4, "five misses cost one health")
	# The player's sound delay moves the judging.
	Options.sound_delay = 0.2
	var next: Dictionary = game.notes.filter(func(note: Dictionary) -> bool: return not note.judged)[0]
	game.time = next.time + 0.2
	game.press(next.kind)
	check(next.judged and game.combo == 1 and game._verdict.text.begins_with("Perfect"), "a late sound is allowed for")
	Options.sound_delay = 0.0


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
