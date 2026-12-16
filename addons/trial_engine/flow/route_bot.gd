@tool
extends RefCounted
## Plays every route through the story without showing anything. Two routes count as one as soon as
## no later condition can tell them apart, which keeps long stories quick to check.

const Runner := preload("runner.gd")
const State := preload("../state/story_state.gd")
const Conditions := preload("../content/conditions.gd")

const MAX_SITUATIONS := 100000

var content: RefCounted
## "graph/segment" -> how many different situations it was entered in
var reached := {}
## Endings of the whole story -> a route to each, as a list of "graph/segment"
var endings := {}
var situations := 0
var gave_up := false

var _asked: PackedStringArray = []  # what conditions read, other than visited.x
var _asked_visits: PackedStringArray = []  # "graph/segment" that some visited.x reads
var _nodes: Array[Dictionary] = []  # { held, before, passed, place, leads: [indexes], ends }


func _init(of: RefCounted) -> void:
	content = of
	var visits := {}
	for path: String in content.files:
		# Conditions in other files, such as a clue's versions, never decide where a route goes.
		if content.files[path].kind in ["graph", "scene", "world", "room", "debate", "duel"]:
			_collect(content.files[path].data, visits)
	for path: String in content.files:
		if content.files[path].kind == "graph":
			for id: String in visits:
				if content.data(path).get("segment", {}).has(id):
					_asked_visits.append(path + "/" + id)


## Calls `report` with (graph path, segment, message) for each problem found.
func walk(report: Callable) -> void:
	_explore(report, "")
	_find_traps(report)


## A route to a segment: { snapshot, route }. Empty if no route reaches it.
func find(place: String) -> Dictionary:
	_explore(func(_graph: String, _id: String, _message: String) -> void: pass, place)
	if _nodes.size() > 0 and place in _nodes[-1].passed:
		return { snapshot = _nodes[-1].snapshot, route = _route_to(_nodes.size() - 1) }
	return {}


## Breadth first, so the first route to anything is also the shortest.
func _explore(report: Callable, until: String) -> void:
	var runner := Runner.new(content)
	var seen := {}
	runner.start()
	_arrive(runner, -1, seen, report)
	var next := 0
	while next < _nodes.size():
		if until != "" and until in _nodes[-1].passed:
			return
		if _nodes.size() > MAX_SITUATIONS:
			gave_up = true
			break
		var node := _nodes[next]
		var index := next
		next += 1
		if node.ends:
			continue
		for result: Dictionary in _results(node, runner, index, report):
			runner.put_back(node.held)
			if result.has("pick"):
				runner.pick(result.pick)
			else:
				runner.state.data = result.state.data
				runner.finish(result.outcome)
			_arrive(runner, index, seen, report)
			if until != "" and until in _nodes[-1].passed:
				return
	situations = _nodes.size()


func _arrive(runner: Runner, from: int, seen: Dictionary, report: Callable) -> void:
	for place in runner.passed:
		reached[place] = reached.get(place, 0) + 1
	if runner.error != "":
		var at: Dictionary = runner.frames[-1]
		report.call(at.graph, at.segment, runner.error + _after(from))
		# Not an ending, but already reported, so it should not count as a trap too.
		_add(runner, from, true)
		return
	var key := "end " + runner.ending if runner.ending != "" else _key(runner)
	if seen.has(key):
		if from >= 0:
			_nodes[from].leads.append(seen[key])
		return
	seen[key] = _nodes.size()
	_add(runner, from, runner.ending != "")
	if runner.ending != "" and not endings.has(runner.ending):
		endings[runner.ending] = _route_to(_nodes.size() - 1)


func _add(runner: Runner, from: int, ends: bool) -> void:
	if from >= 0:
		_nodes[from].leads.append(_nodes.size())
	_nodes.append({ held = runner.hold() if not ends else {}, before = from, passed = runner.passed.duplicate(),
			snapshot = runner.snapshot, leads = [], ends = ends })


