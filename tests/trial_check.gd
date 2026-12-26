extends SceneTree
## Tests phase 3 without a display: debates with real aiming, questions, skills, the vote and the comic.
## Run: godot --headless --path . --fixed-fps 60 -s tests/trial_check.gd

const GAME := "res://sample_game/"
const TRIAL := GAME + "chapters/ch1/trial.toml"
const DEBATE := GAME + "chapters/ch1/debates/time_of_death.toml"
const TextStyle := preload("res://addons/trial_engine/trial/text_style.gd")
const Motion := preload("res://addons/trial_engine/trial/motion.gd")
const Settings := preload("res://addons/trial_engine/trial/settings.gd")
const Options := preload("res://addons/trial_engine/ui/options.gd")

var failures := 0
var passed := 0
var player: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(5)
	player = load("res://addons/trial_engine/player.tscn").instantiate()
	player.game_file = GAME + "game.toml"
	root.add_child(player)
	Options.reset()  # not whatever this computer's player has chosen
	player.saves.folder = "user://saves/trial_check"
	await _frames(3)
	_check_logos()
	await _check_transitions()
	player.Look.transitions = false  # Remaining tests start on the first playable frame.
	_check_styles()
	_check_settings()
	await _check_debate()
	await _check_lanes()
	await _check_crossfire()
	await _check_lie_and_absorb()
	await _check_losing()
	await _check_court_scene()
	await _check_voices()
	await _check_marked_pictures()
	await _check_questions()
	await _check_word()
	await _check_duel()
	await _check_vote()
	await _check_comic()
	await _check_loadout()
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


func _action(name: String) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = name
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(2)


func _open(segment: String, changes := {}, edits := {}) -> Control:
	if not edits.is_empty():
		var content: RefCounted = player.content.get_script().new()
		content.open(GAME + "game.toml", edits)
		player.content = content
	check(player.play_from(TRIAL + "/" + segment, changes), "%s opens" % segment)
	await _frames(3)
	return player.screen


func _statement(debate: Control, index: int) -> Dictionary:
	for statement: Dictionary in debate.flying:
		if statement.index == index and not statement.text.broken:
			return statement
	return {}


## Waits until a statement is half way through, then aims at the middle of a target.
func _aim(debate: Control, index: int, target: String) -> Dictionary:
	await _until(func() -> bool:
		var now := _statement(debate, index)
		return not now.is_empty() and now.text.age > now.text.lifetime * 0.45)
	var statement := _statement(debate, index)
	if statement.is_empty():
		check(false, "statement %d flies" % index)
		return {}
	var letters: Array = statement.text.areas.filter(func(area: Dictionary) -> bool: return area.target == target)
	var rect: Rect2 = letters[letters.size() / 2].rect
	for i in 10:
		debate.reticle.at = debate._camera.unproject_position(statement.text.to_global(Vector3(rect.get_center().x, rect.get_center().y, 0)))
		debate.court.lean = (debate.reticle.at / debate.size - Vector2(0.5, 0.5)) * 2.0
		debate.court._place_camera()
	return statement


func _load_clue(debate: Control, clue: String) -> void:
	for i in debate.ammo.size():
		if debate.ammo[i].clue == clue:
			debate.loaded = i
			if "lying" in debate:
				debate.lying = false
			debate.show_ammo()


func _check_styles() -> void:
	var content: RefCounted = player.content.get_script().new()
	content.open(GAME + "game.toml", { GAME + "styles.toml": """
[style.default]
color = "white"
[style.shout]
size = 1.5
[motion.default]
use = "slide"
angle = 6
[motion.slam]
enter = "spring"
travel = "none"
exit = "dash"
[timing]
average_line = 4.0
""" })
	var styles := TextStyle.new(content)
	var look := styles.look([{ color = "red" }, "shout", { size = 2.0 }])
	check(look.color == "red" and look.size == 2.0, "levels add up, and the last wins")
	check(styles.look([null, null, null]).color == "white", "levels may be missing")
	var said: Node3D = preload("res://addons/trial_engine/trial/statement.gd").new()
	said.motion = styles.motion([], "left")
	said.build("[a]Plain[/a] words", styles.look([]), styles, [])
	check(said._words.all(func(word: Dictionary) -> bool: return word.drop != null and word.drop.modulate.v < 0.1), "every word has an ink drop under it")
	said.free()
	said = preload("res://addons/trial_engine/trial/statement.gd").new()
	said.motion = styles.motion([], "left")
	said.build("Plain words", styles.look([{ drop = "none" }]), styles, [])
	check(said._words.all(func(word: Dictionary) -> bool: return word.drop == null), "a style can leave the drop out")
	said.free()
	check(TextStyle.color(styles.look(["noise"]).color) == player.Look.noise, "noise has a built-in style, in the colour of a lie")
	var motion := styles.motion(["dash", { angle = 20 }], "left")
	check(motion.enter == "dash" and motion.travel == "drift" and motion.angle == 20 and motion.from == "left", "a change of one setting keeps the motion")
	motion = styles.motion([{ from = "top" }, "slam"], "left")
	check(motion.enter == "spring" and motion.exit == "dash" and motion.travel == "none" and motion.from == "top", "a game's own motion is made of parts")
	motion = styles.motion(["slam", "zoom"], "left")
	check(motion.enter == "zoom" and motion.exit == "zoom", "a later motion replaces an earlier one")
	motion = styles.motion(["spin", { use = "spin", exit = "dash" }], "left")
	check(motion.enter == "spin" and motion.exit == "dash", "parts can be mixed")
	check(is_equal_approx(styles.time_for("The lamp was still warm when I got there, all right then"), styles.time_for("the lamp was still warm when I got there, all right then")) and styles.time_for("No!") == 2.0, "short lines keep a least time")
	check(styles.time_for("時計は九時に止まっていた") >= 2.0, "other scripts get a time too")
	for name: String in Motion.STYLES:
		motion = styles.motion([name], "left")
		var middle := Motion.whole(motion, 2.5, 5.0)
		check(middle.seen == 1.0 and middle.scale > 0.8 and middle.offset.length() < 0.01, "%s settles" % name)


