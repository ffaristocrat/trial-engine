extends SceneTree
## Tests the engine without a display. The last part plays the sample case through its real screens.
## Run: godot --headless --path . --fixed-fps 60 -s tests/engine_check.gd

const ENGINE := "res://addons/trial_engine/"
const GAME := "res://sample_game/"
const Reader := preload(ENGINE + "content/toml_reader.gd")
const Conditions := preload(ENGINE + "content/conditions.gd")
const Content := preload(ENGINE + "content/content.gd")
const Checks := preload(ENGINE + "content/checks.gd")
const State := preload(ENGINE + "state/story_state.gd")
const Runner := preload(ENGINE + "flow/runner.gd")
const RouteBot := preload(ENGINE + "flow/route_bot.gd")
const Saves := preload(ENGINE + "state/saves.gd")
const Markup := preload(ENGINE + "stage/markup.gd")
const SegmentContext := preload(ENGINE + "segments/segment_context.gd")

const TRIAL := "chapters/ch1/trial.toml"
const CHAPTER := "chapters/ch1/chapter.toml"
const DEBATE := "chapters/ch1/debates/time_of_death.toml"
const CLOCK := "chapters/ch1/scenes/library_clock.toml"
const WORLD := "chapters/ch1/investigation.toml"

## What went wrong, the file, the text to replace, what it becomes, the line it should be reported on
## (0 = any), and part of the message.
const MISTAKES := [
	["required clue removed", CHAPTER, "\"chime_log\", \"library_key\"]", "\"chime_log\"]", 0, "library_key"],
	["typo in a route", TRIAL, "= \"cover_story\"                #", "= \"cover_stroy\"                #", 14, "Did you mean 'cover_story'"],
	["typo in a flag", TRIAL, "not flag.knew_it_was_jammed", "not flag.knew_it_was_jamed", 38, "Did you mean 'knew_it_was_jammed'"],
	["debate outcome not handled", TRIAL, "on.sabotage = { to = \"questions\", set = \"knew_it_was_jammed\" }\n", "", 10, "sabotage"],
	["loop with no way out", TRIAL, "on.named_cass = \"reason\"", "on.named_cass = \"wrong_person\"", 0, "no ending can be reached"],
	["lie with a clue the debate lacks", DEBATE, "lie.chime_log =", "lie.chime_logs =", 31, "ammo"],
	["target not marked in the text", DEBATE, "The hands were [a]jammed with something[/a].", "The hands were jammed with something.", 36, "not marked"],
	["mark never closed", DEBATE, "with something[/a]", "with something", 34, "never closed"],
	["segment name used twice", TRIAL, "[segment.lie_exposed]", "[segment.opening]", 30, "twice"],
	["file setting at the bottom", TRIAL, "end = \"wrong_verdict\"", "end = \"wrong_verdict\"\nroom = \"courtroom_2\"", 112, "above the first"],
	["comma forgotten between lines", CLOCK, "nine exactly.\" },", "nine exactly.\" }", 4, "comma"],
	["closing quote forgotten", TRIAL, "\"Who stopped the clock?\"", "\"Who stopped the clock?", 66, "not closed"],
	["text without quotes", TRIAL, "pov = \"jonas\"", "pov = jonas", 82, "quotes"],
	["colon instead of =", TRIAL, "pov = \"jonas\"", "pov: \"jonas\"", 82, "instead of ':'"],
	["closing bracket forgotten", CLOCK, "	{ give = \"stopped_clock\" },\n]", "	{ give = \"stopped_clock\" },", 3, "never closed"],
	["choice without its branch", CLOCK, "\"leave_it\"]", "\"leave\"]", 6, "[branch.leave]"],
	["misspelled setting", CHAPTER, "must_find =", "must_fnd =", 0, "Did you mean 'must_find'"],
	["misspelled segment type", TRIAL, "reconstruct = \"the_night\"", "reconstuct = \"the_night\"", 0, "exactly one type"],
	["style that does not exist", "chapters/ch1/scenes/arrival.toml", "[shout]Welcome![/shout]", "[shoot]Welcome![/shoot]", 0, "Did you mean 'shout'"],
	["setting below a section", "chapters/ch1/debates/time_of_death.toml", "noise = \"This", "hint = \"late\"\nnoise = \"This", 0, "above the first [section]"],
	["duel whose last phrase cannot be hit", "chapters/ch1/duels/cass_presses.toml", "[a]Nobody else could have got in[/a]!", "Nobody else could have got in!", 0, "needs a part to hit"],
	["answer with nothing marked", "chapters/ch2_quiet/wind_the_clock.toml", "[a]Luck[/a] didn't", "Luck didn't", 0, "mark the words"],
	["speaker on both sides", "chapters/ch2_quiet/wind_the_clock.toml", "jonas.think = ", "mira.think = ", 0, "cannot speak for the other side"],
	["scene that does not exist", TRIAL, "scene = \"cover_story\"", "scene = \"cover_storey\"", 0, "no scene called"],
	["unknown speaker", CLOCK, "mira.sad", "myra.sad", 7, "Did you mean 'mira'"],
	["wrong kind of value", CHAPTER, "slots = 2 ", "slots = \"two\" ", 0, "whole number"],
	["broken condition", TRIAL, "when = \"has.wet_umbrella\"", "when = \"has.wet_umbrella and\"", 0, "a value is missing"],
	["condition on an unknown clue", TRIAL, "when = \"has.wet_umbrella\"", "when = \"has.wet_umbrela\"", 0, "Did you mean 'wet_umbrella'"],
	["clue nobody can find", WORLD, "spots.key_hook = { scene = \"key_hook\" }", "", 0, "gives the clue 'library_key'"],
	["marker that does not exist", WORLD, "at = \"landing\"", "at = \"lading\"", 0, "Did you mean 'landing'"],
	["room with no way in", "rooms/hall_2f.toml", "stairs = { to = \"greenhouse\", at = \"greenhouse_door\" }", "", 0, "no exit leads from"],
	["skill for a setting that does not exist", "skills.toml", "change.debate.aim_sway", "change.debate.aim_sawy", 0, "Did you mean 'aim_sway'"],
	["seat taken twice", "characters/cass/character.toml", "seat = 9", "seat = 7", 0, "already has seat 7"],
	["comic with a missing piece", "chapters/ch1/comics/the_night.toml", "gap = \"hairpin\"", "gap = \"hair_pin\"", 0, "no [piece.hair_pin]"],
	["place not in the picture", TRIAL, "answers.greenhouse", "answers.boathouse", 0, "nothing called 'boathouse'"],
	["culprit without a seat", "characters/cass/character.toml", "seat = 9", "# seat = 9", 0, "has no seat"],
	["rhythm with an unknown beat", "chapters/ch2_quiet/eight_strokes.toml", "d - - .", "d - - x", 0, "can only have"],
	["rhythm with three pieces", "chapters/ch2_quiet/eight_strokes.toml", "\"to the\", ", "", 0, "needs four pieces"],
	["unknown camera move", DEBATE, "camera = \"close\"", "camera = \"closer\"", 0, "Did you mean 'close'"],
	["unknown variant", WORLD, "variant = \"crime_scene\"", "variant = \"crime_scen\"", 0, "Did you mean 'crime_scene'"],
	["question nobody can answer", TRIAL, "answers.library_key = \"solved\"", "answers.mira_statement = \"solved\"", 0, "cannot be finished"],
	["segment nothing leads to", TRIAL, "next = \"ballot\"", "next = \"verdict\"", 0, "can never be reached"],
]

