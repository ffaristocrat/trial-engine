@tool
extends RefCounted
## Runs story graphs: starts a segment, takes its outcome, and follows the route. It shows nothing
## itself, and knows no segment type by name. The player screen and the route bot both use it.

const State := preload("../state/story_state.gd")

## Segments that only lead to other segments never reach the player. A loop of them would never stop.
const MAX_STEPS := 1000

var content: RefCounted
var state: State
## Where we are: one entry per nested graph, the innermost last: { graph, segment, pov }
var frames: Array = []
## How things stood on entering the current segment: { frames, state }. A segment that can be saved
## part way through adds `inside`, which is whatever it needs to carry on from there.
var snapshot := {}
## The same, but always from the very start of the segment: { frames, state }
var entry := {}
## Where in the current segment to carry on, or {} to begin it.
var inside := {}
## The name of the ending, once the first graph has ended.
var ending := ""
## What went wrong, if the story cannot go on.
var error := ""
## Every "graph/segment" entered by the last step, including those the player never sees.
var passed: PackedStringArray = []


func _init(of: RefCounted) -> void:
	content = of
	state = State.new(of)


func start(graph := "") -> void:
	var name: String = graph if graph != "" else content.game.start
	var path: String = content.find("graph", name, content.root + "/game.toml")
	if path == "":
		error = "there is no graph called '%s'" % name
		return
	_open_graph(path, "")
	_enter(content.data(path).start)


func is_over() -> bool:
	return ending != "" or error != ""


func graph() -> String:
	return frames[-1].graph


func segment_id() -> String:
	return frames[-1].segment


func segment() -> Dictionary:
	return content.data(graph()).segment[segment_id()]


func type() -> String:
	return content.segment_type(segment())


func place() -> String:
	return graph() + "/" + segment_id()


## Whether `failed` leads somewhere. If not, the segment is played again.
func can_fail_forward() -> bool:
	return segment().get("on", {}).has("failed")


## Ends the current segment and moves to the next one the player can see.
func finish(outcome: String) -> void:
	if is_over():
		return
	passed = []
	if outcome == "failed":
		# However a loss goes on, it does so in full health.
		if entry.has("state"):
			entry.state.health = -1
		state.data.health = -1
		if not can_fail_forward():
			retry()
			return
	var next := _leave(outcome)
	if next != "":
		_enter(next)


## Moves past a part the player would rather not play, as if they had got it right: the first outcome in
## the data that is possible now.
func skip() -> void:
	var rules: RefCounted = content.rules(type())
	var possible := {}
	for result: Dictionary in rules.results(segment(), content, graph(), state, func(now: State) -> String: return str(now.data)):
		possible.get_or_add(result.outcome, result.state)
	for way: Dictionary in rules.ways(segment(), content, graph()):
		if possible.has(way.outcome):
			state = possible[way.outcome]
			finish(way.outcome)
			return


## Topics of a segment that offers a choice of routes, as { index, route }. Each can be picked once.
func open_picks() -> Array:
	var out := []
	var key: String = content.types[type()].definition.get("picks", "")
	var routes: Array = segment().get(key, []) if key != "" else []
	for i in routes.size():
		var route: Dictionary = routes[i] if routes[i] is Dictionary else { to = routes[i] }
		if not state.data.visited.has("%s/%d" % [place(), i]) and _route_open(route):
			out.append({ index = i, route = route })
	return out


func pick(index: int) -> void:
	for open: Dictionary in open_picks():
		if open.index == index:
			passed = []
			state.data.visited["%s/%d" % [place(), index]] = true
			state.apply(open.route)
			_enter(open.route.to)
			return


## Back to how things were on entering this segment.
func retry() -> void:
	resume(entry)


## Goes to a saved position and enters its segment again.
func resume(save: Dictionary) -> void:
	error = ""
	ending = ""
	passed = []
	frames = save.frames.duplicate(true)
	# A save from an older version of the engine may lack something that has been added since.
	state = State.new(content)
	state.data.merge(save.state.duplicate(true), true)
	# The story may have changed since the save was made.
	while frames.size() > 0 and not content.files.has(frames[-1].graph):
		frames.pop_back()
	for i in frames.size():
		if not content.data(frames[i].graph).get("segment", {}).has(frames[i].segment):
			frames.resize(i + 1)
			frames[i].segment = content.data(frames[i].graph).start
			frames[i].erase("inside")
			save = {}
			break
	if frames.is_empty():
		start()
	elif save.has("inside"):
		# Part way through, so the effects of entering have already been applied.
		inside = save.inside.duplicate(true)
		entry = save.get("entry", {})
		_keep(inside)
		passed = [place()]
	else:
		_enter(frames[-1].segment)