func _check_settings() -> void:
	var state: RefCounted = load("res://addons/trial_engine/state/story_state.gd").new(player.content)
	var get_value := func(type: String, name: String) -> Variant: return Settings.value(player.content, state, type, name)
	check(get_value.call("debate", "health") == 5, "settings have a value for normal")
	state.data.difficulty = "harsh"
	check(get_value.call("debate", "health") == 3 and get_value.call("debate", "aim_sway") == 5, "and for other difficulties")
	state.belongings("skills")["#equipped"] = ["steady_hands", "thick_skin"]
	check(is_equal_approx(get_value.call("debate", "aim_sway"), 3.0) and get_value.call("debate", "health") == 5 and get_value.call("debate", "focus_time") == 6, "skills change settings")
	check(get_value.call("present", "health") == 5, "trial settings reach every trial segment")


func _check_debate() -> void:
	var debate: Control = await _open("time_of_death")
	check(debate.court != null and debate.ammo.size() == 3 and debate.time_left > 230.0, "the debate opens in court with its clues and time")
	check(debate.court._people.mira.texture.resource_path.ends_with("/counter.png"), "a debate can use a dedicated witness bust")
	var coins: int = player.runner.state.belongings("coins").get("amount", 0)
	# Every target in the first round can be hit where it is drawn.
	var statement: Dictionary = await _aim(debate, 0, "a")
	await _frames(1)
	var aimed: Dictionary = debate.aimed_at()
	check(aimed.get("kind") == "target" and aimed.get("target") == "a", "the reticle finds the phrase: %s" % [aimed.get("kind")])
	_load_clue(debate, "library_key")
	var health: int = debate.health()
	await _action("trial_fire")
	check(await _until(func() -> bool: return debate.mistakes == 1, 60) and debate.health() == health - 1, "a wrong clue costs health")
	check(not statement.text.broken and not statement.text.claimed, "and the statement flies on")
	# A hidden bonus, once only.
	await _aim(debate, 1, "b")
	check(debate.court._people.mira.texture == debate.court._portraits.picture("mira", "default"), "the previous speaker returns to listening")
	await _frames(1)
	await _action("trial_fire")
	check(await _until(func() -> bool: return player.runner.state.belongings("coins").get("amount", 0) == coins + 1, 60), "a bonus phrase gives a coin")
	var first: Dictionary = _statement(debate, 1)
	check(not first.is_empty() and not debate.aimed_at().get("kind", "") == "target", "and then it is an ordinary phrase")
	# Plain words block without a penalty.
	await _until(func() -> bool: return not _statement(debate, 2).is_empty())
	debate.land(_statement(debate, 2), "")
	check(debate.mistakes == 1, "plain words cost nothing")
	# Slowed time.
	var focus: float = debate.focus
	var time: float = debate.time_left
	Input.action_press("trial_slow")
	await _frames(60)
	Input.action_release("trial_slow")
	check(debate.focus < focus - 0.8 and time - debate.time_left < 0.5, "focus slows time, and runs down")
	# Hurry speeds up testimony without draining the trial clock any faster.
	time = debate.time_left
	Input.action_press("trial_hurry")
	await _frames(12)
	check(debate.gauges.fast_forward and absf(time-debate.time_left-0.2) < 0.04, "hurry leaves the countdown at real time")
	Input.action_release("trial_hurry")
	await _frames(2)
	check(not debate.gauges.fast_forward, "releasing hurry restores normal speed")
	# The answer.
	await _aim(debate, 0, "a")
	_load_clue(debate, "stopped_clock")
	await _frames(1)
	await _action("trial_fire")
	check(await _until(func() -> bool: return player.runner.segment_id() == "questions", 200), "the right clue solves it")
	check(player.runner.state.data.health == health - 1, "lost health stays lost for the rest of the trial")


func _check_crossfire() -> void:
	var game := await _open("wrong_person")
	await _frames(40)
	check(game.court == null and game.flying.size() == 3, "Crossfire opens three simultaneous panels")
	var split = game._split
	for person in ["cass", "wren", "mira", "jonas", "odell"]:
		split.prepare(person)
		check(split._cast[person].size() == 5, "all five Crossfire portraits load for " + person)
	check(split._panels[0].get_shader_parameter("face") == split._cast.wren.blocked, "blocked witness listens")
	check(split._panels[1].get_shader_parameter("face") == split._cast.cass.shouting, "dominant speaker shouts")
	var chains: Control = game._split.chains
	check(chains.locked == [1, 3] and not game._keys.visible, "chains cover only blocked testimony, with no control strip")
	check(game._split.lane_at(Vector2(0.45, 0.55)) == 2, "upper interruption owns the center")
	var first := _statement(game, 0)
	var loud := _statement(game, 1)
	var third := _statement(game, 2)
	check(first.text.lifetime == loud.text.lifetime and loud.text.lifetime == third.text.lifetime, "voices share the longest window")
	check(game.sounds._players.has("voice2"), "the third witness has an independent channel")
	for s in [first, loud, third]:
		var areas: Array = s.text.areas.filter(func(a: Dictionary) -> bool: return a.target != "" or s != first)
		var rect: Rect2 = areas[areas.size()/2].rect
		var point := rect.get_center()
		game.reticle.at = game._camera.unproject_position(s.text.to_global(Vector3(point.x, point.y, 0)))
		check(game.aimed_at().get("statement") == s, "the reticle hits the words in lane %d" % s.lane)
		if s == first:
			check(game.aimed_at().kind == "text", "chained evidence does not light the reticle")
		if s == loud:
			check(game.aimed_at().kind == "target", "a live interruption lights the reticle")
	_load_clue(game, "library_key")
	game.land(first, "a")
	check(not game._over and game.mistakes == 0 and not first.text.claimed, "interruption protects the answer")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var middle: Vector2 = loud.text.areas[loud.text.areas.size()/2].rect.get_center()
	click.position = game._camera.unproject_position(loud.text.to_global(Vector3(middle.x, middle.y, 0)))
	game._unhandled_input(click)
	check(game.reticle.at == click.position, "a click without preceding motion aims at the pointer")
	await _frames(14)
	check(chains.locked == [1, 3], "a partial hit leaves both chains intact")
	check(split._panels[1].get_shader_parameter("face") == split._cast.cass.flinch, "partial hit triggers recoil pose")
	await _frames(24)
	check(split._panels[1].get_shader_parameter("face") == split._cast.cass.shouting, "recovered speaker resumes shouting")
	check(not loud.text.broken and loud.hits == 1, "the first hit weakens the shout")
	game.land(loud, "")
	check(chains.locked.is_empty() and chains.breaking == [1, 3], "the last hit immediately frees both panels")
	await _frames(38)
	check(chains.breaking.is_empty(), "broken links clear away")
	check(split._panels[0].get_shader_parameter("face") == split._cast.wren.speaking, "released witness resumes testimony")
	check(split._panels[1].get_shader_parameter("face") == split._cast.cass.stunned, "silenced speaker stays stunned")
	check(game._split.lane_at(Vector2(0.45, 0.55)) == 1, "left testimony recovers its space")
	check(first.text.home.basis.get_scale().is_equal_approx(Vector3.ONE), "returning testimony restores its original size")
	check(loud.text.broken and not game.sounds._players.voice1.playing, "the second hit silences that voice")
	game.land(first, "a")
	check(game._over, "evidence can now break through")
	check(await _until(func() -> bool: return player.runner.segment_id() == "name_culprit", 200), "the objection returns to the trial")

	game = await _open("wrong_person")
	Input.action_press("trial_hurry")
	var reached := await _until(func() -> bool: return not _statement(game, 4).is_empty(), 300)
	Input.action_release("trial_hurry")
	check(reached and _statement(game, 1).is_empty(), "fast-forward changes all panels together")
	if reached:
		var line := _statement(game, 4)
		check(line.speaker == "mira" and line.lane == 2, "a different witness takes over the upper panel")
		_load_clue(game, "library_key")
		game.land(line, "a")
		check(game.mistakes == 1 and not game._over, "bad evidence in a side panel costs health")
		_load_clue(game, "chime_log")
		game.land(line, "a")
		check(game._over, "the second round can be solved in a side panel")