var failures := 0
var passed := 0
var _played_to_end := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_reader()
	_check_conditions()
	_check_markup()
	_check_sample()
	_check_mistakes()
	_check_runner()
	_check_kept_state()
	_check_looser_forms()
	_check_names()
	_check_bot_speed()
	_check_bot_free_time()
	_check_ammo()
	_check_walk_time()
	_check_orders()
	await _check_line_settings()
	_check_pack()
	await _check_playing()
	# A script error ends a check without failing it, so the last one says when it got to the end.
	check(_played_to_end, "the play-through got to its end")
	print("%d passed, %d failed" % [passed, failures])
	quit(1 if failures else 0)


func _until(done: Callable, frames: int) -> bool:
	for i in frames:
		if done.call():
			return true
		await process_frame
	return false


func check(good: bool, what: String) -> void:
	if good:
		passed += 1
	else:
		failures += 1
		print("FAILED: ", what)


func _check_reader() -> void:
	var reader := Reader.new()
	var data := reader.parse("""# comment
title = "a \\"quoted\\" \\u00e9 \\\\ # not a comment"
raw = 'C:\\new'
numbers = [1, -2, 3.5, 1_000,]   # trailing comma
nested = { a.b = 1, c = [ { d = true } ] }
[one.two]
"odd key" = 1
[[list]]
n = 1
[list.inner]
x = 1
[[list]]
n = 2
""" + "long = \"\"\"\nfirst \"line\"\nsecond \\\n   joined\"\"\"\nafter = 1\nraw_long = '''\nno \\escape'''\n")
	check(reader.error == "", "reads valid TOML: " + reader.error)
	check(data.get("title") == "a \"quoted\" é \\ # not a comment", "escapes")
	check(data.get("raw") == "C:\\new", "literal text")
	check(data.get("numbers") == [1, -2, 3.5, 1000], "numbers")
	check(data.get("nested") == { "a": { "b": 1 }, "c": [{ "d": true }] }, "nested tables")
	check(data.get("one") == { "two": { "odd key": 1 } }, "sections")
	check(data.list[0] == { n = 1, inner = { x = 1 } } and data.list[1].n == 2, "lists of sections")
	check(data.list[1].get("long") == "first \"line\"\nsecond joined" and data.list[1].get("after") == 1, "long text")
	check(data.list[1].get("raw_long") == "no \\escape", "long literal text")
	check(reader.lines["/list/1/after"] == 18, "lines are counted through long text")
	for wrong: Array in [["a = 1\na = 2", 2], ["a = { b = 1 }\na.c = 2", 2], ["a = [1\nb = 2", 1], ["[x\n", 1], ["a = \"\"\"never", 1], ["a = \"\\q\"", 1], ["a =", 1], ["= 1", 1]]:
		reader.parse(wrong[0])
		check(reader.error != "" and reader.error_line == wrong[1], "reports: %s (line %d: %s)" % [wrong[0].c_escape(), reader.error_line, reader.error])


