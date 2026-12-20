extends SceneTree
## Tests phase 5 without a display: translation, themes, options, controls, skipping, credits and the pack.
## Run: godot --headless --path . --fixed-fps 60 -s tests/release_check.gd

const GAME := "res://sample_game/"
const TRIAL := GAME + "chapters/ch1/trial.toml"
const GUIDE_GAME := "user://release_check_guide"
const COPY := "user://release_check_game"
const Content := preload("res://addons/trial_engine/content/content.gd")
const Checks := preload("res://addons/trial_engine/content/checks.gd")
const Release := preload("res://addons/trial_engine/content/release.gd")
const Translating := preload("res://addons/trial_engine/content/translation.gd")
const PoFile := preload("res://addons/trial_engine/content/po_file.gd")
const Look := preload("res://addons/trial_engine/ui/look.gd")
const Options := preload("res://addons/trial_engine/ui/options.gd")
const Controls := preload("res://addons/trial_engine/ui/controls.gd")
const OptionsPage := preload("res://addons/trial_engine/ui/options_page.gd")
const Settings := preload("res://addons/trial_engine/trial/settings.gd")
const TextStyle := preload("res://addons/trial_engine/trial/text_style.gd")

var failures := 0
var passed := 0
var player: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(3)
	for left: String in ["translations/fr.po", "translations/de.po", "theme.toml"]:
		DirAccess.remove_absolute(COPY.path_join(left))  # from a run that broke off
	_copy_folder("res://starter/game", COPY)
	DirAccess.remove_absolute(COPY + "/credits.toml")
	_check_po_file()
	_check_updates()
	_check_whole_translation()
	_check_mistakes()
	_check_pack()
	_check_theme()
	_check_release_list()
	_check_guide()
	player = load("res://addons/trial_engine/player.tscn").instantiate()
	player.game_file = GAME + "game.toml"
	root.add_child(player)
	player.saves.folder = "user://saves/release_check"
	await _frames(3)
	player._testing = true
	Options.reset()
	_check_saved_options()
	_check_controls()
	_check_aids()
	await _check_options_page()
	await _check_reading()
	await _check_skipping()
	await _check_credits()
	await _check_language_choice()
	Options.reset()
	Controls.use({})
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