func _check_lanes() -> void:
	var debate: Control = await _open("time_of_death")
	debate._data = debate._data.duplicate(true)
	debate._data.statement[4].lane = 2
	debate._data.statement[4].loud = true
	debate._build_beats()
	check(debate._beats == [[0], [1], [2], [3], [4, 5]], "normal debate separates stray lane metadata but keeps noise")
	debate._data.lanes = 2
	debate._build_beats()
	await _until(func() -> bool: return debate.flying.size() == 3)
	check(debate.flying.size() == 3, "two speakers and noise in multi-lane mode")
	var heights: Array = debate.flying.map(func(statement: Dictionary) -> float: return statement.text.home.origin.y)
	check(absf(heights[0] - heights[1]) > 0.5 and absf(heights[1] - heights[2]) > 0.5, "they do not cover each other")
	var base := _statement(debate, 3)
	var loud := _statement(debate, 4)
	var noise := _statement(debate, 5)
	debate.absorb_phrase(base, "a")
	base.text._spent.clear()
	base.data = base.data.duplicate()
	base.data.weak = { "a": { "stopped_clock": "solved" } }
	base.data.erase("absorb")
	_load_clue(debate, "stopped_clock")
	debate.land(base, "a")
	check(not debate._over and debate.mistakes == 0, "nothing lands in lane 1 while someone shouts")
	debate.land(noise, "")
	check(not noise.text.broken, "noise takes two hits")
	debate.land(noise, "")
	check(noise.text.broken, "and is then gone")
	debate.land(loud, "")
	check(loud.text.broken, "a loud statement is silenced by hitting it anywhere")
	debate.land(base, "a")
	check(debate._over, "now lane 1 can be answered")
	await _until(func() -> bool: return player.runner.segment_id() == "questions", 200)


func _check_lie_and_absorb() -> void:
	# A lie opens its own route.
	var debate: Control = await _open("time_of_death")
	await _aim(debate, 2, "a")
	_load_clue(debate, "stopped_clock")
	await _action("trial_lie")
	check(not debate.lying, "a clue without a lie cannot be used to lie")
	_load_clue(debate, "chime_log")
	await _action("trial_lie")
	check(debate.lying, "a clue with one can")
	await _aim(debate, 2, "a")
	await _frames(1)
	await _action("trial_fire")
	check(await _until(func() -> bool: return player.runner.segment_id() == "cover_story", 200), "the lie leads somewhere else")
	# Absorb a phrase, then agree with someone using it.
	debate = await _open("time_of_death")
	await _aim(debate, 3, "a")
	await _frames(1)
	check(debate.aimed_at().get("target", "") == "a", "the phrase to take is under the reticle")
	await _action("trial_absorb")
	check(debate.ammo.size() == 4 and debate.ammo[debate.loaded].clue == "jammed_hands", "a phrase becomes ammo")
	await _until(func() -> bool: return not _statement(debate, 4).is_empty())
	check(_statement(debate, 3).is_empty() and debate.court.speaker == "cass", "normal debate hands off to one speaker")
	debate.land(_statement(debate, 4), "a")
	check(debate._over and debate.ammo.size() == 3, "and agrees with the next speaker, once")
	check(await _until(func() -> bool: return player.runner.segment_id() == "questions", 200) and player.runner.state.look("flag.knew_it_was_jammed", ""), "which takes the sabotage route")


func _check_losing() -> void:
	var debate: Control = await _open("time_of_death")
	await _until(func() -> bool: return debate.flying.size() > 0)
	_load_clue(debate, "library_key")
	var said := []
	for i in 5:
		debate.land(debate.flying[0], "a")
		said.append(debate._notice.text)
	check(said[1].contains("ever chime"), "a hint comes after two mistakes")
	check(await _until(func() -> bool: return not player.screen.has_method("land"), 200), "five mistakes lose the debate")
	var again: Button = player.screen.find_children("*", "Button", true, false)[0]
	again.pressed.emit()
	await _frames(4)
	check(player.runner.segment_id() == "time_of_death" and player.screen.health() == 5 and player.screen.mistakes == 0, "trying again starts over in full health")
	player.screen.time_left = 0.05
	check(await _until(func() -> bool: return not player.screen.has_method("land"), 200), "running out of time loses too")
	var close: Control = await _open("time_of_death")
	var court: Node3D = close.court
	check(is_equal_approx(court.distance, player.Look.aim_distance), "a debate stands the camera aim_distance from the speaker")
	court.distance = 1.5
	court.look("mira", "steady")
	court.advance(1.0)
	var at: Vector3 = court.camera.global_position
	var gap := Vector2(at.x - court._seats.mira.x, at.z - court._seats.mira.z).length()
	var text: float = court.text_place(0.0).origin.distance_to(at)
	check(absf(gap - 1.5) < 0.3 and absf(text - court.TEXT_DISTANCE) < 0.4, "a closer camera keeps statements the same size: %.2f m, text %.2f m" % [gap, text])
	court.distance = court.DISTANCE