func _check_conditions() -> void:
	var look := func(name: String) -> Variant: return { "flag.a": true, "flag.b": false, "bond.mira": 2, "chapter": 3 }.get(name)
	for pair: Array in [["flag.a", true], ["not flag.a", false], ["flag.b or flag.a and flag.b", false], ["(flag.b or flag.a) and not flag.b", true],
			["bond.mira >= 2 and chapter != 2", true], ["not bond.mira > 2", true], ["flag.missing", false], ["true", true]]:
		check(Conditions.holds(pair[0], look) == pair[1], "condition: " + pair[0])
	for wrong: String in ["flag.a and", "(flag.a", "flag.a flag.b", "and flag.a", "flag.a && flag.b", "", "bond.mira >= "]:
		check(Conditions.parse(wrong).error != "", "broken condition is caught: '%s'" % wrong)


func _check_markup() -> void:
	check(Markup.to_bbcode("[big]A [color=red]b[/color][/big] [[c]", {}, 20) == "[font_size=28]A [/font_size][color=red][font_size=28]b[/font_size][/color] [lb]c]", "marks become BBCode")


func _open(edits := {}) -> Content:
	var content := Content.new()
	content.open(GAME + "game.toml", edits)
	return content


func _check_sample() -> void:
	var checks := Checks.new(_open())
	checks.run()
	for problem in checks.errors():
		check(false, "the sample case is in order: " + Checks.describe(problem))
	check(checks.bot != null and checks.bot.endings.has("game_over"), "the sample case can be finished")


func _check_mistakes() -> void:
	var odd := FileAccess.get_file_as_string(GAME + CLOCK)
	for pair: Array in [["nine → exactly", 1], ["nine é — “exactly”", 0]]:
		var letters := Checks.new(_open({ GAME + CLOCK: odd.replace("nine exactly", pair[0]) }))
		letters.run()
		check(letters.problems.filter(func(problem: Dictionary) -> bool: return problem.message.contains("no font")).size() == pair[1], "letters browsers cannot show: " + pair[0])
	for mistake: Array in MISTAKES:
		var path: String = GAME + mistake[1]
		var text := FileAccess.get_file_as_string(path)
		if not text.contains(mistake[2]):
			check(false, "text to replace not found for: " + mistake[0])
			continue
		var checks := Checks.new(_open({ path: text.replace(mistake[2], mistake[3]) }))
		checks.run()
		var found := checks.errors().filter(func(problem: Dictionary) -> bool:
			return problem.message.contains(mistake[5]) and (mistake[4] == 0 or (problem.line == mistake[4] and problem.file == path)))
		check(found.size() > 0, "caught: %s. Instead: %s" % [mistake[0], "\n    ".join(checks.errors().map(Checks.describe))])


## Plays to a segment by always giving the listed outcomes.
func _play(content: Content, outcomes: Dictionary, until: String) -> Runner:
	var runner := Runner.new(content)
	runner.start()
	for i in 100:
		if runner.is_over() or runner.segment_id() == until:
			return runner
		var picks := runner.open_picks()
		if picks.size() > 0:
			runner.pick(picks[0].index)
			continue
		var segment := runner.segment()
		if segment.has("must_find"):
			runner.state.apply({ give = segment.must_find })
		runner.finish(outcomes.get(runner.segment_id(), content.rules(runner.type()).outcomes(segment, content, runner.graph())[0]))
	return runner


