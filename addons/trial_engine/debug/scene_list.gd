extends RefCounted
## Every scene of a story by chapter, and how things may stand on coming to each.
##
## The route bot finds the exact routes, but in a long story that takes minutes. Here the story is played
## through once, taking whatever is offered and the first answer listed, and then along the turnings that
## leaves out, coming to each place only a few times. That takes less than a second and gives each scene the
## flags, clues and bonds of one plausible player, which is what a jump needs.

const Runner := preload("../flow/runner.gd")
const State := preload("../state/story_state.gd")
const Conditions := preload("../content/conditions.gd")

const MAX_MS := 4000  # for playing it through; whatever that has not come to starts like the scene before it
const MAX_VISITS := 6

var content: RefCounted
## In the story's order: { title, graph, scenes: [{ place, graph, id, type, part, hint, when }] }
var chapters: Array[Dictionary] = []
## Every flag that anything sets or reads -> the folders of the files that do
var flags := {}
## Everyone the story ever makes the protagonist.
var players := {}

var _starts := {}  # place -> { frames, state }
var _parents := {}  # graph -> { graph, segment, midway }
var _visits := {}  # place -> { times, flags, picks }


func _init(of: RefCounted) -> void:
	content = of
	var start: String = content.find("graph", str(content.game.get("start", "")), content.root + "/game.toml")
	if start != "":
		_list(start, {}, {})
	players[content.game.get("protagonist", "")] = true
	for path: String in content.files:
		_find_flags(content.files[path].data, path.get_base_dir())
	_play_through()


## Where to start for a scene: { frames, state }, for Runner.resume.
func start_of(place: String) -> Dictionary:
	if _starts.has(place):
		return _starts[place].duplicate(true)
	# No route was found to it, so it starts the way the last scene before it in its file does.
	var graph := place.get_base_dir()
	var near := {}
	for id: String in content.data(graph).get("segment", {}):
		if id == place.get_file() and not near.is_empty():
			break
		if _starts.has(graph + "/" + id):
			near = _starts[graph + "/" + id]
	if near.is_empty():
		near = _start_of_graph(graph)
	near = near.duplicate(true)
	near.frames[-1].segment = place.get_file()
	return near


## The fewest changes to `data` that make a scene's condition hold, as names in conditions -> values. {} if it
## holds already, and null if this cannot tell how.
func changes_for(scene: Dictionary, data: Dictionary) -> Variant:
	if scene.when == "":
		return {}
	var state := State.new(content)
	state.data = data
	var out: Variant = _wanted(Conditions.parse(scene.when).tree, true, state, scene.graph)
	if out == null:
		return null
	# What one half of a condition needs may be what the other cannot have.
	var tried := state.copy()
	change(tried.data, out, scene.graph)
	return out if tried.holds(scene.when, scene.graph) else null


## Makes changes such as { "flag.lied": true, "has.key": false, "bond.mira": 3 } to a state's data.
func change(data: Dictionary, changes: Dictionary, graph := "") -> void:
	var state := State.new(content)
	state.data = data
	for name: String in changes:
		var of := name.get_slice(".", 1)
		var value: Variant = changes[name]
		match name.get_slice(".", 0):
			"flag":
				state.apply({ ("set" if value else "clear"): of })
			"has":
				if state.has_item(of) != value:
					state.apply({ ("give" if value else "take"): of })
			"bond":
				state.belongings("bonds")[of] = value
			"count":
				state.data.get_or_add("counts", {})[of] = value
			"skill":
				if value:
					state.belongings("skills")[of] = true
				else:
					state.belongings("skills").erase(of)
			"visited":
				if value:
					state.data.visited[graph + "/" + of] = true
				else:
					state.data.visited.erase(graph + "/" + of)
			"time":
				state.data.night = value == (of == "night")


