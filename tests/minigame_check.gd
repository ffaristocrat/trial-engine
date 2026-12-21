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
	player.Look.transitions = false  # Drive the game from its first playable frame.
	Options.reset()  # not whatever this computer's player has chosen
	await _frames(3)
	Options.sound_delay = 0.0
	# These tests set the clock by hand, which a song would put right again.
	for stage: Dictionary in player.content.get_named("rhythm", "eight_strokes").stage:
		stage.erase("song")
	await _check_team_debate()
	await _check_scrum_scale()
	await _check_team_voices()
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



## How much of someone a scrum picture shows sets how large it is drawn, and can differ for each direction. A
## status set without scrum pictures keeps the regular ones.
func _check_scrum_scale() -> void:
	var mira: Dictionary = player.content.get_named("character", "mira")
	var jonas: Dictionary = player.content.get_named("character", "jonas")
	var scrum: Array[Dictionary] = [mira.scrum, jonas.scrum]
	mira.scrum = scrum[0].merged({ shows = { left = 0.4, right = 0.7 } })
	jonas.scrum = scrum[1].merged({ shows = { left = 0.3, right = 0.6 } })
	var game: Control = await _open("sides")
	check(is_equal_approx(game.stage.shows("mira"), 0.4) and is_equal_approx(game.stage.shows("mira", true), 0.4), "pictures facing left show what the left value says")
	check(is_equal_approx(game.stage.shows("jonas"), 0.6) and is_equal_approx(game.stage.shows("jonas", true), 0.6), "and those facing right the right one")
	mira.scrum = scrum[0].merged({ shows = 0.8 })
	game = await _open("sides")
	check(is_equal_approx(game.stage.shows("mira"), 0.8) and is_equal_approx(game.stage.shows("mira", true), 0.8), "one value is for every picture")
	jonas.scrum = scrum[1]
	mira.scrum = {}  # found by pose name
	player.play_from(TRIAL + "/sides", { status = { mira = "injured" } })
	await _frames(3)
	game = player.screen
	check(game.stage.picture("mira", "default").resource_path.ends_with("/injured/default.svg"), "the injured set has its own full figure")
	check(game.stage.resting.mira.resource_path.ends_with("/default/scrum_left.png") and "mira" not in game.stage.fallback, "but keeps the regular scrum profile")
	check(game.stage.shows("wren") == game.stage.WAIST_UP, "and anyone else is waist-up")
	mira.scrum = scrum[0]


## Each side is heard for as long as its voice lasts, once the opening is over.
func _check_team_voices() -> void:
	var game: Control = await _open("sides")
	var long: float = load(GAME + "characters/jonas/voice/wind_the_clock_1.wav").get_length()
	check(long > 1.0 and is_equal_approx(game.listen_for, long + game.AFTER_VOICE), "a voiced line is heard while it is said: %.2f s" % game.listen_for)
	var voice: Variant = game.sounds._players.get("voice")
	check(voice == null or not voice.playing, "not during the opening")
	check(await _until(func() -> bool: return game.sounds._players.has("voice") and game.sounds._players.voice.playing, 300), "but straight after it")
	# Sound plays in real time and these tests do not, so only the timing is compared.
	check(await _until(func() -> bool: return not game.is_listening(), 600), "and the player's turn comes once it has been said")
	game.choose("mira")
	long = load(GAME + "characters/mira/voice/wind_the_clock_1_answer.wav").get_length()
	await _frames(2)
	check(is_equal_approx(game.listen_for, long + game.AFTER_VOICE) and game.sounds._players.voice.playing, "the answer is said too")