func _copy_folder(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for name in DirAccess.get_files_at(to):
		DirAccess.remove_absolute(to.path_join(name))
	for name in DirAccess.get_files_at(from):
		_write(to.path_join(name), FileAccess.get_file_as_string(from.path_join(name)))
	for name in DirAccess.get_directories_at(from):
		_copy_folder(from.path_join(name), to.path_join(name))


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func _open(path := COPY + "/game.toml") -> Content:
	var content := Content.new()
	content.open(path)
	return content


func _check_po_file() -> void:
	var po := PoFile.new()
	po.language = "fr"
	for text: Array in [["sam", "He said \"no\"\\ and\nleft.", "Il a dit « non »\\ et\nest parti.", false], ["", "Yes.", "", false], ["", "Maybe", "Peut-être", true]]:
		po.entries.append({ context = text[0], text = text[1], translation = text[2], fuzzy = text[3], comments = ["keep me"], notes = ["a note"], places = ["a.toml:3"] })
	var back := PoFile.new()
	back.read(po.write())
	check(back.errors.is_empty() and back.entries.size() == 3 and back.language == "fr", "a translation file reads back")
	for i in 3:
		for part: String in ["context", "text", "translation", "fuzzy", "comments"]:
			check(back.entries[i][part] == po.entries[i][part], "entry %d keeps its %s" % [i, part])
	var wrapped := PoFile.new()
	wrapped.read("msgid \"\"\n\"one \"\n\"two\"\nmsgstr \"\"\n\"un \"\n\"deux\"\nmsgid \"three\"\nmsgstr \"trois\"\n")
	check(wrapped.entries.size() == 2 and wrapped.entries[0].translation == "un deux", "long texts may be split over lines, and gaps left out")
	var bad := PoFile.new()
	bad.read("msgid \"one\"\nmsgstr un\n")
	check(bad.errors.size() == 1 and bad.errors[0].line == 2, "a broken line is reported with its number")


func _check_updates() -> void:
	var content := _open()
	var found := Translating.collect(content)
	check(found.any(func(text: Dictionary) -> bool: return text.context == "sam" and text.text.begins_with("I was never")), "what people say is collected with who says it")
	check(found.any(func(text: Dictionary) -> bool: return text.context == "screen:new_game"), "on-screen terms are collected")
	check(not found.any(func(text: Dictionary) -> bool: return text.text in ["torn_ticket", "opening", "#6a8fc0"]), "names and settings are not")
	var count := Translating.update(content, "fr")
	check(count.total == found.size() and count.done == 0, "a new language starts empty")
	var path := COPY + "/translations/fr.po"
	var po := Translating.read(path)
	for entry in po.entries:
		if entry.text == "I was never here. You understand?":
			entry.translation = "Je n'étais pas là. Compris ?"
			entry.comments = ["tutoiement"]
		if entry.context == "screen:language_name":
			entry.translation = "Français"
	_write(path, po.write())
	content = _open()
	check(content.languages().get("fr") == "Français", "a language says what it calls itself")
	check(content.translate("fr") and content.data(COPY + "/scenes/opening.toml").lines[1].sam.default == "Je n'étais pas là. Compris ?", "a translation takes the place of the original")
	check(content.data(COPY + "/scenes/opening.toml").lines[0].text == "Rain on the station roof.", "what has no translation stays")
	check(content.languages().size() == 2 and content.languages()[""] == "English", "the original is still offered, by its own name")
	# The line is reworded, so its translation needs another look, and is not used until then.
	var scene := COPY + "/scenes/opening.toml"
	_write(scene, FileAccess.get_file_as_string(scene).replace("I was never here. You understand?", "I was never here. Do you understand?"))
	count = Translating.update(_open(), "fr")
	po = Translating.read(path)
	var changed: Dictionary = po.entries.filter(func(entry: Dictionary) -> bool: return entry.text.contains("Do you understand"))[0]
	check(count.unsure == 1 and changed.fuzzy and changed.translation.begins_with("Je n") and changed.comments == ["tutoiement"], "a reworded line keeps its old translation, to be checked")
	content = _open()
	content.translate("fr")
	check(content.data(scene).lines[1].sam.default.begins_with("I was never"), "which is not used before that")
	check(po.old.size() == 1, "and the translation of the old words is kept")
	_write(scene, FileAccess.get_file_as_string(scene).replace("Do you understand?", "You understand?"))
	Translating.update(_open(), "fr")
	check(Translating.count(Translating.read(path)).done == 2, "so that going back to them brings it back")


## Every text of the sample case is replaced, and the case still has to work.
func _check_whole_translation() -> void:
	var content := _open(GAME + "game.toml")
	var po := PoFile.new()
	for text in Translating.collect(content):
		po.entries.append({ context = text.context, text = text.text, fuzzy = false, translation = "~" + text.text if text.context != "answer" else text.text.reverse() })
	var changes := Translating.changes(content, po)
	check(changes.size() > 400, "the whole sample case can be translated (%d places)" % changes.size())
	Translating.apply(content, changes)
	var left := Translating.collect(content).filter(func(text: Dictionary) -> bool: return not text.text.begins_with("~") and text.context != "answer")
	check(left.is_empty(), "and nothing is left out: %s" % [left.slice(0, 3)])
	check(content.term("new_game").begins_with("~"), "on-screen terms too")
	var trial := content.data(TRIAL)
	var answers := []
	for segment: Dictionary in trial.segment.values():
		if segment.has("word"):
			answers = segment.answers.keys()
	check(answers == ["NIPRIAH"], "an answer to be spelled is translated where it is a key")
	var checks := Checks.new(content)
	checks.run()
	check(checks.errors().is_empty(), "the translated case has no mistakes and can be finished")


func _check_mistakes() -> void:
	var entry := { context = "mira", text = "I [a]heard[/a] it", translation = "Je l'ai [a]entendu[/a]" }
	check(Translating.mistake(entry, {}) == "", "a good translation is accepted")
	for bad: String in ["Je l'ai entendu", "Je l'ai [b]entendu[/b]", "Je l'ai [a]entendu"]:
		entry.translation = bad
		check(Translating.mistake(entry, {}) != "", "'%s' is reported" % bad)
	for pair: Array in [["%s loves it!", "adore !"], ["{fire}: fire", "Feu"]]:
		check(Translating.mistake({ context = "screen:x", text = pair[0], translation = pair[1] }, {}) != "", "'%s' is reported" % pair[1])
	var po := Translating.read(COPY + "/translations/fr.po")
	for text in po.entries:
		if text.text.contains("[big]ticket"):
			text.translation = "Un [big]billet"
	_write(COPY + "/translations/fr.po", po.write())
	var checks := Checks.new(_open())
	checks.run()
	check(checks.errors().size() == 1 and checks.errors()[0].file.ends_with("fr.po") and checks.errors()[0].line > 5, "the checks point to the line in the translation")
	DirAccess.remove_absolute(COPY + "/translations/fr.po")


func _check_pack() -> void:
	Translating.update(_open(), "de")
	var path := COPY + "/translations/de.po"
	var po := Translating.read(path)
	for entry in po.entries:
		if entry.text == "New game":
			entry.translation = "Neues Spiel"
		elif entry.text == "Rain on the station roof.":
			entry.translation = "Regen auf dem Dach."
	_write(path, po.write())
	var packed := Content.read_pack(_open().pack())
	check(packed.translations.keys() == ["de"] and packed.licence.contains("MIT"), "an exported game holds its translations and the licence")
	# The same steps as opening the packed file.
	var content := Content.new()
	content.root = packed.root
	content.files = packed.files
	content.strings = packed.strings
	content._translations = packed.translations
	content._index()
	check(content.languages().has("de") and content.translate("de"), "an exported game can change language without the text files")
	check(content.term("new_game") == "Neues Spiel" and content.data(COPY + "/scenes/opening.toml").lines[0].text == "Regen auf dem Dach.", "and shows it")


func _check_theme() -> void:
	Look.use(_open(GAME + "game.toml"))
	check(Look.corner == 0 and Look.border == 2 and Look.back == Color("#0f0d16") and Look.target == Color("#ff8a1f"), "the built-in look is square, ruled and printed in the house inks")
	check(Look.on(Look.accent) == Look.back and Look.on(Look.back) == Look.text_color, "type on a colour is ink or paper, whichever reads")
	_write(COPY + "/theme.toml", "[color]\naccent = \"#102030\"\nbutton = \"red\"\n\n[shape]\ncorner = 6\nborder = 3\n\n[interface]\ngraphics = false\nmotion = false\nbutton_height = 60\nbutton_size = 23\ntitle_size = 48\ndialogue_fov = 28\npick_fov = 30\naim_distance = 1.5\n")
	var content := _open()
	Look.use(content)
	check(Look.accent == Color("#102030") and Look.corner == 6, "a theme changes the engine's colours and shapes")
	check(Look.health == Color(Look.COLORS.health), "what it does not name stays")
	var button := Look.button("x", Callable())
	root.add_child(button)
	check(not Look.graphics and Look.response == 0 and Look.title_size == 48 and Look.dialogue_fov == 28 and Look.pick_fov == 30 and is_equal_approx(Look.aim_distance, 1.5), "game can disable decoration and motion")
	check(button.custom_minimum_size.y == 60 and button.get_theme_font_size("font_size") == Look.scaled(23), "game controls button dimensions")
	check(button.get_theme_stylebox("normal").bg_color == Color.RED and button.get_theme_stylebox("normal").border_width_left == 3, "buttons follow it")
	button.free()
	_write(COPY + "/theme.toml", "[color]\naccent = \"goldish\"\naccnt = \"red\"\n\n[title]\npicture = \"art/none.png\"\nmusic = \"none\"\n")
	var checks := Checks.new(_open())
	checks.run()
	var said := checks.errors().map(func(problem: Dictionary) -> String: return problem.message)
	check(said.size() == 2 and said[0].contains("not a colour") and said[1].contains("Did you mean 'accent'"), "mistakes in a theme are reported: %s" % [said])
	check(checks.missing.has("art/none.png") and checks.missing.has("audio/none"), "and what it needs is listed")
	DirAccess.remove_absolute(COPY + "/theme.toml")
	Look.use(_open(GAME + "game.toml"))
	check(Look.graphics and Look.response > 0 and Look.button_height == 48 and Look.pick_fov == 42 and is_equal_approx(Look.aim_distance, 4.2), "switching games restores interface defaults")


func _check_release_list() -> void:
	var content := _open()
	var checks := Checks.new(content)
	checks.run()
	var left := Release.list(content, checks).filter(func(point: Dictionary) -> bool: return not point.done).map(func(point: Dictionary) -> String: return point.text)
	for part: String in ["Missing pictures", "new_game", "credits.toml", "translation 'de'"]:
		check(left.any(func(text: String) -> bool: return text.contains(part)), "the release list mentions %s" % part)


func _check_saved_options() -> void:
	Options.now.text_size = 1.4
	Options.now.keys = { trial_use = { key = ["key", KEY_G] } }
	player.saves.save_options()
	Options.reset()
	player.saves.load_options()
	check(Options.now.text_size == 1.4 and Controls.first_event("trial_use", false).physical_keycode == KEY_G, "options are kept between games")
	Options.reset()
	player.saves.save_options()
	player.saves.load_options()
	check(Controls.first_event("trial_use", false).physical_keycode == KEY_E, "and can be put back")


func _check_controls() -> void:
	var content: Content = player.content
	check(Controls.name_of(content, "trial_fire", false) == "Left button" and Controls.name_of(content, "trial_fire", true) == "Right trigger", "buttons have names")
	var hint := Controls.hint(content, "keys_debate")
	check(hint.begins_with("Left button: fire") and not hint.contains("{"), "hints name the real buttons: " + hint)
	var keys := {}
	Controls.change(keys, "trial_next", Controls._key(KEY_F))
	check(Controls.first_event("trial_next", false).physical_keycode == KEY_F and Controls.first_event("trial_lie", false).physical_keycode == KEY_E, "two actions used together swap buttons")
	check(Controls.first_event("trial_next", true).button_index == JOY_BUTTON_RIGHT_SHOULDER, "the gamepad is left alone")
	check(Controls.first_event("trial_use", false).physical_keycode == KEY_E, "so is an action used elsewhere")
	check(Controls.hint(content, "keys_lie").begins_with("E:"), "hints follow")
	Controls.change(keys, "trial_fire", Controls._axis(JOY_AXIS_TRIGGER_LEFT))
	check(Controls.first_event("trial_slow", true).axis == JOY_AXIS_TRIGGER_RIGHT, "triggers swap too")
	Controls.use({ trial_use = { key = "nonsense" }, trial_run = { key = [1, 2, 3] } })
	check(Controls.first_event("trial_run", true) != null, "a damaged options file does no harm")
	Controls.use({})


func _check_aids() -> void:
	Options.now.calm = false
	player.play_from(TRIAL + "/opening")
	var lens = player.screen._court
	lens.speak("jonas", "default", "steady")
	lens.advance(0.5)
	check(is_equal_approx(lens.camera.fov, Look.dialogue_fov), "dialogue settles on the configured lens")
	lens.look("jonas", "wide")
	lens.advance(0.5)
	check(is_equal_approx(lens.camera.fov, lens.FOV), "a wide shot restores the establishing view")
	check(is_instance_valid(player._shutter) and player._shutter.mouse_filter == Control.MOUSE_FILTER_IGNORE, "scene transition passes clicks through")
	player.play_from(TRIAL + "/time_of_death")
	var state: RefCounted = player.runner.state
	var value := func(type: String, name: String) -> Variant: return Settings.value(player.content, state, type, name)
	var before: float = value.call("duel", "phrase_time")
	Options.now.pace = 0.7
	check(value.call("duel", "phrase_time") > before and value.call("drive", "road_speed") < 56, "slower action slows every minigame")
	Options.now.time = "longer"
	check(value.call("duel", "time_limit") == 180, "time limits can be doubled")
	Options.now.aim_help = true
	check(value.call("debate", "hit_margin") > 0.05 and value.call("duel", "free_aim") == true, "aiming can be easier")
	check(value.call("reconstruct", "aim_sway") == null, "a setting a type does not have stays away")
	var debate: Control = player.screen
	check(debate.court.dialogue_fov == 0, "dialogue lens does not affect aiming")
	var clock: float = debate.time_left
	check(clock > 0.0, "the debate has a clock")
	Options.now.time = "none"
	debate.run_clock(1.0)
	check(debate.time_left < 0.0, "which can be switched off")
	Options.now.no_losing = true
	for i in 12:
		debate.mistake("no")
	check(not debate._over and state.data.health == 1, "mistakes need not end it")
	Options.now.calm = true
	var motion := TextStyle.new(player.content).motion(["spin"], "left")
	check(motion.enter == "fade" and motion.exit == "fade" and motion.angle == 0.0, "text can arrive without spinning")
	debate.court.shake()
	check(debate.court._shake == 0.0, "and the camera without shaking")
	player.play_from(TRIAL + "/opening")
	check(not is_instance_valid(player._shutter), "calm mode skips the shutter")
	player.screen._court.speak("jonas")
	check(player.screen._court.is_settling(), "calm mode cuts directly to the speaker")
	Options.reset()
	check(TextStyle.syllables("été") == 2.0, "accented vowels count")


func _check_options_page() -> void:
	player.show_title()
	await _frames(2)
	player.screen._waiting = false
	player.screen._show_menu()
	player.screen.open_options()
	var page: OptionsPage = player.screen._page
	for title: String in OptionsPage.PAGES:
		page.show_page(title)
		check(page._list.get_child_count() > 3, "there is a page for %s" % title)
	page.show_page("reading")
	var size_button: Button
	for row in page._list.get_children():
		if row.get_child_count() > 1 and row.get_child(1).get_meta("option", "") == "text_size":
			size_button = row.get_child(1)
	size_button.pressed.emit()
	check(Options.now.text_size == 1.2 and size_button.get_theme_font_size("font_size") == 24, "larger text shows at once")
	page.show_page("controls")
	var row: Control = page._list.get_child(2)
	row.get_child(1).get_child(0).pressed.emit()
	check(not page._waiting.is_empty(), "a control waits for a button")
	var event := Controls._key(KEY_H)
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(3)
	check(Controls.first_event("trial_use", false).physical_keycode == KEY_H and page._waiting.is_empty(), "and takes the next one pressed")
	Options.reset()
	Controls.use({})
	page.closed.emit()
	await _frames(2)
	check(player.screen._front.visible, "and back leads to the menu")


func _check_reading() -> void:
	Options.now.text_speed = "instant"
	Options.now.auto_read = true
	Options.now.captions = true
	player.play_from(GAME + "chapters/ch1/chapter.toml/arrival")
	var scene: Control = player.screen
	await _frames(2)
	check(not scene._typing, "text can appear at once")
	var first: String = scene._text.text
	for i in 900:
		if scene._text.text != first:
			break
		await process_frame
	check(scene._text.text != first, "and move on by itself")
	scene._todo.push_front({ text = "Listen.", caption = "a distant bell" })
	scene._next()
	check(scene._caption.visible and scene._caption.text.contains("distant bell"), "sounds can have captions")
	Options.reset()


func _check_skipping() -> void:
	player.play_from(TRIAL + "/time_of_death")
	player.pause()
	var says := func(of: Node, text: String) -> bool:
		return of.find_children("*", "Button", true, false).any(func(button: Button) -> bool: return button.text == text)
	check(not says.call(player._pause, "Skip this part"), "nothing can be skipped unless the player asks for it")
	player._unpause()
	Options.now.can_skip = true
	player.pause()
	check(says.call(player._pause, "Skip this part"), "then the pause menu offers it")
	player._pause.skip.emit()
	await _frames(3)
	check(player.runner.segment_id() != "time_of_death" and player.runner.error == "", "and skipping leads on to " + player.runner.segment_id())
	# Every part that can be lost can also be skipped.
	for path: String in [TRIAL, GAME + "chapters/ch2_quiet/mock_trial.toml"]:
		for id: String in player.content.data(path).segment:
			var type: String = player.content.segment_type(player.content.data(path).segment[id])
			if player.content.types[type].definition.get("can_fail", false) and player.play_from(path + "/" + id):
				player._skip()
				await _frames(2)
				check(player.runner.error == "" and player.runner.segment_id() != id, "%s can be skipped" % id)
	player.play_from(TRIAL + "/time_of_death")
	player.screen.lose()
	for i in 200:
		if not player.screen is Segment:
			break
		await process_frame
	check(says.call(player.screen, "Skip this part"), "losing offers it as well")
	Options.reset()


func _check_credits() -> void:
	player.show_title()
	await _frames(2)
	player.screen.open_credits()
	var page: Control = player.screen._page
	var text := func() -> String: return " ".join(page._list.get_children().map(func(label: Label) -> String: return label.text))
	check(text.call().contains("The Stopped Clock") and text.call().contains("Godot"), "the credits name the game and its engines")
	page.show_licences()
	check(text.call().contains("Permission is hereby granted") and text.call().contains("FreeType"), "and show every licence that asks to be shown")
	page.closed.emit()
	await _frames(2)


func _check_language_choice() -> void:
	player.queue_free()
	await _frames(2)
	player = load("res://addons/trial_engine/player.tscn").instantiate()
	player.game_file = COPY + "/game.toml"
	root.add_child(player)
	await _frames(2)
	player.saves.folder = "user://saves/release_check"
	player._choose_language("de")
	await _frames(2)
	check(player.content.language == "de" and player.screen._page is OptionsPage, "the player can choose a language and stays in the options")
	check(player.screen._page.languages.size() == 2, "with both still on offer")
	player._choose_language("")
	await _frames(2)
	check(player.content.language == "" and player.content.term("new_game") == "New game", "and go back to the original")


## The guide's first part has to work exactly as written: the starter, with each of its files put in place.
func _check_guide() -> void:
	var made := _read_guide()
	check(made.size() > 18, "the guide gives whole files to copy (%d)" % made.size())
	_copy_folder("res://starter/game", GUIDE_GAME)
	for path: String in made:
		_write(GUIDE_GAME + path.trim_prefix("game"), made[path])
	var content := _open(GUIDE_GAME + "/game.toml")
	var checks := Checks.new(content)
	checks.run()
	check(checks.problems.is_empty(), "the guide's game has no mistakes: %s" % [checks.problems.map(Checks.describe)])
	check(checks.bot != null and checks.bot.endings.size() == 2, "and both its endings can be reached")
	# Every other example has to be readable, at least.
	var number := 0
	for part in FileAccess.get_file_as_string("res://addons/trial_engine/GUIDE.md").split("```toml\n").slice(1):
		number += 1
		var reader := preload("res://addons/trial_engine/content/toml_reader.gd").new()
		reader.parse(part.get_slice("```", 0))
		check(reader.error == "", "example %d in the guide can be read: %s" % [number, reader.error])


func _read_guide() -> Dictionary:
	var out := {}
	for part in FileAccess.get_file_as_string("res://addons/trial_engine/GUIDE.md").split("```toml\n").slice(1):
		var text := part.get_slice("```", 0)
		if text.begins_with("# game/"):
			out[text.get_slice("\n", 0).trim_prefix("# ")] = text
	return out