func _wanted(tree: Array, truth: bool, state: State, graph: String) -> Variant:
	match tree[0]:
		"not":
			return _wanted(tree[1], not truth, state, graph)
		"and", "or":
			var one: Variant = _wanted(tree[1], truth, state, graph)
			var other: Variant = _wanted(tree[2], truth, state, graph)
			if (tree[0] == "and") == truth:
				# Both are needed, and they must not pull one name two ways.
				if one == null or other == null:
					return null
				for name: String in one:
					if other.has(name) and other[name] != one[name]:
						return null
				return one.merged(other)
			if one == null or (other != null and other.size() < one.size()):
				return other
			return one
		"name":
			var now: Variant = state.peek(tree[1], graph)
			if (now != null and bool(now)) == truth:
				return {}
			match tree[1].get_slice(".", 0):
				"flag", "has", "skill", "visited", "time":
					return { tree[1]: truth }
				"bond", "count":
					return { tree[1]: int(truth) }
			return null
		"number":
			return {} if bool(tree[1]) == truth else null
	# A comparison, which can be met if it is of a bond or a count with a number.
	if tree[1][0] != "name" or tree[2][0] != "number":
		return null
	var name: String = tree[1][1]
	var number: int = tree[2][1]
	var now := int(state.peek(name, graph))
	for value: int in [now, number, number + 1, number - 1]:
		var met: bool = { ">=": value >= number, "<=": value <= number, "==": value == number, "!=": value != number,
				"<": value < number, ">": value > number }[tree[0]]
		if met == truth:
			if value == now:
				return {}
			return { name: value } if name.get_slice(".", 0) in ["bond", "count"] else null
	return null


## Whether the story was found to come to a scene by itself.
func is_reached(place: String) -> bool:
	return _starts.has(place)


## The flags that the files of a chapter set or read.
func flags_near(graph: String) -> Dictionary:
	var out := {}
	for flag: String in flags:
		for folder: String in flags[flag]:
			if (folder + "/").begins_with(graph.get_base_dir() + "/"):
				out[flag] = true
				break
	return out


func _start_of_graph(graph: String) -> Dictionary:
	if not _parents.has(graph):
		return { frames = [{ graph = graph, segment = "", pov = "" }], state = State.new(content).data }
	var parent: Dictionary = _parents[graph]
	var out := start_of(parent.graph + "/" + parent.segment)
	if parent.midway:
		out.frames[-1].inside = {}
		out.frames[-1].entry = {}
	out.frames.append({ graph = graph, segment = "", pov = "" })
	return out


## Adds the scenes of a graph and of those inside it. A graph with a number is a chapter of its own, and one
## without, such as a trial, is a part of the chapter that it is played in.
func _list(graph: String, chapter: Dictionary, seen: Dictionary) -> void:
	if seen.has(graph):
		return
	seen[graph] = true
	var data: Dictionary = content.data(graph)
	var name: String = data.get("title", graph.get_file().get_basename().capitalize())
	var part := ""
	if data.has("number") or chapter.is_empty():
		chapter = { title = "%s. %s" % [data.number, name] if data.has("number") else name, graph = graph, scenes = [], loose = not data.has("number") }
		chapters.append(chapter)
	else:
		part = graph.get_file().get_basename().capitalize()
	var after := []
	for id: String in data.get("segment", {}):
		var segment: Dictionary = data.segment[id]
		if segment.has("graph"):
			var inner: String = content.find("graph", segment.graph, graph)
			if inner != "":
				_parents.get_or_add(inner, { graph = graph, segment = id, midway = false })
				after.append(inner)
			continue
		var type: String = content.segment_type(segment)
		if type == "" or segment.has("end"):
			continue
		chapter.scenes.append({ place = graph + "/" + id, graph = graph, id = id, type = type, part = part,
				hint = _hint(segment, type, graph), when = segment.get("when", "") })
		for inner: String in content.rules(type).plays(segment, content, graph):
			_parents.get_or_add(inner, { graph = graph, segment = id, midway = true })
			after.append(inner)
	for inner: String in after:
		# Whatever a graph without a number leads to stands by itself, unless it is inside a chapter.
		_list(inner, {} if chapter.loose else chapter, seen)
	if chapter.scenes.is_empty():
		chapters.erase(chapter)


## The first words of a scene, to know it by.
func _hint(segment: Dictionary, type: String, graph: String) -> String:
	if segment.get(type) is String:
		for line: Variant in content.get_named(type, segment[type], graph).get("lines", []):
			if line is Dictionary and line.get("text") is String:
				return RegEx.create_from_string("\\[[^\\]]*\\]").sub(line.text, "", true).strip_edges().left(90)
	return ""