func _check_runner() -> void:
	var content := _open()
	var runner := _play(content, { time_of_death = "shield_mira" }, "cover_duel")
	check(runner.frames.size() == 3, "campaign, chapter and trial are nested")
	check(runner.state.look("chapter", "") == 1, "the chapter number is known")
	# Losing with a route moves on; losing without one starts again from the snapshot.
	runner.finish("failed")
	check(runner.segment_id() == "lie_exposed", "a routed loss moves on")
	runner = _play(content, {}, "time_of_death")
	runner.state.apply({ set = "changed_by_mistake", give = "wet_umbrella" })
	runner.finish("failed")
	check(runner.segment_id() == "time_of_death" and not runner.state.look("flag.changed_by_mistake", ""), "an unrouted loss starts again as it was")
	check(not runner.state.has_item("wet_umbrella") and runner.state.has_item("stopped_clock"), "a retry keeps what was there before")
	# Route effects and one-segment protagonists.
	runner = _play(content, { time_of_death = "sabotage", name_culprit = "named_mira" }, "wrong_person")
	check(runner.state.look("flag.knew_it_was_jammed", ""), "a route leaves its effects")
	check(runner.state.player() == "jonas" and runner.state.data.protagonist == "wren", "pov lasts for one segment")
	runner.finish("solved")
	check(runner.segment_id() == "name_culprit" and runner.state.player() == "wren", "the player is back afterwards")
	check(runner.state.look("visited.wrong_person", runner.graph()), "visited segments are remembered")
	# A hub asks each topic once, and skips those whose condition fails.
	runner = _play(content, { time_of_death = "sabotage" }, "questions")
	check(runner.open_picks().size() == 2, "closed topics are hidden")
	# A winning duel changes the ending.
	runner = _play(content, { time_of_death = "shield_mira", cover_duel = "won", name_culprit = "named_cass" }, "ch2_opening")
	check(runner.ending == "game_over" and runner.state.look("flag.mira_confided", ""), "the story can be played to the end")
	# Saves.
	var saves := Saves.new(content)
	saves.folder = "user://saves/engine_check"
	runner = _play(content, { time_of_death = "shield_mira" }, "cover_duel")
	check(saves.write("1", runner.snapshot, "test") == OK, "a save is written")
	var loaded := Runner.new(content)
	loaded.resume(saves.read("1"))
	check(loaded.place() == runner.place() and loaded.state.data == runner.state.data, "a save brings everything back")
	var early := saves.read("1")
	early.state.erase("met")
	loaded.resume(early)
	check(loaded.state.data.has("met") and loaded.state.has_item("stopped_clock"), "a save from before something was added still works")
	var old := saves.read("1")
	old.frames[-1].segment = "removed_since"
	loaded.resume(old)
	check(loaded.error == "" and loaded.segment_id() == "opening", "a save from before a change starts the graph again")
	check(saves.read("2").is_empty(), "an empty slot is empty")
	var file := FileAccess.open(saves.folder + "/2.save", FileAccess.WRITE)
	file.store_string("not a save")
	file.close()
	check(saves.read("2").is_empty(), "a damaged save is ignored")
	for name in DirAccess.get_files_at(saves.folder):
		DirAccess.remove_absolute(saves.folder + "/" + name)
	DirAccess.remove_absolute(saves.folder)
	# Protagonists own different things.
	var state := runner.state
	state.apply({ bond = { mira = 2 }, coins = 5, give = "ships_log" })
	state.apply({ protagonist = "jonas" })
	check(state.look("bond.mira", "") == 0 and state.has_item("ships_log"), "bonds belong to one protagonist, gifts are shared")
	state.apply({ protagonist = "wren", take = "ships_log" })
	check(state.look("bond.mira", "") == 2 and not state.has_item("ships_log"), "bonds return, and things can be taken")


## Flags that are cleared, numbers the story keeps, and skills in conditions.
func _check_kept_state() -> void:
	var state: State = State.new(_open())
	state.apply({ set = ["a", "b"], count = { clock = 60 } })
	state.apply({ clear = "a", count = { clock = 30 } })
	check(not state.look("flag.a", "") and state.look("flag.b", ""), "a flag can be cleared")
	check(state.look("count.clock", "") == 90 and state.look("count.other", "") == 0, "a count adds up, and starts at nothing")
	state.apply({ set_count = { clock = 1260 } })
	check(state.holds("count.clock >= 1260 and count.clock < 1380", ""), "a count can be set and compared")
	check(not state.look("skill.steady_hands", ""), "a skill nobody has learned is not held")
	state.belongings("skills")["steady_hands"] = true
	check(state.look("skill.steady_hands", ""), "a learned skill can be read")
	var trial := FileAccess.get_file_as_string(GAME + TRIAL)
	var counted := Checks.new(_open({ GAME + TRIAL: trial.replace("not flag.knew_it_was_jammed", "count.nothing >= 1") }))
	counted.run()
	check(counted.errors().any(func(problem: Dictionary) -> bool: return problem.message.contains("nothing ever counts")), "caught: a count nothing counts")


## A duel with no last phrase, a vote any answer settles, a longer drive and a team debate whose sides
## depend on the story are all in order.
func _check_looser_forms() -> void:
	var duel := GAME + "chapters/ch1/duels/cass_presses.toml"
	var mock := GAME + "chapters/ch2_quiet/mock_trial.toml"
	var team := GAME + "chapters/ch2_quiet/wind_the_clock.toml"
	var trial := FileAccess.get_file_as_string(GAME + TRIAL)
	var edits := {
		duel: FileAccess.get_file_as_string(duel).get_slice("[final]", 0),
		GAME + TRIAL: trial.replace("answers.cass = \"right\"\notherwise = \"wrong\"", "otherwise = \"right\""),
		mock: FileAccess.get_file_as_string(mock).replace("decoys = [\"Summer\", \"Spring\"] },",
				"decoys = [\"Summer\", \"Spring\"] },\n  { question = \"Who kept it?\", correct = \"Odell\", decoys = [\"Cass\"] },\n  { question = \"Until when?\", correct = \"Nine\", decoys = [\"Ten\"] },"),
		team: FileAccess.get_file_as_string(team).replace("ours = [\"wren\", \"mira\"]", "ours = [\"wren\", { who = \"mira\", when = \"not flag.mira_left\" }]")
				.replace("[[clash]]", "[[clash]]\nwhen = \"chapter >= 1\"") + "\n",
	}
	var content := _open(edits)
	var checks := Checks.new(content)
	checks.run()
	var about := checks.errors().filter(func(problem: Dictionary) -> bool:
		return not problem.message.contains("mira_left") and not problem.message.contains("wrong"))
	check(about.is_empty(), "the looser forms are in order. Instead: " + "\n    ".join(about.map(Checks.describe)))
	check(content.types.duel.rules.outcomes({ duel = "cass_presses" }, content, GAME + TRIAL) == ["won"], "a duel with no last phrase is won by its rounds")


