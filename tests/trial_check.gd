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
	_check_styles()
	_check_settings()
	await _check_debate()
	await _check_lanes()
	await _check_lie_and_absorb()
	await _check_losing()
	await _check_court_scene()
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
	# The answer.
	await _aim(debate, 0, "a")
	_load_clue(debate, "stopped_clock")
	await _frames(1)
	await _action("trial_fire")
	check(await _until(func() -> bool: return player.runner.segment_id() == "questions", 200), "the right clue solves it")
	check(player.runner.state.data.health == health - 1, "lost health stays lost for the rest of the trial")


func _check_lanes() -> void:
	var debate: Control = await _open("time_of_death")
	# Statement 3 is in lane 1, with a loud one and noise over it.
	await _until(func() -> bool: return debate.flying.size() == 3)
	check(debate.flying.size() == 3, "three speak at once")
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
	var loud := _statement(debate, 4)
	debate.land(loud, "a")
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
	check(not court._people.has("odell") and court._pictures.has("odell"), "the dead have a picture instead")
	var face: Image = court._pictures.odell.texture.get_image()
	check(face.get_pixel(128, 128).r > 0.7 and face.get_pixel(128, 128).g < 0.2 and is_equal_approx(face.get_pixel(128, 60).r, face.get_pixel(128, 60).g), "in grey, with a red cross")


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


func _check_word() -> void:
	var word: Control = await _open("what_jammed_it")
	check(word._slots.text == "_ _ I _ _ _ _" or word._slots.text.count("_") == 6, "one letter of seven is given: %s" % word._slots.text)
	check(await _until(func() -> bool: return word.flying.size() >= 5, 600), "letters fill the room")
	check(word.flying.any(func(letter: Dictionary) -> bool: return letter.letter == "H"), "the one that is needed is among them")
	# Shoot the first letter for real.
	await _until(func() -> bool:
		return word.flying.any(func(letter: Dictionary) -> bool: return letter.letter == "H" and letter.text.age > letter.text.lifetime * 0.4 and letter.text.age < letter.text.lifetime * 0.6))
	for letter: Dictionary in word.flying:
		if letter.letter == "H" and absf(letter.text.age / letter.text.lifetime - 0.5) < 0.12:
			var rect: Rect2 = letter.text.areas[0].rect
			for i in 8:
				word.reticle.at = word._camera.unproject_position(letter.text.to_global(Vector3(rect.get_center().x, rect.get_center().y, 0)))
				word.court.lean = (word.reticle.at / word.size - Vector2(0.5, 0.5)) * 2.0
				word.court._place_camera()
			break
	await _action("trial_fire")
	check(await _until(func() -> bool: return word.typed == "H", 60), "shooting it spells it: '%s'" % word.typed)
	word.spell("Q")
	check(word.mistakes == 1 and word.typed == "H", "a letter that does not belong is a mistake")
	while not word._over:
		word.spell(word.wanted()[0])
	check(word.typed == "HAIRPIN", "given letters are passed over")
	check(await _until(func() -> bool: return player.runner.segment_id() == "questions", 200), "the whole word answers it")
	# Several answers, spaces and a small alphabet.
	var text := FileAccess.get_file_as_string(TRIAL).replace("answers.HAIRPIN = \"solved\"", "answers.\"hair pin\" = \"solved\"\nanswers.HAIRGRIP = \"solved\"")
	var whole: RefCounted = player.content
	word = await _open("what_jammed_it", {}, { TRIAL: text })
	for letter: String in ["H", "A", "I", "R"]:
		word.spell(letter)
	check(word.wanted() == [" ", "G"] or word.wanted() == ["G", " "], "two answers are open: %s" % [word.wanted()])
	word.spell("G")
	check(word.possible() == ["HAIRGRIP"] and word._slots.text.begins_with("H A I R G"), "and one is left")
	player.content = whole