func _find_flags(value: Variant, folder: String) -> void:
	if value is String:
		var at: int = value.find("flag.")
		while at >= 0:
			var end := at + 5
			while end < value.length() and (value[end] == "_" or value[end].is_valid_identifier() or value[end].is_valid_int()):
				end += 1
			if end > at + 5 and (at == 0 or value[at - 1] in [" ", "("]):
				flags.get_or_add(value.substr(at + 5, end - at - 5), {})[folder] = true
			at = value.find("flag.", end)
	elif value is Array:
		for part: Variant in value:
			_find_flags(part, folder)
	elif value is Dictionary:
		for key: String in value:
			if key in ["set", "clear"]:
				for flag: Variant in (value[key] if value[key] is Array else [value[key]]):
					if flag is String:
						flags.get_or_add(flag, {})[folder] = true
			else:
				if key == "protagonist" and value[key] is String:
					players[value[key]] = true
				_find_flags(value[key], folder)


func _play_through() -> void:
	var until := Time.get_ticks_msec() + MAX_MS
	var runner := Runner.new(content)
	runner.start()
	var todo := [] if runner.is_over() else [runner.hold()]
	while not todo.is_empty() and Time.get_ticks_msec() < until:
		var here: Dictionary = todo.pop_back()
		runner.put_back(here)
		var place := runner.place()
		if not _starts.has(place):
			_starts[place] = { frames = here.snapshot.frames, state = here.snapshot.state }
		var picks := runner.open_picks()
		if not _is_news(place, runner.state.data.flags, picks.size()):
			continue
		var next := []
		if not picks.is_empty():
			for open: Dictionary in picks:
				runner.put_back(here)
				runner.pick(open.index)
				_add(runner, next)
		else:
			var ends := _ends(runner)
			for outcome: String in ends:
				runner.put_back(here)
				runner.state.data = ends[outcome]
				runner.finish(outcome)
				_add(runner, next)
			runner.put_back(here)
			for inner: String in content.rules(runner.type()).plays(runner.segment(), content, runner.graph()):
				runner.put_back(here)
				runner.play_graph(content.files[inner].name, {})
				_add(runner, next)
		# The last is taken up first, and the first way listed is the one to follow to the end.
		next.reverse()
		for coming: Dictionary in next:
			if coming.frames.size() == 1 and _visits.has(coming.frames[0].graph + "/" + coming.frames[0].segment):
				# Back at the menu that the whole game starts from. What else it offers is not part of this story.
				todo.push_front(coming)
			else:
				todo.append(coming)


func _add(runner: Runner, to: Array) -> void:
	if not runner.is_over():
		to.append(runner.hold())


## Coming to a place again is worth following only if something is set that was not before, or for a hub, if
## less of it is left.
func _is_news(place: String, now: Dictionary, picks: int) -> bool:
	var visits: Dictionary = _visits.get_or_add(place, { times = 0, flags = {}, picks = {} })
	var news: bool = visits.times == 0 or not visits.picks.has(picks)
	for flag: String in now:
		news = news or not visits.flags.has(flag)
	if not news or (visits.times >= MAX_VISITS and visits.picks.has(picks)):
		return false
	visits.times += 1
	visits.picks[picks] = true
	visits.flags.merge(now)
	return true


## The ways out of the current segment, best first: outcome -> the state it leaves.
func _ends(runner: Runner) -> Dictionary:
	var state := runner.state
	var graph := runner.graph()
	var rules: RefCounted = content.rules(runner.type())
	# With all states taken for the same, rules make every change that is on offer rather than try them one by one.
	state.watch = { names = {}, also = {}, shield = {}, hit = "", hit_name = "", strays = {} }
	var found := {}
	for result: Dictionary in rules.results(runner.segment(), content, graph, state, func(_state: RefCounted) -> String: return ""):
		if not found.has(result.outcome):
			result.state.data.erase("maybe")
			result.state.data.erase("decided")
			found[result.outcome] = result.state.data
	state.watch = null
	var out := {}
	for way: Dictionary in rules.ways(runner.segment(), content, graph):
		if found.has(way.outcome):
			out[way.outcome] = found[way.outcome]
	out.merge(found)
	if runner.can_fail_forward():
		out.get_or_add("failed", state.data)
	return out
