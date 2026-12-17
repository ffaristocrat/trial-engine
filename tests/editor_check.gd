extends SceneTree
## Tests the parts of the editor tools that work outside the editor: suggestions and the graph's layout.
## Run: godot --headless --path . -s tests/editor_check.gd

const Content := preload("res://addons/trial_engine/content/content.gd")
const Suggest := preload("res://addons/trial_engine/editor/suggest.gd")
const GraphView := preload("res://addons/trial_engine/editor/graph_view.gd")

const GAME := "res://sample_game/"
const TRIAL := GAME + "chapters/ch1/trial.toml"
const CLOCK := GAME + "chapters/ch1/scenes/library_clock.toml"

var failures := 0
var passed := 0
var content := Content.new()
var suggest: Suggest


func _initialize() -> void:
	content.open(GAME + "game.toml")
	suggest = Suggest.new(content)
	# The | is where the cursor is.
	_expect(CLOCK, "lines = [\n	{ |", ["mira", "choice", "give"], ["next"])
	_expect(CLOCK, "lines = [\n	{ mira.|", ["sad", "default"], ["choice"])
	_expect(CLOCK, "lines = [\n	{ mira.sad = \"hello\", |", ["voice", "camera"], [])
	_expect(CLOCK, "lines = [\n	{ give = \"|", ["stopped_clock", "ships_log"], ["mira"])
	_expect(CLOCK, "lines = [\n	{ mira.sad = \"I [|", ["shout", "color"], ["mira"])
	_expect(CLOCK, "lines = [\n	{ mira.sad = \"I was |", [], ["stopped_clock"])
	_expect(TRIAL, "[segment.a]\nscene = \"|", ["opening", "verdict"], ["time_of_death"])
	_expect(TRIAL, "[segment.a]\nscene = \"opening\"\nnext = \"|\n[segment.newest]", ["a", "newest"], ["opening"])
	_expect(TRIAL, "[segment.a]\non.solved = \"|\n[segment.b]", ["a", "b"], [])
	_expect(TRIAL, "[segment.a]\n|", ["scene", "debate", "next"], ["must_find"])
	_expect(TRIAL, "[segment.a]\nexplore = \"investigation\"\n|", ["must_find", "rooms", "next"], ["debate"])
	_expect(TRIAL, "[segment.a]\nperson = \"Who?\"\nanswers.|", ["cass", "mira"], ["library_key"])
	_expect(TRIAL, "[segment.a]\npresent = \"What?\"\nanswers.|", ["library_key"], ["cass"])
	_expect(TRIAL, "[segment.a]\nmust_find = [\"chime_log\", \"|", ["library_key"], ["mira"])
	_expect(TRIAL, "[segment.a]\nnext = [{ to = \"a\", when = \"|", ["has.library_key", "flag.knew_it_was_jammed", "bond.mira", "visited.a"], ["library_key"])
	_expect(TRIAL, "[segment.a]\npov = \"|", ["jonas"], ["library_key"])
	_expect(TRIAL, "[segment.a]\nslots = |", [], ["scene", "next"])
	_expect(TRIAL, "# scene |", [], ["scene"])

	var routes := {}
	var segments: Dictionary = content.data(TRIAL).segment
	for id: String in segments:
		routes[id] = GraphView.routes_of(segments[id], content)
	var columns := GraphView.layers("opening", routes)
	check(columns[0] == ["opening"] and columns[1] == ["time_of_death"], "the graph begins at the start")
	var placed := []
	for column: Array in columns:
		placed.append_array(column)
	check(placed.size() == segments.size(), "every segment has a place, once")
	check(routes.time_of_death.map(func(route: Dictionary) -> String: return route.name) == ["solved", "sabotage", "shield_mira"], "outcomes are named")
	check(routes.questions[0].to == ["who_had_key"] and routes.verdict[0].to == ["ends_spared", "ends_closed"], "topics and conditional routes lead somewhere")
	routes["lost"] = []
	check(GraphView.layers("opening", routes)[-1] == ["lost"], "a segment nothing leads to still shows")
	print("%d passed, %d failed" % [passed, failures])
	quit(1 if failures else 0)


func check(good: bool, what: String) -> void:
	if good:
		passed += 1
	else:
		failures += 1
		print("FAILED: ", what)


func _expect(path: String, text: String, wanted: Array, unwanted: Array) -> void:
	var at := text.find("|")
	var before := text.left(at)
	var line := before.count("\n")
	var found := suggest.at(path, text.replace("|", "").split("\n"), line, before.get_slice("\n", line).length())
	var missing := wanted.filter(func(word: String) -> bool: return not word in found)
	var extra := unwanted.filter(func(word: String) -> bool: return word in found)
	check(missing.is_empty() and extra.is_empty() and (wanted.size() > 0 or found.is_empty()), "at '%s': missing %s, unwanted %s, got %d" % [text.c_escape(), missing, extra, found.size()])