func _check_court_scene() -> void:
	var scene: Control = await _open("opening")
	check(scene._court != null and scene._pictures.is_empty(), "dialogue in a trial plays in the courtroom")
	scene.advance()
	scene.advance()
	await _frames(40)
	var court: Node3D = scene._court
	check(court.speaker == "jonas", "the camera follows the speaker")
	var ahead: Vector3 = -court.camera.global_basis.z
	var to: Vector3 = (court._seats.jonas + Vector3.UP * 1.35 - court.camera.global_position).normalized()
	check(ahead.angle_to(to) < 0.12, "and looks at them")
	var tall_of := func(who: String) -> float: return court._people[who].pixel_size * court._people[who].texture.get_height()
	check(is_equal_approx(tall_of.call("jonas"), 1.7), "people stand 1.7 m tall")
	check(is_equal_approx(tall_of.call("cass"), 1.6) and is_equal_approx(court.height_of("cass"), 1.6), "unless their character file gives a height")
	var screen: float = court.get_viewport().get_visible_rect().size.y
	var head_y := func() -> float: return court.camera.unproject_position(court._seats.jonas + Vector3.UP * 1.7).y
	check(head_y.call() > 0.0 and head_y.call() < screen * 0.2, "a talking shot keeps the speaker's head just inside the top: %d" % head_y.call())
	var lens: int = court.dialogue_fov
	court.dialogue_fov = 12
	court.look("jonas", "steady")
	court.advance(1.0)
	var chest_y: float = court.camera.unproject_position(court._seats.jonas + Vector3.UP * 1.2).y
	check(head_y.call() > 0.0 and head_y.call() < screen * 0.2 and chest_y < screen * 0.75, "and a tight lens frames head and chest above the dialogue box")
	court.dialogue_fov = lens
	check(not court._people.has("odell") and court._pictures.has("odell"), "the dead have a picture instead")
	var face: Image = court._pictures.odell.texture.get_image()
	var near := func(a: Color, b: Color) -> bool: return Vector3(a.r, a.g, a.b).distance_to(Vector3(b.r, b.g, b.b)) < 0.02
	var pink := 0
	for y in range(124, 133):
		for x in range(124, 133):
			pink += 1 if near.call(face.get_pixel(x, y), player.Look.health) else 0
	var top: Color = face.get_pixel(128, 60)
	check(pink > 40 and (near.call(top, player.Look.back) or near.call(top, player.Look.text_color)), "in halftone, with a pink cross stamped over it")


## Spoken lines stay as long as their voice lasts.
func _check_voices() -> void:
	var said := func(who: String, name: String) -> float:
		return load(GAME + "characters/%s/voice/%s.wav" % [who, name]).get_length()
	Options.now.auto_read = true
	var scene: Control = await _open("opening")
	scene.advance()
	scene.advance()
	var long: float = said.call("jonas", "opening_1")
	check(long > 2.0 and is_equal_approx(scene._voice_left, long) and scene._sounds._players.voice.playing, "a voiced line is said: %.2f s" % long)
	var frames := 0
	while scene._name.text == "Jonas Pike" and frames < 1000:
		await _frames(1)
		frames += 1
	check(absf(frames / 60.0 - (long + scene.AFTER_VOICE)) < 0.1, "and moves on by itself once it has been said: %.2f s" % (frames / 60.0))
	scene.advance()
	check(not scene._sounds._players.voice.playing or scene._voice_left > 0.0, "moving on stops the last voice")
	Options.now.auto_read = false

	var debate: Control = await _open("time_of_death")
	await _until(func() -> bool: return not _statement(debate, 0).is_empty())
	var statement: Dictionary = _statement(debate, 0)
	long = said.call("mira", "time_of_death_1")
	check(is_equal_approx(statement.text.lifetime, long + debate.AFTER_VOICE), "a debate statement stays while it is said: %.2f s" % statement.text.lifetime)

	var duel: Control = await _open("cover_duel")
	await _until(func() -> bool: return duel.flying.size() > 0, 300)
	long = said.call("cass", "cass_presses_1")
	check(is_equal_approx(duel.flying[0].text.lifetime, maxf(long / duel.EVERY, 1.8) * duel.ctx.setting("phrase_time")) and duel._wait >= long - 0.05,
			"a duel phrase arrives once it has been said, and the next waits")

	Options.now.voices = 0.0
	debate = await _open("time_of_death")
	await _until(func() -> bool: return not _statement(debate, 0).is_empty())
	statement = _statement(debate, 0)
	var styles := TextStyle.new(player.content)
	check(is_equal_approx(statement.text.lifetime, styles.time_for("I heard the clock chime nine, so he was still alive.")), "with voices off, text keeps its own time")
	Options.now.voices = 1.0