func _check_names() -> void:
	# A name is looked up beside the file first, then in shared folders.
	var content := _open({ GAME + "scenes/finale.toml": "scene = \"opening\"\nlines = []" })
	check(content.find("scene", "opening", GAME + TRIAL).begins_with(GAME + "chapters/ch1"), "the nearest scene is used")
	check(content.candidates("graph", "trial", GAME + CHAPTER).size() == 1, "a chapter finds its own trial")


## A long trial with many choices that are asked about again at the end.
func _check_bot_speed() -> void:
	var text := "trial = \"long\"\nstart = \"ask_0\"\n"
	for i in 20:
		text += "[segment.ask_%d]\nchoice = \"?\"\noptions = [{ text = \"a\", outcome = \"a\" }, { text = \"b\", outcome = \"b\" }]\n" % i
		text += "on.a = { to = \"%s\", set = \"f%d\" }\non.b = \"%s\"\n" % [("ask_%d" % (i + 1)) if i < 19 else "check_0", i, ("ask_%d" % (i + 1)) if i < 19 else "check_0"]
	for i in 8:
		text += "[segment.check_%d]\nloadout = \"x\"\nwhen = \"flag.f%d\"\nnext = \"%s\"\n" % [i, i, ("check_%d" % (i + 1)) if i < 7 else "over"]
	text += "[segment.over]\nend = \"case_closed\"\n[segment.a]\nend = \"accomplice_spared\"\n[segment.b]\nend = \"wrong_verdict\"\n"
	var content := _open({ GAME + TRIAL: text })
	var started := Time.get_ticks_msec()
	var bot := RouteBot.new(content)
	var found := []
	bot.walk(func(_graph: String, _id: String, message: String) -> void: found.append(message))
	var took := Time.get_ticks_msec() - started
	print("a trial with a million routes: %d situations in %d ms" % [bot.situations, took])
	check(not bot.gave_up and found.is_empty() and took < 10000, "long trials stay quick to check: %s" % [found.slice(0, 3)])


## Many free times in a row, each of which can move every bond, and one question about a bond at the end.
func _check_bot_free_time() -> void:
	var text := "trial = \"long\"\nstart = \"free_0\"\n"
	for i in 16:
		text += "[segment.free_%d]\nfree_time = \"daily\"\nrooms = [\"hall_2f\", \"library\", \"greenhouse\"]\nnext = \"%s\"\n" % [i, ("free_%d" % (i + 1)) if i < 15 else "ask"]
	text += "[segment.ask]\nscene = \"opening\"\nnext = [{ to = \"close\", when = \"bond.mira >= 3\" }, \"far\"]\n"
	text += "[segment.close]\nend = \"case_closed\"\n[segment.far]\nend = \"wrong_verdict\"\n[segment.over]\nend = \"accomplice_spared\"\nwhen = \"bond.jonas >= 1\"\n"
	var content := _open({ GAME + TRIAL: text })
	var started := Time.get_ticks_msec()
	var bot := RouteBot.new(content)
	var found := []
	bot.walk(func(_graph: String, id: String, message: String) -> void: found.append(id + " " + message))
	var took := Time.get_ticks_msec() - started
	print("sixteen free times: %d situations in %d ms" % [bot.situations, took])
	check(not bot.gave_up and took < 10000 and bot.situations < 2000, "many free times in a row stay quick to check")
	check(bot.reached.has(GAME + TRIAL + "/close") and bot.reached.has(GAME + TRIAL + "/far"), "and is then tried both ways")
	check(bot.restarts == 0, "the walk knew beforehand what would be asked: %s" % [bot._always.keys()])
	# Walking routes that meet as one must find nothing else than walking each on its own.
	for edits: Dictionary in [{}, { GAME + TRIAL: text }]:
		var all := []
		for join: int in [1, 0, 2]:
			var each := RouteBot.new(_open(edits))
			each.join_routes = join > 0
			if join == 2:
				each._drop_every = 3  # and letting go of choices early must change nothing
			var said := {}
			each.walk(func(graph: String, id: String, message: String) -> void: said["%s/%s %s" % [graph, id, message.get_slice(" (route", 0)]] = true)
			var places := each.reached.keys()
			places.sort()
			all.append([said.keys(), places, each.endings.keys()])
			check(each.restarts == 0 and not each.gave_up, "the walk ends without beginning again")
		for each_found: Array in all:
			each_found[0].sort()
		check(all[0] == all[1], "routes walked as one find the same as routes walked apart")
		check(all[0] == all[2], "and the same when choices that are no longer held are let go of early")


## What the checks say about the story with `edits`, as text.
func _mistakes(edits: Dictionary) -> String:
	var checks := Checks.new(_open(edits))
	checks.run()
	return "\n".join(checks.errors().map(Checks.describe))