## Remembers the current segment as it is now, so that a save or a reload carries on from here.
func checkpoint(where: Dictionary) -> void:
	_keep(where)


func _keep(where: Dictionary) -> void:
	if entry.is_empty():
		entry = { frames = frames.duplicate(true), state = state.data.duplicate(true) }
	snapshot = { frames = frames.duplicate(true), state = state.data.duplicate(true), inside = where.duplicate(true), entry = entry }


## Plays another graph in the middle of this segment, which carries on from `where` afterwards.
func play_graph(name: String, where: Dictionary) -> void:
	passed = []
	var path: String = content.find("graph", name, graph())
	if path == "":
		error = "there is no graph called '%s'" % name
		return
	frames[-1].inside = where.duplicate(true)
	frames[-1].entry = entry
	_open_graph(path, state.data.pov)
	_enter(content.data(path).start)


## The exact situation, without entering anything again. Used by the route bot.
func hold() -> Dictionary:
	return { frames = frames.duplicate(true), state = state.data.duplicate(true), snapshot = snapshot, entry = entry }


func put_back(held: Dictionary) -> void:
	error = ""
	ending = ""
	frames = held.frames.duplicate(true)
	state.data = held.state.duplicate(true)
	snapshot = held.snapshot
	entry = held.entry


func _open_graph(path: String, pov: String) -> void:
	frames.append({ graph = path, segment = "", pov = pov })
	var number: Variant = content.data(path).get("number")
	if number is int:
		state.data.chapter = number
	if content.data(path).has("trial"):
		state.data.health = -1


func _enter(id: String) -> void:
	inside = {}
	for step in MAX_STEPS:
		if not content.data(graph()).segment.has(id):
			error = "route to '%s', which does not exist in %s" % [id, graph().get_file()]
			return
		frames[-1].segment = id
		passed.append(place())
		snapshot = { frames = frames.duplicate(true), state = state.data.duplicate(true) }
		entry = snapshot
		var now := segment()
		if now.has("when") and not state.holds(now.when, graph()):
			id = _route("", true)
			if id == "":
				return
			continue
		state.data.pov = now.get("pov", frames[-1].pov)
		state.apply(now.get("do", {}))
		state.data.music = now.get("music", state.data.music)
		if now.has("graph"):
			var path: String = content.find("graph", now.graph, graph())
			if path == "":
				error = "there is no graph called '%s'" % now.graph
				return
			_open_graph(path, state.data.pov)
			id = content.data(path).start
		elif now.has("end"):
			var outcome: String = now.end
			state.data.visited[place()] = true
			if content.data(graph()).has("trial"):
				state.belongings("level").amount = state.belongings("level").get("amount", 0) + 1
			frames.pop_back()
			if frames.is_empty():
				ending = outcome
				return
			if frames[-1].has("inside"):
				# This graph was played in the middle of a segment, which now carries on.
				inside = frames[-1].inside
				entry = frames[-1].entry
				frames[-1].erase("inside")
				frames[-1].erase("entry")
				state.data.pov = segment().get("pov", frames[-1].pov)
				passed.append(place())
				_keep(inside)
				return
			id = _leave(outcome)
			if id == "":
				return
		elif content.types[type()].definition.has("picks") and open_picks().is_empty():
			id = _leave("done")
			if id == "":
				return
		else:
			return
	error = "this route never reaches anything to play: %s" % place()


## Marks the current segment as done and gives the next one, or "" if nothing handles the outcome.
func _leave(outcome: String) -> String:
	state.data.visited[place()] = true
	state.data.pov = frames[-1].pov
	return _route(outcome, false)


func _route(outcome: String, skipped: bool) -> String:
	var now := segment()
	var routes: Variant = now.get("next") if skipped else now.get("on", {}).get(outcome, now.get("next"))
	if routes == null:
		error = "nothing handles '%s' from '%s' in %s" % [outcome, segment_id(), graph().get_file()]
		return ""
	for route: Variant in (routes if routes is Array else [routes]):
		if route is String:
			return route
		if _route_open(route):
			state.apply(route)
			return route.to
	error = "no route matches after '%s' from '%s' in %s" % [outcome, segment_id(), graph().get_file()]
	return ""


func _route_open(route: Dictionary) -> bool:
	return not route.has("when") or state.holds(route.when, graph())