func _check_marked_pictures() -> void:
	await _open("name_culprit")
	player.runner.state.apply({ status = { mira = "unknown" } })
	player._arrive()
	await _frames(5)
	var person: Control = player.screen
	var portraits: RefCounted = person.court._portraits
	check(person.court._pictures.has("mira") and not person.court._people.has("mira") and "mira" in person.people(), "someone unknown has a picture, and can be chosen")
	var dot: Color = person.court._pictures.mira.texture.get_image().get_pixel(128, 192)
	check(dot.r > 0.9 and dot.b < 0.4, "with a question mark over it")
	check(portraits.marked("odell", "dead") != portraits.marked("odell", "unknown"), "each status has its own mark")
	# Two pictures to replace the built-in ones with, named in the data: one for the whole game, then one
	# for a single character.
	for pair: Array in [["mark", Color.GREEN], ["own", Color.BLUE]]:
		var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(pair[1])
		ResourceSaver.save(ImageTexture.create_from_image(image), "res://tests/temporary_%s.res" % pair[0])
	var styles := FileAccess.get_file_as_string(GAME + "styles.toml") + "\n[mark]\ndead = \"../tests/temporary_mark.res\"\n"
	var odell := GAME + "characters/odell/character.toml"
	var content: RefCounted = player.content.get_script().new()
	content.open(GAME + "game.toml", { GAME + "styles.toml": styles })
	var green: Color = portraits.get_script().new(content).marked("odell", "dead").get_image().get_pixel(128, 128)
	check(green.g > 0.9 and green.r < 0.1, "a game can have its own mark")
	content = content.get_script().new()
	content.open(GAME + "game.toml", { GAME + "styles.toml": styles,
			odell: FileAccess.get_file_as_string(odell) + "\n[picture]\ndead = \"../tests/temporary_own.res\"\n" })
	var blue: Texture2D = portraits.get_script().new(content).marked("odell", "dead")
	check(blue.get_width() == 8 and blue.get_image().get_pixel(4, 4).b > 0.9, "a character can have their own picture, used as it is")
	var checks: RefCounted = load("res://addons/trial_engine/content/checks.gd").new(content)
	checks.run()
	check(checks.errors().is_empty(), "both settings are accepted: %s" % [checks.errors()])
	for name: String in ["mark", "own"]:
		DirAccess.remove_absolute("res://tests/temporary_%s.res" % name)


func _check_questions() -> void:
	var question: Control = await _open("who_had_key")
	check(question._body.find_children("*", "Button", true, false).size() >= 3, "held clues are offered")
	question.submit("chime_log")
	check(question.mistakes == 1 and not question._over, "a wrong clue is a mistake")
	question.submit("library_key")
	check(await _until(func() -> bool: return player.runner.segment_id() == "questions", 100), "the right one answers it")
	check(player.screen.has_signal("picked"), "topics are offered again")
	var topics: Array = player.screen._body.find_children("*", "Button", true, false)
	check(topics.size() == player.runner.open_picks().size() and topics[0].text.ends_with("?"), "topics are named after their questions")
	topics[0].pressed.emit()
	await _frames(4)
	check(player.runner.segment_id() != "questions", "a topic opens")
	# A place in a picture, with a real click.
	var spot: Control = await _open("which_way_back")
	check(spot._picture != null, "the picture is shown")
	await _frames(3)
	var click := InputEventMouseButton.new()
	for place: String in ["library", "greenhouse"]:
		var at: Vector2 = spot._picture.get_node(place).get_global_rect().get_center()
		check(spot.place_at(at) == place, "%s is where it is drawn" % place)
		spot._reticle.at = at
		for pressed: bool in [true, false]:
			click = InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = at
			click.pressed = pressed
			Input.parse_input_event(click)
			await _frames(2)
	check(spot.mistakes == 1 and spot._over, "the wrong place is a mistake, and the right one answers")
	await _until(func() -> bool: return player.runner.segment_id() == "questions", 100)
	# People, with a condition on one answer.
	var person: Control = await _open("name_culprit")
	check(person.people().size() == 5, "everyone with a seat can be named")
	check(person.selected == "wren" and person._selector.title == "Wren Adair", "it begins with the player's own character marked")
	# Once round the room and back again.
	var met := {}
	for i in 5:
		person.step(1)
		met[person.selected] = true
		await _frames(30)
		var above: Vector2 = person._selector.at
		check(absf(above.x - person.size.x / 2) < 60 and above.y > 100 and above.y < person.size.y / 2, "the marker is over %s: %s" % [person.selected, above])
	check(met.size() == 5 and person.selected == "wren", "every person can be turned to")
	check(is_equal_approx(person.court.camera.fov, player.Look.pick_fov), "choosing a person uses the game's pick lens")
	person.court.camera.fov = 24
	person.step(1)
	await _frames(30)
	var close: Vector2 = person._selector.at
	check(absf(close.x - person.size.x / 2) < 60 and close.y > 100 and close.y < person.size.y / 2, "a tight pick lens keeps the marker on screen: %s" % [close])
	person.step(-1)
	await _frames(30)
	person.step(1)
	var right: String = person.selected
	person.step(-1)
	await _frames(40)
	for i in 40:
		person.turn(-0.02)
		await _frames(1)
	check(person.selected == right, "looking right by hand finds the same neighbour")
	await _frames(60)
	check(absf(wrapf(person._angle - person.court.angle_of(right), -PI, PI)) < 0.02, "and the camera settles on them")
	person.submit("jonas")
	check(person.mistakes == 1, "the wrong person is a mistake")
	person.submit("mira")
	check(await _until(func() -> bool: return player.runner.segment_id() == "wrong_person", 100), "a wrong answer can have its own segment")
	check(player.runner.state.player() == "jonas", "played as someone else")
	# One of several texts.
	var choice: Control = await _open("reason")
	var options: Array = choice._body.find_children("*", "Button", true, false)
	options[0].pressed.emit()
	check(options.size() == 3 and choice.mistakes == 1, "an option without an outcome is wrong")
	options[1].pressed.emit()
	check(await _until(func() -> bool: return player.runner.segment_id() == "reconstruction", 100), "the right option moves on")


func _check_logos() -> void:
	const Card := preload("res://addons/trial_engine/trial/game_transition.gd")
	for game: String in Card.TITLES:
		check(Card.title_art(player.content, game) != null, game + " has default artwork")
	var custom := preload("res://addons/trial_engine/content/content.gd").new()
	custom.open(GAME + "game.toml", {
		GAME + "strings.toml": 'word_title = "Test"\ndrive_title = "New route"',
		GAME + "theme.toml": '[minigame_logos]\ndrive = "pictures/title.svg"\nduel = ""\nblocks = "missing.png"',
	})
	check(Card.title_art(custom, "drive") == load(GAME + "pictures/title.svg"), "custom art wins")
	for game: String in ["word", "duel", "blocks"]:
		check(Card.title_art(custom, game) == null, game + " falls back to lettering")
	check(Card.title_art(custom, "rhythm") != null, "unrelated logos stay intact")