## Ammo that the player does not have is left out of a debate or a duel, so only an answer is needed.
func _check_ammo() -> void:
	var chapter := FileAccess.get_file_as_string(GAME + CHAPTER)
	var trial := FileAccess.get_file_as_string(GAME + TRIAL)
	var path := GAME + "chapters/ch1/debates/jonas_objects.toml"
	var debate := FileAccess.get_file_as_string(path)
	# A clue that only may be found, and that answers nothing in the debate.
	var decoy := { path: debate.replace("ammo = [", "ammo = [\"wet_umbrella\", ") }
	check(debate.contains("ammo = [") and _mistakes(decoy) == "", "ammo that may be missing and answers nothing is no mistake: " + _mistakes(decoy))
	# The same clue as the only answer: the debate cannot be won without it.
	decoy[path] = decoy[path].replace("weak.a = { library_key = \"solved\" }", "weak.a = { wet_umbrella = \"solved\" }") \
			.replace("weak.a = { chime_log = \"solved\" }", "weak.a = { wet_umbrella = \"solved\" }")
	check(_mistakes(decoy).contains("'wrong_person' cannot be finished") and _mistakes(decoy).contains("it takes 'wet_umbrella'"),
			"a debate whose only answer may be missing cannot be finished: " + _mistakes(decoy))
	# A duel's last phrase too, unless losing leads on.
	var lost := { GAME + CHAPTER: chapter.replace("\"chime_log\", \"library_key\"]", "\"chime_log\"]").replace("may_find = [", "may_find = [\"library_key\", ") }
	check(_mistakes(lost).contains("'who_had_key'") and not _mistakes(lost).contains("'cover_duel'"), "a duel that can be lost and go on needs no answer: " + _mistakes(lost))
	lost[GAME + TRIAL] = trial.replace("on.failed = \"lie_exposed\"", "")
	check(trial.contains("on.failed = \"lie_exposed\"") and _mistakes(lost).contains("'cover_duel' cannot be finished"),
			"a duel with nothing to answer its last phrase cannot be finished: " + _mistakes(lost))


## A walk with a time limit stops at it and says nothing, so a game need not wait for a long story.
func _check_walk_time() -> void:
	var text := FileAccess.get_file_as_string(GAME + TRIAL)
	var broken := { GAME + TRIAL: text.replace("answers.library_key = \"solved\"", "answers.mira_statement = \"solved\"") }
	var whole := Checks.new(_open(broken))
	whole.run()
	check(whole.errors().size() > 0 and not whole.bot.ran_out, "a walk without a time limit finds a mistake on a route")
	var none := Checks.new(_open(broken))
	none.run(0.0)
	check(none.errors().is_empty() and none.bot == null, "no time for the walk leaves it out")
	var bot := RouteBot.new(_open(broken), 0.0)
	var found := []
	bot.walk(func(_graph: String, _id: String, message: String) -> void: found.append(message))
	check(bot.ran_out and found.is_empty() and bot.find(GAME + TRIAL + "/opening").is_empty(), "a walk that runs out of time reports nothing")
	var short := Checks.new(_open(broken))
	short.run(0.001)
	check(short.bot.ran_out and short.errors().is_empty(), "nor do the checks then say that segments cannot be reached")
	var long := Checks.new(_open(broken))
	long.run(60.0)
	check(not long.bot.ran_out and long.errors().size() == whole.errors().size(), "with time enough, it finds the same")


## A route is found whichever order the situations are worked out in, and a scene that can be played until it
## has been played needs no trying both ways.
func _check_orders() -> void:
	var content := _open()
	var place := GAME + TRIAL + "/ballot"
	var shortest: Array = RouteBot.new(content).find(place).get("route", [])
	check(shortest.size() > 0 and shortest[-1] == place, "a route to a segment is found")
	for order: int in [RouteBot.BREADTH_FIRST, RouteBot.FURTHEST_FIRST, RouteBot.STORY_ORDER]:
		var bot := RouteBot.new(content)
		bot._order_by = order
		bot.join_routes = order == RouteBot.STORY_ORDER
		bot._explore(place)
		var route: Array = bot._route_to(bot._found) if bot._found >= 0 else []
		check(route.size() > 0 and route[-1] == place, "and in each order of working things out: %d" % order)
		if order == RouteBot.BREADTH_FIRST:
			check(route == shortest, "breadth first, it is the shortest")
	var state := State.new(content)
	state.watch = { names = { "flag.played": true }, also = {}, shield = {}, hit = "", hit_name = "", strays = {} }
	var play := func(now: State, _same: Callable) -> Array:
		now.apply({ set = "played" })
		return [now]
	check(state.offer_change("a scene", play, ["flag.played"], [], true), "a change can be left open")
	check(state.holds_before("not flag.played", "", [["a scene", ["flag.played"], []]]) and not state.interrupted(),
			"asking whether it may be made does not ask whether it has been")
	check(state.holds("not flag.played", "") and state.interrupted(), "but asking for anything else does")