func _check_duel() -> void:
	var duel: Control = await _open("cover_duel")
	check(duel.in_rounds() and duel.time_left > 80.0, "the duel opens with a time limit")
	check(await _until(func() -> bool: return duel.flying.size() > 0, 300), "phrases come")
	var phrase: Dictionary = duel.flying[0]
	await _until(func() -> bool: return phrase.text.age > 0.8)
	# A real sweep: hold the button and cross the phrase.
	var box: Rect2 = duel.bounds(phrase.text)
	check(box.size.x > 80 and duel.get_viewport_rect().grow(200).encloses(box), "a phrase covers part of the screen: %s" % box)
	duel.reticle.at = box.get_center() - Vector2(0, 160)
	await _frames(2)
	Input.action_press("trial_fire")
	for i in 16:
		duel.reticle.at += Vector2(0, 20)
		await _frames(1)
	Input.action_release("trial_fire")
	check(phrase.text.broken and duel.mistakes == 0, "a sweep across it cuts it down")
	# Without the button, nothing is cut.
	await _until(func() -> bool: return duel.flying.any(func(other: Dictionary) -> bool: return not other.text.broken and other.text.age > 0.5))
	phrase = duel.flying.filter(func(other: Dictionary) -> bool: return not other.text.broken)[0]
	duel.reticle.at = duel.bounds(phrase.text).get_center() - Vector2(0, 160)
	for i in 16:
		duel.reticle.at += Vector2(0, 20)
		await _frames(1)
	check(not phrase.text.broken, "moving without the button does nothing")
	check(await _until(func() -> bool: return duel.mistakes == 1, 600), "a phrase that gets through costs health")
	# Cut the rest.
	await _until(func() -> bool:
		for other: Dictionary in duel.flying:
			duel._sweep += 1
			duel.sweep(duel.bounds(other.text).position, duel.bounds(other.text).end)
		return not duel.in_rounds(), 3000)
	check(not duel.in_rounds() and duel.round_now == 2, "after both rounds comes the last phrase")
	await _frames(60)
	_load_clue(duel, "stopped_clock")
	duel.answer_last_phrase()
	check(duel.mistakes == 2 and not duel._over, "the wrong clue does not end it")
	var rect: Rect2 = duel.last_phrase.areas.filter(func(area: Dictionary) -> bool: return area.target == "a")[8].rect
	for i in 8:
		duel.reticle.at = duel._camera.unproject_position(duel.last_phrase.to_global(Vector3(rect.get_center().x, rect.get_center().y, 0)))
		duel.court.lean = (duel.reticle.at / duel.size - Vector2(0.5, 0.5)) * 2.0
		duel.court._place_camera()
	_load_clue(duel, "library_key")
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
	check(await _until(func() -> bool: return player.runner.segment_id() == "verdict", 400), "the right vote leads to the verdict")
	player.runner.finish("done")
	check(player.runner.state.belongings("level").get("amount", 0) == level + 1, "finishing a trial raises the level")


func _check_comic() -> void:
	var comic: Control = await _open("reconstruction")
	check(comic.gaps() == [0, 1] and comic._check.disabled, "a page has gaps to fill")
	comic.pick_up("hairpin")
	comic.put(0)
	comic.pick_up("library_key")
	comic.put(1)
	comic.check_page()
	check(comic.mistakes == 1 and comic.placed == { 1: "library_key" }, "wrong pieces fall out, and right ones stay")
	comic.pick_up("coins")
	comic.put(0)
	comic.check_page()
	check(comic.page == 1 and comic.placed.is_empty(), "a right page leads to the next")
	comic.pick_up("umbrella")
	comic.put(0)
	comic.put(0)
	check(comic.held == "umbrella", "a placed piece can be picked up again")
	comic.put(1)
	comic.pick_up("hairpin")
	comic.put(0)
	comic.check_page()
	check(comic._telling, "the finished story is told")
	for i in 10:
		comic._skip = true
		await _frames(2)
	check(await _until(func() -> bool: return player.runner.segment_id() == "ballot", 1500), "and then the trial goes on")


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