func _check_team_debate() -> void:
	var game: Control = await _open("sides")
	check(game.stage != null and game.stage.allies == ["wren", "mira"] and game.stage.rivals == ["jonas"], "scrum separates the speakers")
	for actor in ["wren", "mira", "jonas"]:
		check(game.stage.cast[actor].resource_path.ends_with("/scrum.png"), "scrum profile for " + actor)
		check(game.stage.resting[actor] != game.stage.cast[actor], "separate resting profile for " + actor)
	var remaining: float = game._listening
	Input.action_press("trial_hurry")
	await _frames(10)
	check(game.gauges.fast_forward and absf(remaining-game._listening-0.5) < 0.06, "hurry plays the opening at triple speed")
	Input.action_release("trial_hurry")
	check(game.stage.line.get_parsed_text() == "It's bad luck to start it again.", "scrum keeps the full spoken line")
	check(game.is_listening() and game.court.speaker == "jonas", "the other side speaks first")
	check(game._prompt.text == "Jonas Pike: It's bad luck to start it again.", "and can be read: " + game._prompt.text)
	game.choose("mira")
	check(game.is_listening() and game.mistakes == 0, "nobody answers before they have finished")
	check(await _until(func() -> bool: return not game.is_listening(), 300), "then it is the player's turn")
	check(game.people() == ["wren", "mira"], "only the player's side can be chosen")
	var before: float = game.time_left
	Input.action_press("trial_hurry")
	await _frames(12)
	Input.action_release("trial_hurry")
	check(not game.gauges.fast_forward and absf(before-game.time_left-0.2)<0.04, "hurry stops at selection")
	game.select("mira")
	check(game._selector.title == "Mira Voss: Luck / log", "the marker shows what each can say: " + game._selector.title)
	await _frames(40)
	check(game._selector.visible and absf(game._selector.at.x - game.size.x / 2) < 60, "and stands over them")
	game.select("wren")
	await _press("ui_accept")
	check(game.mistakes == 1 and game.clash == 0, "the wrong person is a mistake")
	game.step(1)
	await _press("ui_accept")
	check(game.stage.answering and game.stage.speaker == "mira", "the responder takes the other side")
	check(game._answered and game._prompt.text.begins_with("Mira Voss"), "the right one is heard")
	await _frames(30)
	await _press("ui_accept")
	check(game.clash == 1 and game.is_listening(), "a press moves on to the next clash")
	game._listening = 0.01
	await _frames(3)
	check(game.offers("mira") == ["log"], "what has been said is gone")
	check(game.stage.profile("jonas", "left", true) == game.stage.cast.jonas and game.stage.mirror.jonas[true], "the other side can use a mirrored speaking profile")
	check(game.stage.profile("jonas", "left", false) == game.stage.resting.jonas and game.stage.mirror.jonas[false], "the other side can use a mirrored resting profile")
	game.time_left = 0.02
	check(await _until(func() -> bool: return not player.screen.has_method("offers"), 200), "running out of time loses")
	player.play_from(TRIAL + "/sides", {status={odell="dead"}})
	await _frames(3)
	game = player.screen
	check(game.stage.memorials.odell.resource_path.ends_with("/dead.png") and "odell" not in game.stage.order, "a death portrait stays at the podium")
	for who: String in ["mira", "wren", "mira"]:
		game._listening = 0.01
		await _frames(3)
		game.choose(who)
		game._listening = 0.01
		await _frames(3)
	check(game.stage.order == ["mira", "wren"], "the player takes the final panel")
	for who in game.stage.order:
		check(game.stage.counters[who].resource_path.ends_with("/counter.png"), "dedicated counter art for " + who)
	check(game.stage.entrance(1) > game.stage.SLAM, "the first panel lands before the player enters")
	check(game.stage.won and not game.stage.line.visible, "the team takes the screen after the final reply")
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
	check(game.court == null and game._arena.performer != null, "rhythm uses the dedicated performer outside court")
	check(game._arena.hall.camera.current and game._arena.hall.distance > 0, "3D hallway has an active camera")
	check(game._arena.performer.resource_path.ends_with("clockwork.png") and game._pads.portrait != null, "attack and rebuttal illustrations loaded")
	check(game.notes[0].word == "One for" and game.notes[1].word == "the ferry.", "bar text is distributed over the targets")
	check(game.notes[0].at != game.notes[1].at and game._pads.letters.l == "A", "separate targets display compact default bindings")
	var solo: Texture2D = game._arena.performer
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
	check(game._arena.hall.camera.position.z < 0, "successful notes advance the camera")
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
	check(game._arena.level == 1 and game._arena.performer == solo, "the faster song keeps the same solo illustration")
	_play_stage(game)
	await _until(func() -> bool: return game.stage == 2, 200)
	_play_stage(game)
	check(await _until(func() -> bool: return game.assembling, 200) and game.opponent_health == 0.0, "three stages wear the opponent out")
	check(game._arena.level == 2 and game._arena.finale, "the final answer stays at the clock")
	check(is_equal_approx(game._arena.hall.camera.position.z, -game._arena.hall.distance), "the final stage stops at the far wall")
	# The four pieces. A wrong one lets the opponent recover.
	check(game._pads.pieces.size() == 4 and game._slots.text == "___  ___  ___  ___", "four pieces, one on each button")
	for direction: String in game._pads.pieces:
		var target: Vector2 = game._pads.place_of(direction)
		check(game._pads.button_at(target) == direction, "clickable answer at " + direction)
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
	check(game.options().size() == 3 and "A page" in game.options(), "answers and decoys are mixed")
	var tokens: Array = game.things.filter(func(t: Dictionary) -> bool: return t.kind == "cube")
	check(tokens.size() >= 4, "the approach is populated before the first turn")
	check(tokens[0].x == tokens[1].x and tokens[1].x == tokens[2].x and absf(tokens[3].x-tokens[2].x) > 4, "opening triple leads into an opposite-side pickup")
	for i in range(1,tokens.size()):
		check(is_equal_approx(tokens[i].at-tokens[i-1].at,game._gaps[i]), "pickup rows follow the route timing")
	# Compare a full lane change, an off-window event and a small correction.
	var motion := InputEventMouseMotion.new()
	motion.position = game.size * Vector2(.75,.5)
	game._unhandled_input(motion)
	await _frames(18)
	check(absf(game.across-2.4)<.1, "pointer reaches the intended lane in 300ms")
	motion.position = game.size * Vector2(1.2,.5)
	game._unhandled_input(motion)
	check(is_equal_approx(game._goal,2.4), "outside motion does not pull the car to the shoulder")
	motion.position = game.size * Vector2(.505,.5)
	game._unhandled_input(motion)
	await _frames(18)
	check(absf(game.across)<.1, "small offsets settle in the center")
	Input.action_press("trial_right")
	await _frames(60)
	Input.action_release("trial_right")
	check(game.across > 2.5 and game.across <= game.WIDTH, "the car steers, and stays on the road: %.1f" % game.across)
	check(game.speed < game.cruise*.75, "riding the rail limits speed")
	game._goal = 2.4
	# A thing on the road is met only by driving into it.
	for thing: Dictionary in game.things.duplicate():
		game._remove(thing)
	game._next_row = INF
	game.mistakes = 0
	game._safe = 0.0
	var sedan: Node3D = game._traffic()
	game._put(sedan, "traffic", -2.4, 0.65, 40.0)
	await _frames(2)
	var start_z := sedan.position.z
	var start_distance: float = game._driven
	await _frames(8)
	var approach := sedan.position.z - start_z
	check(approach > 0 and approach < game._driven - start_distance, "traffic travels forward more slowly than the player")
	await _frames(80)
	check(game.mistakes == 0 and is_equal_approx(game.speed,game.cruise), "leaving the rail restores cruising speed")
	game._put(game._traffic(), "traffic", 2.4, 0.65, 40.0)
	await _frames(60)
	check(game.mistakes == 1 and game.speed < game.cruise*.6, "traffic impact brakes the car")
	await _frames(40)
	var label := Label3D.new()
	game._put(label, "cube", 2.4, 0.4, 40.0)
	game._put(game._traffic(), "traffic", 0.0, 0.65, 40.0)
	game._goal = 1.32
	game._safe = 0.0
	var before: int = game.collected
	await _frames(60)
	check(game.mistakes == 1, "a successful pickup cannot also hit an adjacent car")
	check(game.speed > game.cruise, "a pickup accelerates the car")
	await _frames(35)
	check(is_equal_approx(game.speed,game.cruise), "the pickup boost settles back to cruise")
	check(game.collected == before + 1 and game._question.text.replace("_", "").replace(" ", "").length() > 0, "a cube fills in part of the question: " + game._question.text)
	for leg in 3:
		check(game.required_letters == 21, "all question lengths require 21 cubes")
		var duration := 0.0
		for i in game.required_letters:
			var gap: float = game._gaps[i] / game.cruise
			duration += gap
			if i > 0:
				var travel: float = absf(game._lane(i) - game._lane(i-1)) * 2.4
				check(gap / 1.12 > travel / game.STEER + .12, "keyboard can reach every lane at boost speed")
		check(absf(duration - 20.0) < .01, "a clean run targets twenty seconds per question")
		check(game.stage == leg and game.biome == leg, "each checkpoint leaves the Strip for its collection scenery")
		if leg > 0:
			check(game.signs.size() == 4 and game.things.is_empty(), "four next-question signs lead into a clear stretch")
			var sign: Node3D = game.signs[0]
			var z := sign.position.z
			await _frames(22)
			check(not sign.visible and sign.position.z == z, "no signs while leaving the Strip")
			check(await _until(func() -> bool: return sign.visible, 150), "next question sign appears in the new area")
			check(not game._sets[game.Roadside.STRIP].visible and sign.position.z > z and game.things.is_empty(), "signs approach only after the Strip has cleared")
			check(await _until(func() -> bool: return game.signs.is_empty() and not game.things.is_empty(), 300), "the next stretch fills after the signs")
		if leg == 2:
			await _frames(2)
			var cube: Dictionary = game.things.filter(func(t: Dictionary) -> bool: return t.kind == "cube")[0]
			var before_x: float = cube.node.position.x
			await _frames(15)
			check(not is_equal_approx(before_x,cube.node.position.x), "coastal cubes move laterally")
		if leg > 0:
			# Follow each upcoming lane with a mouse event after 200 ms of reaction time.
			for pickup in game.required_letters:
				await _frames(12)
				motion.position = game.size * Vector2(.25 + .25 * game._lane(pickup),.5)
				game._unhandled_input(motion)
				if not await _until(func() -> bool: return game.collected > pickup, 160):
					check(false, "mouse missed pickup %d" % pickup)
					break
			check(game.gates_open, "mouse steering clears route %d" % leg)
		while not game.gates_open:
			game.collect()
		if leg > 0:
			check(game.things.is_empty() and not game.dash.bolts.is_empty(), "bolts replace the remaining road objects immediately")
			await _frames(14)
			check(game.lift_time > 0 and game.things.is_empty(), "gates wait until the light clears")
		check(game.biome == game.Roadside.STRIP and game.stage == leg, "each answer uses the Strip without changing the question number")
		check(game._question.text == game.question(), "all cubes reveal the full question")
		check(await _until(func() -> bool: return game.things.size() == 3 and game.things[0].kind == "gate", 900), "the gates come, one per answer")
		var answer: String = ["A page","Winter","greenhouse"][leg]
		if leg == 0:
			var mistakes: int = game.mistakes
			game.pass_gate("A glove")
			check(game.mistakes == mistakes+1 and game.history.is_empty(), "a wrong gate stays out of the recap")
		for gate in game.things:
			if gate.answer == answer:
				game._goal = gate.x
		check(await _until(func() -> bool: return game.history.size() > leg, 900), "the right gate advances the drive")
		check(game.history[leg].answer == answer, "the recap preserves the correct answer")
	check(game.summary and not game._over and game.history[2].question == "Where was the page cut out?", "the recap waits for confirmation")
	await _press("ui_accept")
	check(await _until(func() -> bool: return player.runner.segment_id() == "sides", 200), "and the trial goes on")