## A game's own kind of scene can add settings to a line of dialogue, and acts on them itself.
func _check_line_settings() -> void:
	var path := GAME + "chapters/ch1/scenes/cover_story.toml"
	var text := FileAccess.get_file_as_string(path).replace("lines = [\n", "lines = [\n\t{ film = \"rain\" },\n")
	var opened := func(value: String, known: bool) -> Content:
		var content := _open({ path: text.replace("film = \"rain\"", "film = \"%s\"" % value) })
		if known:
			# As [line] in the segment.toml of a scene type in the game's own segments folder would.
			content.types.scene.definition.line = { film = { "type": "string", "enum": ["rain", "snow"] } }
		return content
	var mistakes := func(content: Content) -> String:
		var checks := Checks.new(content)
		checks.run()
		return "\n".join(checks.errors().map(Checks.describe))
	check(mistakes.call(opened.call("rain", false)).contains("no character called 'film'"), "a line setting that nothing adds is a mistake")
	check(mistakes.call(opened.call("rain", true)) == "", "a game's kind of scene can add a setting to lines: " + mistakes.call(opened.call("rain", true)))
	check(mistakes.call(opened.call("hail", true)).contains("'hail' is not one of"), "and its value is checked")
	var script := GDScript.new()
	script.source_code = "extends \"%ssegments/scene/scene.gd\"\nvar got := []\nfunc _command(name: String, value: Variant) -> void:\n\tgot.append([name, value, _box.visible])\n" % ENGINE
	script.reload()
	var scene: Control = script.new()
	root.add_child(scene)
	var runner := _play(opened.call("rain", true), {}, "time_of_death")
	scene.begin({ scene = "cover_story" }, SegmentContext.new(runner))
	await process_frame
	check(scene.got == [["film", "rain", false]], "the scene hands the setting to its script, with the text box out of the way: %s" % [scene.got])
	check(scene._text.get_parsed_text().contains("The log shows a chime at nine"), "and then goes on with the next line: " + scene._text.get_parsed_text())
	scene.free()


func _check_pack() -> void:
	var content := _open()
	var packed: Dictionary = Content.read_pack(content.pack())
	check(packed.files.size() == content.files.size() and packed.files[GAME + TRIAL].data == content.data(GAME + TRIAL), "an exported game holds the same data")


## Fires something, right or wrong, at a random target in the air.
func _argue(debate: Control) -> void:
	for statement: Dictionary in debate.flying:
		var targets: Array = statement.text.phrases.keys()
		if debate._over or statement.text.broken or randf() < 0.9:
			continue
		if statement.data.has("noise") or targets.is_empty():
			debate.land(statement, "")
			continue
		var target: String = targets.pick_random()
		if statement.data.get("absorb", {}).has(target):
			debate.absorb_phrase(statement, target)
			continue
		debate.choose(randi() % 4)
		if randf() < 0.4:
			debate.toggle_lie()
		debate.land(statement, target)
		return


func _play_minigame(game: Control) -> void:
	if game._over:
		return
	var right := randf() < 0.9
	if game.has_method("offers"):
		if game.is_listening():
			game._listening = 0.001
		else:
			game.choose(game._data.clash[game.clash].answer.keys()[0] if right else game.people().pick_random())
	elif game.has_method("press"):
		if game._hold > 0.0:
			return
		if game.assembling:
			for button: String in game.order:
				if game.order[button] == game.placed or randf() < 0.03:
					game.press(button)
					return
			return
		for note: Dictionary in game.notes:
			if not note.done:
				game.time = note.time
				if note.kind == "*":
					for i in note.need:
						game.press("l")
				else:
					game.press(note.kind if right else "?")
					if note.end > note.time:
						game.time = note.end + 0.001
						game._judge_passed()
				return
	elif game.has_method("pass_gate"):
		if game.gates_open:
			game.pass_gate(game.config.answers.keys()[0] if right else "nowhere")
		else:
			game.collect()
	else:
		if game.board.exposed(0):
			game.clear(game.board.footprints[0][0])
			return
		var best := Vector2i.ZERO
		for i: int in game.board.cells.size():
			var at := Vector2i(i % game.board.columns, i / game.board.columns)
			if game.group_at(at).size() > game.group_at(best).size() or game._kind(best) < 0:
				best = at
		game.clear(best)


func _fence(duel: Control) -> void:
	if duel._over:
		return
	if duel.in_rounds():
		for phrase: Dictionary in duel.flying:
			if not phrase.text.broken and randf() < 0.02:
				duel.direction = (duel.target_point(phrase.text) - duel.size / 2).normalized()
				duel.fire()
	elif randf() < 0.1:
		duel.choose(1)
		duel.direction = (duel.target_point(duel.last_phrase) - duel.size / 2).normalized()
		duel.fire()


func _fill_in(comic: Control) -> void:
	if comic._telling:
		comic._skip = true
		return
	if comic._over:
		return
	for index: int in comic.gaps():
		if not comic.placed.has(index):
			comic.pick_up(comic.panels()[index].gap)
			comic.put(index)
			return


