extends SceneTree
## Tests that a real mouse reaches every kind of screen. It needs a window, because without one Godot
## skips the step in which a panel can swallow mouse events. Leave the mouse alone while it runs.
## Run: godot --path . -s tests/mouse_check.gd

const CHAPTER := "res://sample_game/chapters/ch1/"
const QUIET := "../ch2_quiet/mock_trial.toml/"
const OURS := 7  # marks the events this test makes up
const MIDDLE := Vector2(640, 360)

var failures := 0
var passed := 0
var player: Control
var _real_before_failure := 0
var _real := 0  # events from the real mouse, which spoil the test


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("This test needs a window; run it without --headless.")
		quit(1)
		return
	_run.call_deferred()


func _run() -> void:
	player = load("res://addons/trial_engine/player.tscn").instantiate()
	player.game_file = "res://sample_game/game.toml"
	root.add_child(player)
	player.Look.transitions = false  # Drive the game from its first playable frame.
	root.window_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouse and event.device != OURS:
			_real += 1
			if failures == 0:
				_real_before_failure += 1)
	player.saves.folder = "user://saves/mouse_check"
	await _frames(5)

	var debate := await _open("trial.toml/time_of_death")
	check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "a debate holds the mouse")
	var at: Vector2 = debate.reticle.at
	await _move(Vector2(80, 30))
	check(debate.reticle.at.distance_to(at + Vector2(80, 30)) < 25.0, "the mouse aims")
	await _click(MIDDLE, MOUSE_BUTTON_WHEEL_DOWN)
	check(debate.loaded == 1, "the wheel changes clue")
	await _click(MIDDLE)
	check(debate._reload > 0.0, "the left button fires")

	# From one mouse screen straight to another.
	for round in 2:
		var walk := await _open("chapter.toml/investigation")
		check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "walking holds the mouse")
		var yaw: float = walk.walker.yaw
		await _move(Vector2(200, 0))
		check(walk.walker.yaw < yaw - 0.2, "the mouse looks around")
	var walk: Control = player.screen
	walk._go("library", "")
	await _frames(60)
	var clock: Vector3 = walk.room.marker("clock").global_position
	walk.walker.place(Transform3D(Basis.IDENTITY, clock + Vector3(0, -clock.y, 1.6)))
	await _frames(10)
	await _click(MIDDLE)
	check(walk.overlay != null, "the left button examines")
	var left: int = walk.overlay._todo.size()
	await _click(MIDDLE)
	await _click(MIDDLE)
	check(walk.overlay._todo.size() < left, "and clicks read on")
	player.pause()
	await _frames(3)
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the pause menu gives the mouse back")
	player._unpause()

	var scene := await _open("trial.toml/opening")
	left = scene._todo.size()
	await _click(MIDDLE)
	await _click(MIDDLE)
	check(scene._todo.size() < left, "clicks advance dialogue")

	var spot := await _open("trial.toml/which_way_back")
	await _click(spot._picture.get_node("library").get_global_rect().get_center())
	check(spot.mistakes == 1, "a click points at a place")

	var question := await _open("trial.toml/who_had_key")
	await _click(question._body.find_children("*", "Button", true, false)[0].get_global_rect().get_center())
	check(question.mistakes == 1, "a click answers a question")

	var person := await _open("trial.toml/name_culprit")
	check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "choosing a person holds the mouse")
	var first: String = person.selected
	for i in 6:
		await _move(Vector2(60, 0))
	check(person.selected != first, "the mouse turns to someone else")
	person.select("jonas")
	await _click(MIDDLE)
	check(person.mistakes == 1, "a click chooses whoever is marked")

	var duel := await _open("trial.toml/cover_duel")
	for i in 400:
		if duel.flying.size() > 0 and duel.flying[0].text.age > 0.8:
			break
		await process_frame
	var phrase: Dictionary = duel.flying[0]
	var mark: Vector2 = duel.target_point(phrase.text)
	await _move(MIDDLE - mark, MIDDLE * 2 - mark)
	check(not duel.aligned(mark), "the sword faces away on the opposite side")
	await _move(mark - MIDDLE, mark)
	check(duel.aligned(mark), "the sword follows an absolute mouse reversal")
	await _click(mark)
	check(phrase.text.broken, "aiming from the center and clicking cuts a phrase")

	var comic := await _open("trial.toml/reconstruction")
	await _click(comic._tray.get_child(0).get_global_rect().get_center())
	check(comic.held != "", "a click picks up a piece")
	await _click(comic._panels.get_child(1).get_global_rect().get_center())
	check(comic.placed.size() == 1, "and another puts it in a panel")

	var ride := await _open(QUIET + "ride")
	check(Input.mouse_mode == Input.MOUSE_MODE_HIDDEN, "driving follows the pointer")
	await _move(Vector2(320,0),Vector2(960,360))
	await _frames(22)
	check(absf(ride.across-2.4)<0.1, "a mouse sweep reaches the right lane")
	await _move(Vector2(500,0),Vector2(1460,360))
	check(absf(ride._goal-2.4)<0.1, "outside motion leaves steering alone")
	await _click(MIDDLE)
	await _frames(22)
	check(absf(ride.across)<0.1, "a click returns the car to center")
	ride.relative_steering = true
	ride.hold_mouse(true)
	check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "relative steering captures the mouse")
	for i in 5:
		await _move(Vector2(50, 0))
	await _frames(30)
	check(ride.across > 1.5, "the mouse steers")

	var blocks := await _open(QUIET + "uncover")
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the blocks give the mouse back")
	var board: Control = blocks.board
	await _click(board.global_position + board.corner() + Vector2(2.5, 1.5) * board.cell_size())
	check(blocks._kind(Vector2i(2, 1)) == -1, "a click clears the block under it")

	var song := await _open(QUIET + "in_time")
	song.time = song.notes[0].time - 0.05
	await _click(song._pads.place_of("l"))
	check(song.combo == 1, "a click on a button keeps time")

	var sides := await _open(QUIET + "sides")
	sides._listening = 0.01
	await _frames(5)
	sides.select("mira")
	await _click(MIDDLE)
	check(sides._answered, "a click lets someone speak")

	await _open("chapter.toml/discovery")
	await _click(MIDDLE)
	await _frames(5)
	check(player.runner.segment_id() == "investigation", "a click skips a film")

	if failures > 0 and _real_before_failure > 0:
		print("The real mouse moved over the window %d times, so run this again without touching it." % _real)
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


func _open(place: String) -> Control:
	player.play_from((CHAPTER + place).simplify_path())
	await _frames(40)
	return player.screen


func _move(by: Vector2, at := MIDDLE) -> void:
	var event := InputEventMouseMotion.new()
	event.device = OURS
	event.position = at
	event.global_position = at
	event.relative = by
	event.screen_relative = by
	Input.parse_input_event(event)
	await _frames(3)


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.device = OURS
		event.position = at
		event.global_position = at
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(3)