func _check_transitions() -> void:
	var word: Control = await _open("what_jammed_it")
	var clock: float = word.time_left
	await _frames(18)
	check(not word.can_process() and word.time_left == clock, "title holds the clock")
	await _action("trial_fire")
	await _frames(14)
	check(word.can_process() and word.typed == "" and word.mistakes == 0 and word._reload <= 0, "skip never fires a shot")
	while not word.wanted().is_empty():
		word.spell(word.wanted()[0])
	check(await _until(func() -> bool: return player.screen == word and not word.can_process(), 40), "solution cut-in starts within the final hit")
	check(word.get_child(-1).closing and word.get_child(-1).face != null, "solution cut-in uses the protagonist")
	await _frames(80)
	check(player.screen != word, "the solution returns to the story")
	word = await _open("what_jammed_it")
	await _frames(110)
	check(word.can_process(), "the title also clears automatically")
	word.lose()
	await _frames(56)
	check(player.screen != word, "failure skips the solution cut-in")
	var debate: Control = await _open("time_of_death")
	check(debate.introducing and debate.court.is_settling(), "the first speaker is already framed under the title")
	await _frames(24)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	await _frames(2)
	click.pressed = false
	Input.parse_input_event(click)
	await _frames(14)
	check(not debate.introducing and debate._reload <= 0, "mouse dismisses the title without firing")
	await _until(func() -> bool: return not _statement(debate, 0).is_empty(), 100)
	_load_clue(debate, "stopped_clock")
	debate.land(_statement(debate, 0), "a")
	await _frames(32)
	check(not debate.can_process() and debate.get_child(-1).caption == player.content.term("call_weak") and debate._banner.text == "", "the portrait delivers the rebuttal once")
	check(debate.get_child(-1).band_ink() == player.Look.target, "a rebuttal's cut-in is printed in the weak-point colour")
	await _frames(85)


func _check_word() -> void:
	var word: Control = await _open("what_jammed_it")
	check(" ".join(word.shown) == "_ _ I _ _ _ _" or " ".join(word.shown).count("_") == 6, "one letter of seven is given: %s" % " ".join(word.shown))
	check(await _until(func() -> bool: return word.flying.size() >= 5, 600), "letters fill the room")
	check(word.flying.any(func(letter: Dictionary) -> bool: return letter.letter == "H"), "the one that is needed is among them")
	check(word.court == null and word.flying.size() == 16, "the search field opens fully populated")
	for orb: Dictionary in word.flying:
		if orb.letter == "H" and orb.center.x > 50 and orb.center.x < 1230:
			word.reticle.at = word.field.position + word.field.scale * orb.center
			break
	check(word.aimed_at().get("kind") == "target", "the reticle aims in field coordinates")
	await _action("trial_fire")
	check(await _until(func() -> bool: return word.typed == "H", 60), "shooting it spells it: '%s'" % word.typed)
	check(word._reload <= 0 and word.reticle.reload == 0, "the next shot is available at impact")
	check(word.field._radius == 0 and word.field.light_at(Vector2(640,360)) == 0, "the unlit field starts dark")
	word.reticle.at = Vector2(45,45)
	Input.action_press("trial_slow")
	await _frames(16)
	var early: float = word.field._radius
	check(early > 0 and word.gauges.focus < 1, "focus widens the lens and costs energy")
	await _frames(45)
	check(word.field._radius > early and word.field.light_at(Vector2(640,360)) == 1 and word.field.light_at(Vector2(640,50)) == 0, "the circle grows around the center independently of aim")
	Input.action_release("trial_slow")
	await _frames(32)
	check(word.field._radius == 0, "the circle disappears after release")
	var beam: float = word.field._beam
	check(word.field.light_at(Vector2(beam,300)) == 1 and word.field.light_at(Vector2(beam+80,300)) == 0, "only the narrow wave reveals letters between holds")
	var sample: Dictionary = word.flying[0]
	var original: Vector2 = sample.center
	sample.center = Vector2(beam,300)
	word.field.advance(0,false,false)
	sample.center = Vector2(1200,350)
	word.field.advance(0.12,false,false)
	check(sample.glow > 0 and word.field.light_at(sample.center) == 0, "letters linger without extending the portrait mask")
	word.field.advance(0.6,false,false)
	check(sample.glow == 0, "unlit letters fade away")
	sample.center = original
	var calm: bool = Options.now.calm
	Options.now.calm = true
	var still: Vector2 = word.flying[0].center
	await _frames(6)
	check(word.flying[0].center == still and word.field._calm and word.field._beam < 0, "reduced motion reveals stationary targets")
	Options.now.calm = calm
	word.spell("Q")
	check(word.mistakes == 1 and word.typed == "H", "a letter that does not belong is a mistake")
	while not word._over:
		word.spell(word.wanted()[0])
	check(word.typed == "HAIRPIN", "given letters are passed over")
	check(word.field.solved, "the final letter triggers the reveal")
	check(await _until(func() -> bool: return player.runner.segment_id() == "questions", 200), "the whole word answers it")
	# Several answers, spaces and a small alphabet.
	var text := FileAccess.get_file_as_string(TRIAL).replace("answers.HAIRPIN = \"solved\"", "answers.\"hair pin\" = \"solved\"\nanswers.HAIRGRIP = \"solved\"")
	var whole: RefCounted = player.content
	word = await _open("what_jammed_it", {}, { TRIAL: text })
	for letter: String in ["H", "A", "I", "R"]:
		word.spell(letter)
	check(word.wanted() == [" ", "G"] or word.wanted() == ["G", " "], "two answers are open: %s" % [word.wanted()])
	word.spell("G")
	check(word.possible() == ["HAIRGRIP"] and " ".join(word.shown).begins_with("H A I R G"), "and one is left")
	player.content = whole