## Plays through the real screens, pressing buttons at random, until every segment has been seen.
func _check_playing() -> void:
	seed(7)
	var player: Control = load(ENGINE + "player.tscn").instantiate()
	player.game_file = GAME + "game.toml"
	root.add_child(player)
	player.saves.folder = "user://saves/engine_check"
	await process_frame
	var wanted := {}
	for path: String in player.content.files:
		if player.content.files[path].kind == "graph":
			for id: String in player.content.data(path).segment:
				wanted[path + "/" + id] = true
	var seen := {}
	var games := 0
	while games < 40 and seen.size() < wanted.size():
		games += 1
		if games <= 3:
			player.new_game()
		else:
			# Whole games are slow, so the rest begin at something not seen yet.
			var unseen := wanted.keys().filter(func(place: String) -> bool: return not seen.has(place))
			if not player.play_from(unseen.pick_random()):
				check(false, "unseen segments can be reached")
				break
		for step in 20000:
			if player.runner.is_over():
				break
			for place in player.runner.state.data.visited:
				if wanted.has(place):
					seen[place] = true
			var screen: Control = player.screen
			if screen.has_method("use_named"):
				if screen.overlay != null:
					screen = screen.overlay
				else:
					# Walking around: use anything in the room, at random.
					var options: Array = screen.options()
					if options.size() > 0:
						screen.use_named(options.pick_random())
					await process_frame
					continue
			elif screen.has_method("land"):
				_argue(screen)
				await process_frame
				continue
			elif ["offers", "press", "pass_gate", "clear"].any(screen.has_method):
				_play_minigame(screen)
				await process_frame
				continue
			elif screen.has_method("spell"):
				if not screen._over and randf() < 0.3:
					screen.spell(screen.wanted().pick_random() if randf() < 0.9 else "?")
				await process_frame
				continue
			elif screen.has_method("target_point"):
				_fence(screen)
				await process_frame
				continue
			elif screen.has_method("step") and screen.court != null:
				if not screen._over:
					screen.step([-1, 1].pick_random())
					if randf() < 0.3:
						screen.choose(screen.selected)
				await process_frame
				continue
			elif screen.has_method("gaps"):
				_fill_in(screen)
				await process_frame
				continue
			elif screen.has_method("place_at") and screen._reticle != null:
				screen.submit((screen.config.answers.keys() + ["library", ""]).pick_random())
				await process_frame
				continue
			elif screen.get("_over") == true and not screen.has_method("use_named"):
				await process_frame
				continue
			elif screen.has_signal("finished") and screen.get("_playing") == true:
				screen._finish()
				await process_frame
				continue
			if screen.has_method("choices") and screen.choices().is_empty():
				screen.advance()
			else:
				var buttons := screen.find_children("*", "Button", true, false).filter(func(button: Button) -> bool:
					return not button.disabled and not button.is_queued_for_deletion())
				check(buttons.size() > 0, "%s can be finished" % player.runner.place())
				if buttons.is_empty():
					break
				for button: Button in buttons:
					if button is CheckBox:
						button.button_pressed = randf() < 0.5
				buttons = buttons.filter(func(button: Button) -> bool: return not button is CheckBox)
				buttons.pick_random().pressed.emit()
			await process_frame
		check(player.runner.error == "", "no errors while playing: " + player.runner.error)
		for place in player.runner.state.data.visited:
			if wanted.has(place):
				seen[place] = true
	var missing := wanted.keys().filter(func(place: String) -> bool: return not seen.has(place))
	print("%d games played, %d of %d segments seen" % [games, seen.size(), wanted.size()])
	check(missing.is_empty(), "every segment and ending was played: %s" % [missing])
	# Starting part way through.
	check(player.play_from(GAME + TRIAL + "/ballot", { give = ["mira_statement"] }), "play from the ballot")
	check(player.runner.segment_id() == "ballot" and player.runner.frames.size() == 3 and player.runner.state.has_item("mira_statement"), "the ballot starts inside its trial, with the chosen clue")
	player.runner.finish("right")
	player.runner.finish("done")
	check(player.runner.segment_id() == "quiet_morning", "the chosen clue changes the ending")
	check(not player.play_from(GAME + TRIAL + "/nowhere"), "an unknown place is refused")
	# A real video plays and ends by itself.
	var chapter := FileAccess.get_file_as_string(GAME + CHAPTER).replace("movies/ch1_discovery.tscn", "../tests/test_movie.ogv")
	var whole: RefCounted = player.content
	player.content = _open({ GAME + CHAPTER: chapter })
	check(player.play_from(GAME + CHAPTER + "/discovery") and player.screen._video != null, "a video is found and loaded")
	check(await _until(func() -> bool: return player.runner.segment_id() == "investigation", 600), "a video plays to its end and moves on")
	player.content = whole
	# The pause menu saves, and Continue brings the game back.
	player.new_game()
	await process_frame
	player.pause()
	await process_frame
	player._pause.save_game.emit("2")
	player._unpause()
	player.load_game("2")
	check(player.runner.segment_id() == "arrival", "a manual save loads")
	player.queue_free()
	await process_frame
	await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "no screens are left behind")
	for name in DirAccess.get_files_at("user://saves/engine_check"):
		DirAccess.remove_absolute("user://saves/engine_check/" + name)
	DirAccess.remove_absolute("user://saves/engine_check")
	_played_to_end = true