func _results(node: Dictionary, runner: Runner, index: int, report: Callable) -> Array:
	runner.put_back(node.held)
	var graph := runner.graph()
	var id := runner.segment_id()
	var picks := runner.open_picks()
	if picks.size() > 0:
		return picks.map(func(open: Dictionary) -> Dictionary: return { pick = open.index })
	var segment := runner.segment()
	var type := runner.type()
	if type == "":
		return []
	var rules: RefCounted = content.rules(type)
	for path: String in rules.plays(segment, content, graph):
		for inner: String in content.data(path).get("segment", {}):
			reached[path + "/" + inner] = 1
	for clue: String in rules.needs(segment, content, graph):
		if not runner.state.has_item(clue):
			report.call(graph, id, "needs clue '%s', which the player may not have%s" % [clue, _after(index)])
	var out: Array = rules.results(segment, content, graph, runner.state, _state_key)
	if out.is_empty():
		report.call(graph, id, "cannot be finished: the player has nothing that answers it%s" % _after(index))
	if runner.can_fail_forward():
		out.append({ outcome = "failed", state = runner.state.copy() })
	return out


## Reports segments from which no ending can be reached any more.
func _find_traps(report: Callable) -> void:
	if gave_up:
		report.call(content.root + "/game.toml", "", "the story has too many different situations to check them all")
		return
	var sources := {}
	var todo := []
	var safe := {}
	for i in _nodes.size():
		for to: int in _nodes[i].leads:
			sources.get_or_add(to, []).append(i)
		if _nodes[i].ends:
			safe[i] = true
			todo.append(i)
	while todo.size() > 0:
		for from: int in sources.get(todo.pop_back(), []):
			if not safe.has(from):
				safe[from] = true
				todo.append(from)
	var told := {}
	for i in _nodes.size():
		if safe.has(i) or _nodes[i].leads.is_empty():
			continue
		var at: Dictionary = _nodes[i].held.frames[-1]
		var place: String = at.graph + "/" + at.segment
		if not told.has(place):
			told[place] = true
			report.call(at.graph, at.segment, "no ending can be reached from here%s" % _after(i))


func _key(runner: Runner) -> String:
	var where := runner.frames.map(func(frame: Dictionary) -> String: return "%s/%s/%s" % [frame.graph, frame.segment, frame.pov])
	return ">".join(where) + "|" + _state_key(runner.state)


## Only what later conditions and segments can tell apart.
func _state_key(state: State) -> String:
	var parts: PackedStringArray = [state.data.protagonist, str(state.data.chapter)]
	for name in _asked:
		var value: Variant = state.look(name, "")
		if value:
			parts.append("%s=%s" % [name, value])
	for place in _asked_visits:
		if state.data.visited.has(place):
			parts.append(place)
	# Topics already picked are remembered as "graph/segment/number".
	for place: String in state.data.visited:
		if place.get_file().is_valid_int():
			parts.append(place)
	if state.data.pov != "":
		parts.append("pov " + state.data.pov)
	parts.sort()
	return ",".join(parts)


func _collect(value: Variant, visits: Dictionary) -> void:
	if value is Array:
		for item: Variant in value:
			_collect(item, visits)
	elif value is Dictionary:
		for key: String in value:
			if key == "when" and value[key] is String:
				for name: String in Conditions.parse(value[key]).names:
					if name.begins_with("visited."):
						visits[name.trim_prefix("visited.")] = true
					elif not name in _asked:
						_asked.append(name)
			# Clues matter wherever they can be used, not only in conditions.
			elif key in ["ammo", "answers", "take"]:
				for clue: String in (value[key] if value[key] is Array else value[key].keys() if value[key] is Dictionary else [value[key]]):
					if not content.get_named("clue", clue).is_empty() and not "has." + clue in _asked:
						_asked.append("has." + clue)
			_collect(value[key], visits)


func _route_to(index: int) -> Array:
	var out := []
	while index >= 0:
		var steps: Array = Array(_nodes[index].passed)
		steps.append_array(out)
		out = steps
		index = _nodes[index].before
	return out


## The last few steps of a route, for a message.
func _after(index: int) -> String:
	if index < 0:
		return ""
	var steps := _route_to(index).map(func(place: String) -> String: return place.get_file())
	if steps.size() > 8:
		steps = ["..."] + steps.slice(-8)
	return " (route: %s)" % " > ".join(steps)