func _check_duel() -> void:
	var duel: Control = await _open("cover_duel")
	check(duel.in_rounds() and duel.time_left > 80.0, "the duel opens with a time limit")
	check(await _until(func() -> bool: return duel.flying.size() > 0, 300), "phrases come")
	var phrase: Dictionary = duel.flying[0]
	await _until(func() -> bool: return phrase.text.age > 0.8)
	var point: Vector2 = duel.target_point(phrase.text)
	var bearing: Vector2 = (point - duel.size / 2).normalized()
	duel.direction = bearing.rotated(duel.tolerance + 0.02)
	await _action("trial_fire")
	check(not phrase.text.broken, "just outside the angle is a miss")
	duel.direction = bearing
	duel.fire()
	check(not phrase.text.broken, "the sword has to recover after a miss")
	await _frames(17)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = duel.target_point(phrase.text)
	duel.direction = -bearing
	duel._unhandled_input(click)
	check(duel.aligned(click.position), "a click updates aim even without a motion event")
	check(phrase.text.broken and duel.mistakes == 0, "a precise slash cuts the word")
	check(duel._split.goal < 0.5 and duel._blade.cleared == 1, "a cut advances the player side once")
	var lead: float = duel._split.goal
	check(await _until(func() -> bool: return duel.mistakes == 1, 600), "a phrase that gets through costs health")
	check(duel._split.goal > lead, "a missed cut gives the opponent ground")
	await _until(func() -> bool:
		for other: Dictionary in duel.flying:
			if not other.text.broken and other.text.age > 0.4:
				duel.direction = (duel.target_point(other.text) - duel.size / 2).normalized()
				duel.fire()
		return not duel.in_rounds(), 3000)
	check(not duel.in_rounds() and duel.round_now == 2, "after both rounds comes the last phrase")
	await _frames(70)
	var settled: Vector2 = duel.target_point(duel.last_phrase)
	duel.court.advance(40.0)
	duel.advance_last_phrase(40.0)
	check(settled.distance_to(duel.target_point(duel.last_phrase)) < 1.0, "the gold mark stays fixed during a long evidence selection")
	check(duel.get_viewport_rect().has_point(duel.target_point(duel.last_phrase)), "the final target stays on screen while choosing evidence")
	duel.direction = (duel.target_point(duel.last_phrase) - duel.size / 2).normalized()
	duel.fire()
	check(duel.loaded == -1 and duel.mistakes == 1 and not duel._over, "the player must select evidence")
	await _action("trial_next")
	duel.fire()
	check(duel.mistakes == 2 and not duel._over, "the wrong clue does not end it")
	await _frames(25)
	await _action("trial_next")
	duel.direction = -(duel.target_point(duel.last_phrase) - duel.size / 2).normalized()
	duel.fire()
	check(not duel._over and duel.mistakes == 2, "the correct clue still requires the correct angle")
	await _frames(18)
	duel.direction = (duel.target_point(duel.last_phrase) - duel.size / 2).normalized()
	await _action("trial_fire")
	check(await _until(func() -> bool: return player.runner.segment_id() == "mira_confides", 200), "the right one does, and wins")


func _check_vote() -> void:
	var vote: Control = await _open("ballot")
	check(vote.people().size() == 5 and "odell" in vote.people(), "anyone can be accused, even the dead")
	vote.choose("jonas")
	check(await _until(func() -> bool: return player.runner.segment_id() == "bad_ending", 400), "the wrong vote has its ending")
	vote = await _open("ballot")
	var level: int = player.runner.state.belongings("level").get("amount", 0)
	vote.choose("cass")
	check(await _until(func() -> bool: return vote.has_node("Guilty"), 400), "the vote stamps its result guilty")
	check(await _until(func() -> bool: return player.runner.segment_id() == "verdict", 400), "the right vote leads to the verdict")
	player.runner.finish("done")
	check(player.runner.state.belongings("level").get("amount", 0) == level + 1, "finishing a trial raises the level")
	var calm: bool = Options.now.calm
	Options.now.calm = true
	vote = await _open("ballot")
	vote.choose("cass")
	check(await _until(func() -> bool: return vote.has_node("Guilty"), 200) and vote.get_node("Guilty").scale == Vector2.ONE \
			and vote.get_node("Guilty").modulate.a == 1.0, "for less movement the stamp is simply there")
	Options.now.calm = calm
	await _until(func() -> bool: return player.runner.segment_id() == "verdict", 400)


func _check_comic() -> void:
	var comic: Control = await _open("reconstruction")
	check(comic.gaps() == [0, 1], "a page has gaps to fill")
	comic.pick_up("hairpin")
	comic.put(0)
	check(comic.mistakes == 1 and comic.placed.is_empty() and comic.held == "", "wrong panel rejected immediately")
	comic.pick_up("library_key")
	comic.put(1)
	var card: Control = comic._panels.get_child(1)
	check(card.disabled and card.art != null and card.art == comic._tray.get_child(0).art, "a correct panel locks with the same illustration")
	comic.put(1)
	comic.browse(1)
	check(comic.placed.is_empty() and comic._tray.get_child(0).disabled, "used panels stay locked across pages")
	comic.browse(0)
	check(comic.placed == {1:"library_key"}, "browsing keeps completed panels")
	comic.pick_up("coins")
	comic.put(0)
	await _frames(50)
	check(comic.page == 1 and comic.placed.is_empty(), "a complete page advances automatically")
	comic.browse(0)
	comic.put(0)
	check(comic.placed.size() == 2, "solved pages can be reviewed without editing")
	comic.browse(1)
	comic.pick_up("umbrella")
	comic.put(1)
	comic.pick_up("hairpin")
	comic.put(0)
	await _frames(50)
	check(comic._telling, "the finished story is told")
	var wide: Rect2 = comic._wide(0)
	await _frames(90)
	var close_up: Rect2 = comic._view
	check(close_up.size.x < wide.size.x and close_up.get_center().x < wide.get_center().x, "camera pushes into the first panel")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	comic._input(click)
	await _frames(60)
	check(comic._line.first == 1 and comic._view.get_center().y > close_up.get_center().y, "click pans down to the next panel")
	var calm: bool = Options.now.calm
	Options.now.calm = true
	await _frames(2)
	check(comic._view == wide, "reduced motion holds the whole page")
	Options.now.calm = calm
	for i in 8:
		comic._skip = true
		await _frames(2)
	check(await _until(func() -> bool: return player.runner.segment_id() == "ballot", 1500), "and then the trial goes on")
	await _check_comic_pages()