func _check_blocks() -> void:
	var game: Control = await _open("uncover")
	check(game.board.columns == 22 and game.board.rows == 11 and game.board.cells.size() == 242 and game._kinds == 3 and game.cleared() == 0.0, "the board is full")
	# A small board whose outcome is known: clear the middle pair and its neighbours change.
	game.board.columns = 4
	game.board.rows = 2
	game.board.cells = [0, 1, 1, 2, 2, 0, 2, 2]
	check(game.group_at(Vector2i(1, 0)).size() == 2 and game.group_at(Vector2i(0, 0)).size() == 1, "joined blocks of a kind are a group")
	game.clear(Vector2i(1, 0))
	check(game.board.cells == [1, -1, -1, 0, 2, 1, 0, 2], "they go, and the blocks beside them change: %s" % [game.board.cells])
	var left: float = game.time_left
	game.clear(Vector2i(0, 0))
	check(game.board.cells[0] == -1 and left - game.time_left >= 3.9, "a single block can be broken, for time")
	# Thin strokes count even when they miss the cell center. Empty corners
	# and the hollow center of the shape are neither blockers nor targets.
	var sprite := Image.create_empty(40, 24, false, Image.FORMAT_RGBA8)
	sprite.fill_rect(Rect2i(0, 0, 40, 1), Color.WHITE)
	sprite.fill_rect(Rect2i(39, 0, 1, 24), Color.WHITE)
	game.board.columns = 8
	game.board.rows = 7
	game.board.cells.resize(56)
	game.board.cells.fill(1)
	game.board.bury([ImageTexture.create_from_image(sprite)])
	var origin: Vector2i = game.board.areas[0].position
	check(game.board.footprints[0].size() == 7, "five wide by three high L-shaped footprint")
	for tile: Vector2i in game.board.footprints[0]:
		game._change(tile, -1)
	check(game.board.exposed(0) and game.cleared() < 0.2, "transparent and letterboxed tiles never block exposure")
	check(game.board.object_at(origin) == -1 and game.board.object_at(origin + Vector2i(1, 2)) == -1, "transparent space cannot present evidence")
	# The answer requires both complete exposure and a separate selection.
	game = await _open("uncover")
	var answer: Array = game.board.footprints[0]
	game.board.cells.fill(-1)
	game.board.cells[answer[0].y * game.board.columns + answer[0].x] = 1
	game.clear(answer.back())
	check(not game._over and not game.board.exposed(0), "partial evidence is locked")
	game.clear(answer.front())
	check(game.board.exposed(0) and not game._over, "empty board awaits selection")
	game.clear(game.board.footprints[1][0])
	await _frames(2)
	check(not game._over and game.mistakes == 1 and game._notice.visible, "a decoy shows a mistake")
	game.clear(answer.front())
	check(game._over and not game._notice.visible, "success dismisses the mistake immediately")
	await _frames(2)
	check(not game._notice.visible, "the mistake stays hidden during the reveal")
	for i in 5:
		game = await _open("uncover")
		answer = game.board.footprints[0]
		for tile: Vector2i in answer:
			if game._kind(tile) >= 0:
				game.clear(tile)
		check(game.board.exposed(0) and not game._over, "uncovering alone never wins")
		game.clear(answer.front())
		check(game._over, "presenting the uncovered answer wins")
	check(game._prompt.text == "A page from last winter's log.", "and what was hidden is named")
	check(await _until(func() -> bool: return player.runner.segment_id() == "ride", 300), "the trial goes on")