## A page with a layout: wordless panels cut to shape, and a retelling said a few panels to a line.
const PAGES := """reconstruct = "the_night"

[piece.library_key]
name = "Signing for the key"

[piece.hairpin]
name = "Jamming the gears"

[piece.coins]
name = "Paying the witness"

[[page]]
act = "Act 1 · The key"
layout = "hero_stack"
mirrored = true
panels = [
	{ shows = "Coins change hands under a table.", hint = "Someone was paid.", gap = "coins" },
	{ shows = "A pen signs a ledger.", shot = "close-up", sound = "SKRT" },
	{ shows = "A key leaves its hook.", hint = "How did they get in?", gap = "library_key", image = "pictures/comic/key.tres" },
	{ shows = "The clock tower at night.", image = "pictures/comic/winding.tres" },
]
told = [
	{ who = "mira", text = "In the afternoon, somebody was paid.", upto = 2 },
	{ who = "cass", text = "Said by somebody else, on another route.", upto = 2, when = "flag.cass_tells_it" },
	{ who = "mira", text = "At half past eight the spare key was signed for.", upto = 3 },
	{ who = "mira", text = "It was the only one.", upto = 3 },
]

[[page]]
shapes = [[[0, 0], [0.6, 0], [0.4, 1], [0, 1]], [[0.6, 0], [1, 0], [1, 1], [0.4, 1]]]
panels = [
	{ text = "Odell was winding his clock, as he always did." },
	{ shows = "The gears, and something small and bent between two of them." },
]
"""


func _check_comic_pages() -> void:
	var manga: Control = await _open("reconstruction", {}, { GAME + "chapters/ch1/comics/the_night.toml": PAGES.replace('reconstruct = "the_night"', 'reconstruct = "the_night"\nreading = "rtl"') })
	check(manga.right_to_left() and manga.laid_out(0), "a comic can be read from the right")
	check(manga.bounds(manga._shapes[0][0]).position.x > manga.bounds(manga._shapes[0][3]).end.x, "its pages are shown as their mirror image, first panel at the top right")
	check(manga.bounds(manga._shapes[1][0]).position.x < manga.bounds(manga._shapes[1][1]).position.x, "shapes a page brings are left as they are")
	check(manga._page_origin(0).x > manga._page_origin(1).x, "and its retelling lays the pages out from the right")
	var comic: Control = await _open("reconstruction", {}, { GAME + "chapters/ch1/comics/the_night.toml": PAGES })
	check(not comic.right_to_left() and comic._page_origin(0).x < comic._page_origin(1).x, "a comic is read from the left unless it says so")
	check(comic.laid_out(0) and comic._shapes[0].size() == 4, "a page with a layout has a shape for every panel")
	var hero: Rect2 = comic.bounds(comic._shapes[0][3])
	var first: Rect2 = comic.bounds(comic._shapes[0][0])
	check(hero.position.x > first.end.x and hero.size.y > first.size.y * 2, "a mirrored layout is read from the left, and ends on its biggest panel")
	check(not first.grow(1).intersects(comic.bounds(comic._shapes[0][1])), "panels are a gutter apart")
	var card: Control = comic._panels.get_child(0)
	check(card.slot == 0 and card.caption == "" and not card.shape.is_empty(), "a gap on such a page carries no words")
	check(comic._gap_hint() == "Someone was paid.", "its hint is shown under the page")
	check(card.holds(card.get_global_rect().get_center()) and not card.holds(card.get_global_rect().position - Vector2(4, 4)), "a panel is as wide as its shape")
	comic.pick_up("hairpin")
	comic.put(0)
	check(comic.mistakes == 1 and comic.placed.is_empty(), "a wrong piece is still refused")
	comic.pick_up("coins")
	comic.put(0)
	comic.pick_up("library_key")
	comic.put(2)
	check(comic.placed.size() == 2 and comic._solved.has(0), "and the right ones fill the page")
	var slanted: Rect2 = comic.bounds(comic._shapes[1][0])
	check(comic.laid_out(1) and slanted.size.x > comic.bounds(comic._shapes[1][1]).size.x * 0.9, "a page can bring shapes of its own")
	var story: Array = comic._lines()
	check(story.size() == 5, "the retelling has a line for each thing said, and for each caption on a page with none")
	check(story[0].who == "mira" and story[0].first == 0 and story[0].last == 2, "a line is said over the panels up to its own")
	check(story[2].first == story[1].first and story[2].last == 4, "a second line stays on the same panels, and the last reaches the end of the page")
	check(story[3].text.begins_with("Odell") and story[4].text == "", "a page with nothing to say reads its captions")
	await _frames(50)
	check(comic._telling and comic._act == "Act 1 · The key", "the finished comic is presented, act by act")
	for i in 12:
		comic._skip = true
		await _frames(2)
	check(await _until(func() -> bool: return player.runner.segment_id() == "ballot", 1500), "and then the trial goes on")
	var content: RefCounted = player.content.get_script().new()
	content.open(GAME + "game.toml")
	player.content = content


func _check_loadout() -> void:
	check(player.play_from(GAME + "chapters/ch1/chapter.toml/prepare"), "the skills screen opens")
	await _frames(3)
	var screen: Control = player.screen
	var state: RefCounted = player.runner.state
	check(screen.on_offer() == ["open_guard", "thick_skin"], "skills that can be learnt are offered")
	screen.buy("thick_skin")
	check(not state.belongings("skills").has("thick_skin"), "nothing is free")
	state.belongings("bond_points").amount = 3
	screen.buy("thick_skin")
	screen.buy("open_guard")
	check(state.belongings("skills").has("thick_skin") and state.belongings("skills").has("open_guard") and state.belongings("bond_points").amount == 0, "bond points buy skills")
	screen.toggle("open_guard")
	screen.toggle("thick_skin")
	check(state.equipped() == ["open_guard"], "skill points set a limit")
	state.belongings("skills").steady_hands = true
	check(screen.why_not("steady_hands").contains("Open Guard"), "some skills do not go together")
	screen.toggle("open_guard")
	screen.toggle("thick_skin")
	check(state.equipped() == ["thick_skin"], "skills can be swapped")
	screen.finished.emit("done", {})
	await _frames(5)
	player.runner.finish("done")
	player._arrive()
	await _frames(5)
	check(player.runner.segment_id() == "time_of_death" and player.screen.health() == 7, "and work in the trial")
