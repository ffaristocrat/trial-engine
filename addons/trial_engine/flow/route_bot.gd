@tool
extends RefCounted
## Plays every route through the story without showing anything. Four things keep long stories quick to check.
## Two routes count as one as soon as nothing that can still be asked from where they are tells them apart.
## A change the player may or may not have made, such as time spent with someone or a scene in a room, stays
## open until a condition asks about it, and only then is tried both ways. Routes that meet at the same
## segment are walked on as one, and told apart again only when a condition asks about a difference between
## them. And a number that only grows counts as the same once it is past everything it is compared with.
## Situations are worked out in the story's order, so that all the routes to a segment are there to be
## walked on as one before any goes on.
##
## What can still be asked is worked out from the files before the walk. The walk checks it as it goes: if
## something else is asked after all, that name is kept in mind everywhere and the walk begins again.

const Runner := preload("runner.gd")
const State := preload("../state/story_state.gd")
const Conditions := preload("../content/conditions.gd")

const MAX_SITUATIONS := 100000
## The orders in which situations can be worked out. In the story's order, every route to a segment has
## arrived there, and can be walked on as one with the others, before any of them goes on. Breadth first,
## the first route to anything is the shortest. Furthest first plays on as far as the story goes before it
## tries anything else, which soon comes to a segment late in a long story.
enum { STORY_ORDER, BREADTH_FIRST, FURTHEST_FIRST }
## How many situations `find` looks at for the shortest route, then for any route, before it walks every
## route the way `walk` does.
const FIND_SHORTEST := 3000
const FIND_ANY := 30000
## After this many new beginnings, everything that any condition reads is kept in mind everywhere.
const MAX_RESTARTS := 5
## Beyond this many ways to differ, two situations at the same segment are walked separately after all.
const MAX_CHOICE := 64
## With how many of the others that wait at its segment a situation is compared, to be walked on as one with
## them, before it is worked out. Those that came up next to it are the likeliest to fit.
const MAX_GATHERED := 64

var content: RefCounted
## "graph/segment" -> how many different situations it was entered in
var reached := {}
## Endings of the whole story -> a route to each, as a list of "graph/segment"
var endings := {}
var situations := 0
var gave_up := false
## True if the walk was given a time limit and stopped at it. Nothing it found until then is reported,
## because a route it had no time for could have shown otherwise.
var ran_out := false
## How often the walk began again because something was asked that the files did not lead it to expect.
var restarts := 0
## Whether routes that meet at the same segment are walked on as one. Without it the walk finds the same
## things more slowly, which is a way to check it.
var join_routes := true

var _nodes: Array[Dictionary] = []  # { held, before, passed, snapshot, leads: [indexes], ends }
var _told := []  # [graph, segment, message], passed on once the walk is over

## What the files say, by "graph/segment". Names are as State.seen_as gives them.
var _hard := {}  # place -> { name: true } that it can always ask
var _soft := {}  # place -> [[names asked, names changed]]: asked only if one of the changes can be asked about
var _routes := {}  # place -> { name: true } that it asks itself, not through the files it uses
var _leads := {}  # place -> [places its routes can lead to]
var _inner := {}  # place -> path of the graph it runs
var _hubs := {}  # place -> for each topic it offers, [what marks it as picked, the place it leads to]
var _ceiling := {}  # name of a number that only grows -> the value from which it always reads the same

## Worked out from those.
var _always := { protagonist = true, chapter = true }  # names every situation is told apart by
var _asked := {}  # every name that anything can ask about
var _asks := {}  # place -> { name: true } that can be asked while it is the current segment
var _near := {}  # where a route is -> the places with topics that can still be reached from there
var _plans := {}  # that and the topics already picked -> { where, live, names, visits, picks }
var _plan := {}  # the one in use
var _checked := {}  # steps from one plan to another that have been found in order
var _strays := {}  # names asked that the plan in use does not have
var _kept := {}  # id of an open change -> what it can ask about, of the names in _asked
var _order := {}  # place -> its number in the order in which the story comes to places
var _todo := {}  # where in that order -> { list: situations there still to be worked out, at: the next of them }
var _wheres: Array = []  # the keys of that, earliest first
var _order_by := STORY_ORDER
var _drop_every := 2000  # situations worked out between two looks for choices that are no longer held
var _most := MAX_SITUATIONS  # situations after which the walk gives up
## Situations that have not been worked out yet, and so can still be walked as one with others, in two ways:
var _waiting := {}  # what they must share for that, see `_shared` -> their indexes
var _alike := {}  # that, and the choices they already hold, see `_choices_held` -> their indexes
var _stands_for := {}  # key of a situation that is walked as part of another -> that other
var _fits := {}  # pairs of plans, the first of which asks nothing that the second does not
var _blocked := []  # [id, name] if making an open change asked about a difference between routes
var _made_up: PackedStringArray = []  # ids of the open changes that stand for such differences
var _probe: State  # for reading what data holds
var _wanted := ""  # the place that `find` is looking for
var _found := -1  # the first situation that came through it
var _numbers := {}  # id of an open change -> a number that stands for it in keys
var _numbered: PackedStringArray = []  # and back
var _until := INF  # on the clock in milliseconds: when to stop


## `seconds` is the longest that reading the story and walking it may take together. Where nobody should be
## kept waiting, as when a game starts, a walk that is not over by then is better left to the check.
func _init(of: RefCounted, seconds := INF) -> void:
	content = of
	_probe = State.new(of)
	if seconds < INF:
		_until = Time.get_ticks_msec() + seconds * 1000.0
	_find_ceilings()
	for path: String in content.files:
		if content.files[path].kind == "graph":
			var segments: Dictionary = content.data(path).get("segment", {})
			for id: String in segments:
				_study(path, id, segments[id])
			if _is_late():
				return
			_find_order(path)
	_solve()


func _is_late() -> bool:
	if Time.get_ticks_msec() > _until:
		ran_out = true
	return ran_out


## Calls `report` with (graph path, segment, message) for each problem found.
func walk(report: Callable) -> void:
	if not ran_out:
		_explore("")
	if ran_out:
		return
	for told: Array in _told:
		report.call(told[0], told[1], told[2])
	_find_traps(report)


## A route to a segment: { snapshot, route }. Empty if no route reaches it. It is the shortest route if that
## is soon found, and otherwise the first that is.
func find(place: String) -> Dictionary:
	if ran_out:
		return {}
	var joined := join_routes
	# Routes walked as one are told by the first of them, which need not be the shortest.
	for way: Array in [[BREADTH_FIRST, false, FIND_SHORTEST], [FURTHEST_FIRST, false, FIND_ANY], [STORY_ORDER, joined, MAX_SITUATIONS]]:
		_order_by = way[0]
		join_routes = way[1]
		_most = way[2]
		_explore(place)
		if _found >= 0 or not gave_up:
			break
	_order_by = STORY_ORDER
	join_routes = joined
	_most = MAX_SITUATIONS
	if _found >= 0:
		var snapshot: Dictionary = _nodes[_found].snapshot.duplicate(true)
		# Whatever was still open then has not been done.
		snapshot.state.erase("maybe")
		snapshot.state.erase("decided")
		return { snapshot = snapshot, route = _route_to(_found) }
	return {}


func _explore(until: String) -> void:
	while not _walk(until):
		# Something was asked that the files did not lead to expect, so situations may have been taken
		# for one that are not. With that kept in mind, everything is walked again.
		if ran_out:
			break
		restarts += 1
		_always.merge(_strays)
		if restarts > MAX_RESTARTS:
			for place: String in _asks:
				_always.merge(_asks[place])
		_solve()
	for id in _made_up:
		State.keep_open(id, {})
	_made_up = []
	_numbers = {}
	_numbered = []


## Numbers the segments of a graph in an order in which each comes after those that lead to it, as far as
## routes that turn back allow.
func _find_order(graph: String) -> void:
	var done := {}
	var last := []
	# Each step is a place and how many of its routes have been followed.
	var steps := [[graph + "/" + str(content.data(graph).get("start", "")), 0]]
	done[steps[0][0]] = true
	while not steps.is_empty():
		var step: Array = steps[-1]
		var leads: Array = _leads.get(step[0], []) + _hubs.get(step[0], []).map(func(pick: Array) -> String: return pick[1])
		if step[1] == leads.size():
			last.append(steps.pop_back()[0])
			continue
		step[1] += 1
		var next: String = leads[step[1] - 1]
		if not done.has(next) and _hard.has(next):
			done[next] = true
			steps.append([next, 0])
	last.reverse()
	for place: String in last:
		_order[place] = _order.size()


## Where a situation is in the story, for the order in which they are worked out. Earlier sorts first.
func _where_of(frames: Array) -> String:
	if _order_by == BREADTH_FIRST:
		return ""
	var out := ""
	for frame: Dictionary in frames:
		out += "%06d." % _order.get(frame.graph + "/" + frame.segment, 999999)
	return out


func _put_off(index: int, where: String) -> void:
	_nodes[index].where = where
	if not _todo.has(where):
		_todo[where] = { list = [], at = 0 }
		_wheres.insert(_wheres.bsearch(where), where)
	_todo[where].list.append(index)


## False if it has to begin again.
func _walk(until: String) -> bool:
	_nodes = []
	_told = []
	_strays = {}
	reached = {}
	endings = {}
	gave_up = false
	_waiting = {}
	_alike = {}
	_stands_for = {}
	_wanted = until
	_found = -1
	var runner := Runner.new(content)
	var seen := {}
	runner.start()
	_todo = {}
	_wheres = []
	_arrive(runner, -1, seen)
	var worked := 0
	while not _wheres.is_empty():
		if _found >= 0:
			return true
		if _nodes.size() > _most:
			gave_up = true
			break
		worked += 1
		if worked % 16 == 0 and _is_late():
			return false
		if worked % _drop_every == 0:
			_drop_choices()
		var here: Dictionary = _todo[_wheres[-1 if _order_by == FURTHEST_FIRST else 0]]
		if here.at == here.list.size():
			_todo.erase(_wheres.pop_back() if _order_by == FURTHEST_FIRST else _wheres.pop_front())
			continue
		var index: int
		if _order_by == FURTHEST_FIRST:
			index = here.list.pop_back()
		else:
			index = here.list[here.at]
			here.at += 1
		var node := _nodes[index]
		if node.done:
			continue  # walked on as part of another by now
		if node.has("shared"):
			_gather(index, seen)
			_stop_waiting(index)
		node.done = true
		for result: Dictionary in _results(node, runner, index):
			if result.has("open"):
				_split(node, index, result.open, result.name, runner, seen)
			else:
				_step(node, index, result, result.state.data if result.has("state") else node.held.state, runner, seen)
			if _found >= 0:
				return true
		# What it held is not needed again, and a long story has a great many situations.
		node.held = { frames = node.held.frames }
		if until == "":
			node.erase("snapshot")
		if not _strays.is_empty():
			return false
	situations = _nodes.reduce(func(count: int, node: Dictionary) -> int: return count + int(not node.has("into")), 0)
	return true


func _arrive(runner: Runner, from: int, seen: Dictionary) -> void:
	for place in runner.passed:
		reached[place] = reached.get(place, 0) + 1
	if runner.error != "":
		var at: Dictionary = runner.frames[-1]
		_told.append([at.graph, at.segment, runner.error + _after_route(from)])
		# Not an ending, but already reported, so it should not count as a trap too.
		_add(runner, from, true)
		return
	var before := _plan
	_plan = _plan_for(runner.frames, runner.state.data.visited)
	if from >= 0:
		_check_step(before, _plan)
	_forget(runner.state.data)
	var key := "end " + runner.ending if runner.ending != "" else _key(runner)
	var known: int = seen.get(key, _stands_for.get(key, -1))
	if known < 0 and join_routes and runner.ending == "" and from >= 0:
		known = _join(runner, key, seen)
	if known >= 0:
		if from >= 0:
			_nodes[from].leads.append(_now(known))
		return
	seen[key] = _nodes.size()
	_add(runner, from, runner.ending != "")
	if _found < 0 and _wanted in runner.passed:
		_found = _nodes.size() - 1
	if runner.ending != "":
		if not endings.has(runner.ending):
			endings[runner.ending] = _route_to(_nodes.size() - 1)
	elif join_routes:
		_nodes[-1].at = key.get_slice("|", 0) + "|"
		_nodes[-1].shared = _shared(runner.frames, runner.state.data)
		_wait(_nodes.size() - 1)


## Lets go of the choices that no situation still to be worked out holds. A long story makes a great many.
func _drop_choices() -> void:
	var held := {}
	for here: Dictionary in _todo.values():
		for i in range(here.at, here.list.size()):
			var node := _nodes[here.list[i]]
			if not node.done:
				held.merge(node.held.state.get("maybe", {}))
	var kept: PackedStringArray = []
	for id in _made_up:
		if held.has(id):
			kept.append(id)
		else:
			State.keep_open(id, {})
	_made_up = kept


## The situation that another is walked as part of by now, or that one itself.
func _now(index: int) -> int:
	while _nodes[index].has("into"):
		index = _nodes[index].into
	return index


## Lets a situation that has just come up be walked on together with one that is at the same segment and
## has not been worked out yet. The older one then stands for both: what the newer one has differently is
## kept with it as one more thing that it may be instead. Gives the older one, or -1 if there is none.
##
## Only one that holds the same choices already is taken here, because the two then differ in one thing
## and stay easy to tell apart. Two halves of what was told apart earlier come back together like that, and
## so do the halves of those. The others have their turn when the segment is worked out, in `_gather`.
func _join(runner: Runner, key: String, seen: Dictionary) -> int:
	var alike: String = _shared(runner.frames, runner.state.data) + _plan.where + _choices_held(runner.state.data)
	for into: int in _alike.get(alike, []):
		var held: Dictionary = _nodes[into].held
		_probe.data = held.state
		var before: String = _nodes[into].at + _state_key(_probe)
		var both := _with(held.state, runner.state.data)
		if both.is_empty():
			continue
		held.state = both
		_nodes[into].erase("sizes")
		_probe.data = both
		# The older one is now known by what it stands for. Its key from before, like the newer one's, only
		# leads to it: a situation that is split off again later may have either.
		seen.erase(before)
		_stands_for[before] = into
		_stands_for[key] = into
		seen[_nodes[into].at + _state_key(_probe)] = into
		_stop_waiting(into)
		return _wait(into, seen)
	return -1


## Puts a situation with those that can still be walked as one with others. If one of them holds the same
## choices, the two are made one at once, and so on with the choices which that one then holds. Gives the
## situation that it ends up in.
func _wait(index: int, seen := {}) -> int:
	while true:
		var node := _nodes[index]
		var sizes := _choice_sizes(index).keys()
		sizes.sort()
		_plan = _plan_for(node.held.frames, node.held.state.visited)
		var alike: String = node.shared + _plan.where + ("|" + "\n".join(sizes).md5_text() if not sizes.is_empty() else "|")
		var others: Array = _alike.get_or_add(alike, [])
		var into := -1
		for other: int in others:
			if _taken_in(other, index, seen):
				into = other
				break
		if into < 0:
			node.alike = alike
			others.append(index)
			_waiting.get_or_add(node.shared, []).append(index)
			return index
		_stop_waiting(into)
		index = into
	return index


func _stop_waiting(index: int) -> void:
	var node := _nodes[index]
	if node.has("alike"):
		_alike[node.alike].erase(index)
		_waiting[node.shared].erase(index)
		node.erase("alike")


## Lets one situation that has not been worked out yet be walked on as part of another. False if too much
## differs between them.
func _taken_in(into: int, index: int, seen: Dictionary) -> bool:
	var held: Dictionary = _nodes[into].held
	var gone: Dictionary = _nodes[index].held
	_plan = _plan_for(held.frames, held.state.visited)
	var both := _with(held.state, gone.state)
	if both.is_empty():
		return false
	for old: Array in [[into, held.state], [index, gone.state]]:
		_probe.data = old[1]
		var before: String = _nodes[old[0]].at + _state_key(_probe)
		seen.erase(before)
		_stands_for[before] = into
	held.state = both
	_nodes[into].erase("sizes")
	_probe.data = both
	seen[_nodes[into].at + _state_key(_probe)] = into
	_stop_waiting(index)
	_nodes[index].done = true
	_nodes[index].into = into
	_nodes[index].leads.append(into)
	_nodes[index].held = { frames = gone.frames }
	return true


## Before a situation is worked out, the others that wait at the same segment are taken into it as far as
## that goes, whatever choices they hold. No more routes come to this segment, unless the story turns back.
func _gather(index: int, seen: Dictionary) -> void:
	var node := _nodes[index]
	var plan := _plan_for(node.held.frames, node.held.state.visited)
	for other: int in _waiting.get(node.shared, []).slice(0, MAX_GATHERED + 1):
		if other == index or _nodes[other].done:
			continue
		var theirs := _plan_for(_nodes[other].held.frames, _nodes[other].held.state.visited)
		var pair: String = theirs.where + "|" + plan.where
		if not _fits.has(pair):
			_fits[pair] = plan.live.has_all(theirs.live.keys())
		if not _fits[pair]:
			continue  # more can be asked from there than from here
		if _is_too_much(_choice_sizes(index, plan), _choice_sizes(other, plan)):
			continue
		_taken_in(index, other, seen)
	_plan = plan


## For each choice that a waiting situation holds, in how many ways it can go, as seen from where a plan is:
## its own, if none is given. Kept until the situation changes, because every other one that waits at the
## segment is compared with it.
func _choice_sizes(index: int, plan := {}) -> Dictionary:
	var node := _nodes[index]
	_plan = plan if not plan.is_empty() else _plan_for(node.held.frames, node.held.state.visited)
	var sizes: Dictionary = node.get_or_add("sizes", {})
	if not sizes.has(_plan.where):
		sizes[_plan.where] = _sizes_in(node.held.state)
	return sizes[_plan.where]


func _sizes_in(data: Dictionary) -> Dictionary:
	var out := {}
	var ids := _choices_of(data)
	if not ids.is_empty():
		var told := _told_with_open(data)
		for id: String in ids:
			out[_same_choice(id, told)] = State.open_change(id).others.size() + 1
	return out


## Whether two situations differ in more ways than one choice may have. `_with` finds the same, slowly.
func _is_too_much(mine: Dictionary, theirs: Dictionary) -> bool:
	var here := 1
	var there := 1
	for choice: String in mine:
		if not theirs.has(choice):
			here *= mine[choice]
	for choice: String in theirs:
		if not mine.has(choice):
			there *= theirs[choice]
	return here + there > MAX_CHOICE


## The choices that some data holds, whichever way round: two situations that hold the same differ in
## nothing that those choices are about.
func _choices_held(data: Dictionary) -> String:
	var all := _sizes_in(data).keys()
	all.sort()
	return "|" + "\n".join(all).md5_text() if not all.is_empty() else "|"


## What two situations must have in common to be walked on as one: where they are, and who is played.
func _shared(frames: Array, data: Dictionary) -> String:
	return "%s|%s|%s|%s" % [frames.map(func(frame: Dictionary) -> String: return "%s/%s/%s" % [frame.graph, frame.segment, frame.pov]),
			data.pov, data.protagonist, data.chapter]


## What a state is told apart by, by name, with the changes that are still open for each name they touch.
## A state in which a change is open is not the same as one in which it has been made, or never will be.
func _told_with_open(data: Dictionary) -> Dictionary:
	_probe.data = data
	var out := _told_of(_probe)
	for id: String in data.get("maybe", {}):
		if not id.begins_with("instead "):
			var change := State.open_change(id)
			for name: String in change.changes.keys() + change.reads.keys():
				out["open:" + name] = out.get("open:" + name, "") + id + ";"
	return out


## The ids of the open changes that say what else some data may be instead. Each stands for a choice of
## its own: the data may be any combination of them.
func _choices_of(data: Dictionary) -> Array:
	return data.get("maybe", {}).keys().filter(func(id: String) -> bool: return id.begins_with("instead "))


## What a choice chooses between, whichever of those the data holds itself: two routes that hold the same
## choice need not be told apart by it.
func _same_choice(id: String, told: Dictionary) -> String:
	var choice := State.open_change(id)
	var held := {}
	for key: String in choice.told:
		held[key] = told.get(key)
	var first := JSON.stringify(held, "", true)
	# Asked again and again for the same choice while situations wait to be walked as one.
	var known: Dictionary = choice.get_or_add("same", {})
	if not known.has(first):
		var all := [first]
		for value: Dictionary in choice.values:
			all.append(JSON.stringify(held.merged(value, true), "", true))
		all.sort()
		known[first] = "|".join(all).md5_text()
	return known[first]


## Data that stands for all the states that `data` and `more` stand for, or {} if that would take too many
## words. `data` is kept as it is. What `more` has differently becomes one more choice: asked about, it
## turns the one state into the right ones again. Choices that both hold already stay as they are.
func _with(data: Dictionary, more: Dictionary) -> Dictionary:
	var told := _told_with_open(data)
	var told_there := _told_with_open(more)
	var mine := {}
	for id: String in _choices_of(data):
		mine[_same_choice(id, told)] = id
	# A choice that both hold may be held the other way round there. Turn it to the way it is held here.
	for id: String in _choices_of(more):
		var same: String = mine.get(_same_choice(id, told_there), "")
		if same != "" and State.open_change(same).told.keys().any(func(key: String) -> bool: return told.get(key) != told_there.get(key)):
			var theirs := State.open_change(id)
			for i in theirs.values.size():
				var now: Dictionary = told_there.merged(theirs.values[i], true)
				if theirs.told.keys().all(func(key: String) -> bool: return now.get(key) == told.get(key)):
					more = _regrouped(more, id, told_there, [i, -1] + range(theirs.values.size()).filter(func(other: int) -> bool: return other != i))
					told_there = _told_with_open(more)
					break
	var only_mine: Array = mine.values()
	var only_theirs := []
	var shared_told := {}
	for id: String in _choices_of(more):
		var same: String = mine.get(_same_choice(id, told_there), "")
		if same == "":
			only_theirs.append(id)
		else:
			only_mine.erase(same)
			shared_told.merge(State.open_change(same).told)
	# What is left differs. One new choice says how: any way of this one, or any way of the other.
	var here := _ways(only_mine)
	var there := _ways(only_theirs)
	if here.is_empty() or there.is_empty() or here.size() + there.size() > MAX_CHOICE:
		return {}
	var base := data.duplicate(true)
	for id: String in only_mine:
		base.maybe.erase(id)
	var plain := base.duplicate(true)
	var other := more.duplicate(true)
	for id: String in _choices_of(plain):
		plain.maybe.erase(id)
	for id: String in _choices_of(other):
		other.maybe.erase(id)
	# The changes still open are compared one by one, so that the choices here are left alone.
	plain.get_or_add("maybe", {})
	other.get_or_add("maybe", {})
	var to_there := _difference(plain, other, true)
	var from_there := _difference(other, plain, true)
	var differs := {}
	for key: String in told.keys() + told_there.keys():
		if told.get(key) != told_there.get(key) and not shared_told.has(key) and key != "maybe":
			differs[key] = true
	var new := { others = [], backs = [], values = [], changes = {}, told = {} }
	var found := {}
	var mark := ""
	for i in range(1, here.size() + there.size()):
		var way: Array = here[i] if i < here.size() else there[i - here.size()]
		var value: Dictionary = way[2]
		if i >= here.size():
			value = {}
			for key: String in differs.keys() + way[2].keys():
				var theirs_is: Variant = way[2][key] if way[2].has(key) else told_there.get(key)
				if theirs_is != told.get(key):
					value[key] = theirs_is
		var text := JSON.stringify(value, "", true)
		if value.is_empty() or found.has(text):
			continue  # the same as one that is already there
		found[text] = true
		mark += text
		new.values.append(value)
		new.others.append(way[0] if i < here.size() else _one_after_another(to_there, way[0]))
		new.backs.append(way[1] if i < here.size() else _one_after_another(way[1], from_there))
		for key: String in value:
			new.told[key] = true
			new.changes[key.trim_prefix("open:").get_slice("@", 0)] = true
	_tidied(base)
	for choice: Dictionary in _factors(new):
		base = _standing_for(base, choice, mark.md5_text() + str(choice.told.keys()))
	return base


## A choice as several, wherever it turns out to be every combination of things that have nothing to do with
## each other. Each of those is then a small choice of its own, and is the same choice on whatever route it
## came up.
func _factors(choice: Dictionary) -> Array:
	var out := []
	var found := true
	while found and choice.values.size() > 1:
		found = false
		# For each name, which of the states have the same as which. Names that always go together are one thing.
		var things := {}
		for key: String in choice.told:
			var pattern := ""
			var known := { "": 0 }
			for value: Dictionary in choice.values:
				pattern += "%d," % known.get_or_add("" if not value.has(key) else "=%s" % [value[key]], known.size())
			things.get_or_add(pattern, { keys = {}, kinds = known.size() }).keys[key] = true
		if things.size() < 2:
			break
		for thing: Dictionary in things.values():
			# If every kind of this thing comes with everything else there is, it is a choice of its own.
			var alone := _choice_of(choice, func(value: Dictionary) -> bool: return thing.keys.has_all(value.keys()))
			var rest := _choice_of(choice, func(value: Dictionary) -> bool: return not value.keys().any(func(key: String) -> bool: return thing.keys.has(key)))
			if alone.values.size() == thing.kinds - 1 and choice.values.size() + 1 == thing.kinds * (rest.values.size() + 1):
				out.append(alone)
				choice = rest
				found = true
				break
	if choice.values.size() > 0:
		out.append(choice)
	return out


## The ways of a choice that pass a test, as a choice.
func _choice_of(choice: Dictionary, wanted: Callable) -> Dictionary:
	var out := { others = [], backs = [], values = [], changes = {}, told = {} }
	for i in choice.values.size():
		if wanted.call(choice.values[i]):
			out.others.append(choice.others[i])
			out.backs.append(choice.backs[i])
			out.values.append(choice.values[i])
			for key: String in choice.values[i]:
				out.told[key] = true
				out.changes[key.trim_prefix("open:").get_slice("@", 0)] = true
	return out


## Every combination of some choices, as [change that makes it, change that undoes it, what it has differently].
## The first is none of them. Empty if there are too many.
func _ways(choices: Array) -> Array:
	var out := [[{ set = {}, gone = [], inside = {} }, { set = {}, gone = [], inside = {} }, {}]]
	for id: String in choices:
		var choice := State.open_change(id)
		if out.size() * (choice.others.size() + 1) > MAX_CHOICE:
			return []
		for way: Array in out.duplicate():
			for i in choice.others.size():
				out.append([_one_after_another(way[0], choice.others[i]), _one_after_another(choice.backs[i], way[1]), way[2].merged(choice.values[i])])
	return out


## Data with one more choice of what it may be instead: { others, backs, values, changes, told }. `others`
## are the changes that make it each of the other states, `backs` those that undo them, and `values` what
## each has differently, by what it is told apart by; `told` lists those, and `changes` their names.
func _standing_for(base: Dictionary, choice: Dictionary, mark: String) -> Dictionary:
	if choice.others.is_empty():
		return base
	var id := "instead " + mark
	choice.merge({ play = _play_instead, reads = {}, adds = {}, own = {}, whose = "", chapter = -1 })
	State.keep_open(id, choice)
	_made_up.append(id)
	base.get_or_add("maybe", {})[id] = true
	return base


## Never played: what is asked about a choice decides how it is split.
func _play_instead(state: State, _same: Callable) -> Array:
	return [state]


## Splits the states that a choice stands for by what they hold for a name, and gives one data for each
## value, which stands for all the states that have it.
func _apart_by(data: Dictionary, id: String, name: String) -> Array:
	var choice := State.open_change(id)
	var told := _told_with_open(data)
	# Which of them have which value. -1 is the state the data holds itself.
	var groups := {}
	for i in range(-1, choice.others.size()):
		var value := ""
		for key: String in [name, "open:" + name]:
			value += "%s|" % [told.get(key) if i < 0 or not choice.values[i].has(key) else choice.values[i][key]]
		groups.get_or_add(value, []).append(i)
	if groups.size() < 2:
		# It should have told them apart. One by one is always right.
		return range(-1, choice.others.size()).map(func(i: int) -> Dictionary: return _regrouped(data, id, told, [i]))
	return groups.values().map(func(group: Array) -> Dictionary: return _regrouped(data, id, told, group))


## Data that holds the first of some of the states a choice stands for, and stands for the rest of them.
## They are numbered as in the choice, and -1 is the state the data holds now.
func _regrouped(data: Dictionary, id: String, told: Dictionary, group: Array) -> Dictionary:
	var choice := State.open_change(id)
	var first: int = group[0]
	var new := { others = [], backs = [], values = [], changes = {}, told = {} }
	var to_first: Dictionary = { set = {}, gone = [], inside = {} } if first < 0 else choice.others[first]
	var from_first: Dictionary = { set = {}, gone = [], inside = {} } if first < 0 else choice.backs[first]
	for i: int in group.slice(1):
		# Seen from the first of the group: undo what made it, then make the other.
		new.others.append(from_first if i < 0 else choice.others[i] if first < 0 else _one_after_another(from_first, choice.others[i]))
		new.backs.append(to_first if i < 0 else choice.backs[i] if first < 0 else _one_after_another(choice.backs[i], to_first))
		var differs := {}
		for key: String in choice.told:
			var mine: Variant = told.get(key) if first < 0 or not choice.values[first].has(key) else choice.values[first][key]
			var theirs: Variant = told.get(key) if i < 0 or not choice.values[i].has(key) else choice.values[i][key]
			if mine != theirs:
				differs[key] = theirs
				new.told[key] = true
				new.changes[key.trim_prefix("open:").get_slice("@", 0)] = true
		new.values.append(differs)
	var one := _without(data, id)
	if first >= 0:
		one.get_or_add("maybe", {})
		_tidied(_patched(one, to_first))
	for part: Dictionary in _factors(new):
		one = _standing_for(one, part, ("%s %s %s" % [id, group, part.told.keys()]).md5_text())
	return one


func _tidied(data: Dictionary) -> Dictionary:
	if data.get("maybe", { 1: 1 }).is_empty():
		data.erase("maybe")
	return data


## One change that does what two do one after the other.
func _one_after_another(first: Dictionary, then: Dictionary) -> Dictionary:
	var out := { set = first.set.duplicate(), gone = first.gone.duplicate(), inside = first.inside.duplicate() }
	for key: Variant in then.set:
		out.set[key] = then.set[key]
		out.gone.erase(key)
		out.inside.erase(key)
	for key: Variant in then.gone:
		out.set.erase(key)
		out.inside.erase(key)
		if not key in out.gone:
			out.gone.append(key)
	for key: Variant in then.inside:
		if out.set.has(key) or key in out.gone:
			out.set[key] = _patched(out.set[key].duplicate(true) if out.set.get(key) is Dictionary else {}, then.inside[key])
			out.gone.erase(key)
		elif out.inside.has(key):
			out.inside[key] = _one_after_another(out.inside[key], then.inside[key])
		else:
			out.inside[key] = then.inside[key]
	return out


## What has to be done to one dictionary to make it another: { set, gone, inside }. Of the visits, only
## those that can still be asked about are compared.
func _difference(from: Dictionary, to: Dictionary, top := false) -> Dictionary:
	var out := { set = {}, gone = [], inside = {} }
	for key: Variant in to:
		if top and key == "decided":
			continue
		if top and key == "visited":
			out.inside[key] = { set = {}, gone = [], inside = {} }
			for place: String in _plan.visits + _plan.picks:
				if to.visited.has(place) and not from.visited.has(place):
					out.inside[key].set[place] = true
				elif from.visited.has(place) and not to.visited.has(place):
					out.inside[key].gone.append(place)
		elif not from.has(key):
			out.set[key] = to[key]
		elif from[key] is Dictionary and to[key] is Dictionary:
			var inner := _difference(from[key], to[key])
			if not (inner.set.is_empty() and inner.gone.is_empty() and inner.inside.is_empty()):
				out.inside[key] = inner
		elif from[key] != to[key]:
			out.set[key] = to[key]
	for key: Variant in from:
		if not to.has(key) and not (top and key == "decided"):
			out.gone.append(key)
	return out


func _patched(data: Dictionary, patch: Dictionary) -> Dictionary:
	for key: Variant in patch.set:
		data[key] = patch.set[key].duplicate(true) if patch.set[key] is Dictionary or patch.set[key] is Array else patch.set[key]
	for key: Variant in patch.gone:
		data.erase(key)
	for key: Variant in patch.inside:
		_patched(data.get_or_add(key, {}), patch.inside[key])
	return data


func _add(runner: Runner, from: int, ends: bool) -> void:
	if from >= 0:
		_nodes[from].leads.append(_nodes.size())
	_nodes.append({ held = runner.hold() if not ends else {}, before = from, passed = runner.passed.duplicate(),
			snapshot = runner.snapshot, leads = [], ends = ends, done = ends })
	if not ends:
		_put_off(_nodes.size() - 1, _where_of(runner.frames))


## Every way on from a situation: { pick } or { outcome, state }. If working that out asked about a change
## that is still open, the answer is only { open }, and the situation has to be split in two first.
func _results(node: Dictionary, runner: Runner, index: int) -> Array:
	runner.put_back(node.held)
	_plan = _plan_for(runner.frames, runner.state.data.visited)
	var watch := _watch(runner.state.data, {})
	runner.state.watch = watch
	var graph := runner.graph()
	var id := runner.segment_id()
	var said := []
	var out := []
	var picks := runner.open_picks()
	var type := runner.type()
	if picks.size() > 0:
		out = picks.map(func(open: Dictionary) -> Dictionary: return { pick = open.index })
	elif type != "":
		var segment := runner.segment()
		var rules: RefCounted = content.rules(type)
		for path: String in rules.plays(segment, content, graph):
			for inner: String in content.data(path).get("segment", {}):
				reached[path + "/" + inner] = 1
		for clue: String in rules.needs(segment, content, graph):
			if not runner.state.has_item(clue):
				said.append("needs clue '%s', which the player may not have" % clue)
		out = rules.results(segment, content, graph, runner.state, _state_key)
		if runner.can_fail_forward():
			out.append({ outcome = "failed", state = runner.state.copy() })
		if out.is_empty():
			var answers := {}
			for way: Dictionary in rules.ways(segment, content, graph):
				if way.has("clue"):
					answers["'%s'" % way.clue] = true
			said.append("cannot be finished: the player has nothing that answers it"
					+ ("; it takes %s" % " or ".join(answers.keys()) if answers.size() > 0 else ""))
	runner.state.watch = null
	if watch.hit != "":
		return [{ open = watch.hit, name = watch.hit_name }]
	for message: String in said:
		_told.append([graph, id, message + _after_route(index)])
	return out


## Takes one way on from a situation, starting from `data`, and notes where that leads. If the way there
## asks about a change that is still open, it is taken once with the change made and once without.
func _step(node: Dictionary, index: int, result: Dictionary, data: Dictionary, runner: Runner, seen: Dictionary) -> void:
	runner.put_back(node.held)
	runner.state.data = data.duplicate(true)
	runner.state.data.erase("decided")
	_plan = _plan_for(runner.frames, data.visited)
	var watch := _watch(data, {})
	runner.state.watch = watch
	if result.has("pick"):
		runner.pick(result.pick)
	else:
		runner.finish(result.outcome)
	runner.state.watch = null
	if watch.hit == "":
		_arrive(runner, index, seen)
		return
	for other: Dictionary in _decided(data, watch.hit, watch.hit_name):
		_step(node, index, result, other, runner, seen)


## Puts several situations in place of one: an open change not made, and made in each way it can be.
func _split(node: Dictionary, index: int, id: String, name: String, runner: Runner, seen: Dictionary) -> void:
	var data: Dictionary = node.held.state
	_plan = _plan_for(node.held.frames, data.visited)
	var others := _decided(data, id, name)
	# A change that the segment itself offers must not be offered again while it is tried both ways.
	var offered_here: bool = _blocked.is_empty() and not id.begins_with("instead ") and not data.get("maybe", {}).has(id)
	for i in others.size():
		runner.put_back(node.held)
		runner.state.data = others[i]
		if offered_here:
			others[i].get_or_add("decided", {})[id] = "not" if i == 0 else "made"
		var key := _key(runner)
		if not seen.has(key):
			seen[key] = _nodes.size()
			_nodes.append({ held = runner.hold(), before = index, passed = PackedStringArray(),
					snapshot = node.snapshot, leads = [], ends = false, done = false, at = key.get_slice("|", 0) + "|" })
			_put_off(_nodes.size() - 1, node.where)
		node.leads.append(_now(seen[key]))


## The data of each state to go on with once something has asked about an open change: the change not made,
## then made in each way it can be. `name` is what was asked about.
func _decided(data: Dictionary, id: String, name: String) -> Array:
	_blocked = []
	if id.begins_with("instead "):
		return _apart_by(data, id, name)
	var made := _made(data, id, {})
	if not _blocked.is_empty():
		# Making it asked about a difference between the routes walked as one, which has to be settled first.
		return _apart_by(data, _blocked[0], _blocked[1])
	return _apart([_without(data, id)] + made)


## A copy of a state's data in which a change is no longer open.
func _without(data: Dictionary, id: String) -> Dictionary:
	var out := data.duplicate(true)
	if out.has("maybe"):
		out.maybe.erase(id)
		if out.maybe.is_empty():
			out.erase("maybe")
	return out


## The data of every state in which an open change has been made at some point. Making it may ask about
## another open change in turn. That one may have been made before this one, or not until later, in which
## case it stays open and is in `shield`.
func _made(from: Dictionary, id: String, shield: Dictionary) -> Array:
	var change := State.open_change(id)
	var out := []
	var todo := [[from, shield]]
	while todo.size() > 0:
		var item: Array = todo.pop_back()
		var state := State.new(content)
		state.data = _without(item[0], id)
		var pov: String = state.data.pov
		var chapter: int = state.data.chapter
		if change.whose != "":
			state.data.pov = change.whose  # it was offered to them, whoever is played now
		if change.chapter >= 0:
			state.data.chapter = change.chapter  # and in that chapter
		var watch := _watch(state.data, item[1])
		# What it reads itself has been told apart for as long as it was open.
		watch.also.merge(_kept_of(id))
		state.watch = watch
		var after: Array = [state]
		if change.has("effects"):
			state.apply(change.effects)
		else:
			after = change.play.call(state, _state_key)
		if watch.hit == "":
			for now: State in after:
				now.data.pov = pov
				now.data.chapter = chapter
				out.append(now.data)
			continue
		if watch.hit.begins_with("instead "):
			_blocked = [watch.hit, watch.hit_name]
		else:
			for before: Dictionary in _made(item[0], watch.hit, item[1].merged({ id: true })):
				todo.append([before, item[1]])
			todo.append([item[0], item[1].merged({ watch.hit: true })])
		if not _blocked.is_empty():
			return []
	return _apart(out)


## Of the data of several states, one for each that can be told apart. The first stays first.
func _apart(all: Array) -> Array:
	if all.size() < 2:
		return all
	var found := {}
	var state := State.new(content)
	for data: Dictionary in all:
		state.data = data
		found.get_or_add(_state_key(state), data)
	return found.values()


## What a state is watched for while something is tried out on it.
func _watch(data: Dictionary, shield: Dictionary) -> Dictionary:
	var also := {}
	for id: String in data.get("maybe", {}):
		also.merge(_kept_of(id))
	return { names = _plan.live, also = also, shield = shield, hit = "", hit_name = "", strays = _strays }


## What an open change can ask about that matters to anything.
func _kept_of(id: String) -> Dictionary:
	if not _kept.has(id):
		var out := {}
		for name: String in State.open_change(id).reads:
			if _asked.has(name):
				out[name] = true
		_kept[id] = out
	return _kept[id]


## An open change that nothing can ask about any more need not be remembered.
func _forget(data: Dictionary) -> void:
	if not data.has("maybe"):
		return
	var kept := {}
	for id: String in data.maybe:
		kept.merge(_kept_of(id))
	# Nor need a choice tell states apart by what can no longer be asked about.
	for id: String in _choices_of(data):
		var choice := State.open_change(id)
		var live := func(key: String) -> bool:
			var name := key.trim_prefix("open:").get_slice("@", 0)
			return _plan.live.has(name) or kept.has(name)
		if choice.told.keys().all(live):
			continue
		var left := { others = [], backs = [], values = [], changes = {}, told = {} }
		var found := {}
		for i in choice.values.size():
			var value := {}
			for key: String in choice.values[i]:
				if live.call(key):
					value[key] = choice.values[i][key]
			var text := JSON.stringify(value, "", true)
			if value.is_empty() or found.has(text):
				continue
			found[text] = true
			left.others.append(choice.others[i])
			left.backs.append(choice.backs[i])
			left.values.append(value)
			for key: String in value:
				left.told[key] = true
				left.changes[key.trim_prefix("open:").get_slice("@", 0)] = true
		data.maybe.erase(id)
		for part: Dictionary in _factors(left):
			_standing_for(data, part, ("%s %s" % [id, part.told.keys()]).md5_text())
	var open: Dictionary = data.get("maybe", {})
	var dropped := true
	while dropped:
		dropped = false
		for id: String in open.keys():
			var asked := false
			for name: String in State.open_change(id).changes:
				asked = asked or _plan.live.has(name) or open.keys().any(func(other: String) -> bool:
					return other != id and _kept_of(other).has(name))
			if not asked:
				open.erase(id)
				dropped = true
	if open.is_empty():
		data.erase("maybe")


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
			report.call(at.graph, at.segment, "no ending can be reached from here%s" % _after_route(i))


func _key(runner: Runner) -> String:
	_plan = _plan_for(runner.frames, runner.state.data.visited)
	var where := runner.frames.map(func(frame: Dictionary) -> String: return "%s/%s/%s" % [frame.graph, frame.segment, frame.pov])
	return ">".join(where) + "|" + _state_key(runner.state)


## Only what can still be told apart from where the plan in use is. This is asked very often.
func _state_key(state: State) -> String:
	var data := state.data
	var parts: PackedStringArray = [data.protagonist, str(data.chapter), data.pov]
	var flags: Dictionary = data.flags
	for of in _plan.flags:
		if flags.has(of):
			parts.append(of)
	parts.append("|")
	var clues := state.belongings("clues")
	var gifts := state.belongings("gifts")
	for of in _plan.has:
		if clues.has(of) or gifts.get(of, 0) > 0:
			parts.append(of)
	parts.append("|")
	var bonds := state.belongings("bonds")
	for i in _plan.bonds.size():
		var value: int = bonds.get(_plan.bonds[i], 0)
		if value != 0:
			parts.append("%s=%d" % [_plan.bonds[i], mini(value, _plan.bond_tops[i])])
	parts.append("|")
	var counts: Dictionary = data.get("counts", {})
	for i in _plan.counts.size():
		var value: int = counts.get(_plan.counts[i], 0)
		if value != 0:
			parts.append("%s=%d" % [_plan.counts[i], mini(value, _plan.count_tops[i])])
	parts.append("night" if _plan.night and data.night else "|")
	var visited: Dictionary = data.visited
	for place: String in _plan.visits:
		if visited.has(place):
			parts.append(place)
	# Topics already picked are remembered as "graph/segment/number".
	for pick: String in _plan.picks:
		if visited.has(pick):
			parts.append(pick)
	if data.has("maybe"):
		# Open changes have long names, so each gets a number.
		var open: PackedInt32Array = []
		for id: String in data.maybe:
			if not _numbers.has(id):
				_numbers[id] = _numbers.size()
				_numbered.append(id)
			open.append(_numbers[id])
		open.sort()
		parts.append(str(open))
		# What an open change depends on has to be told apart for as long as it is open.
		for number in open:
			var id := _numbered[number]
			var kept := _kept_of(id)
			if kept.is_empty():
				continue
			var whose: String = State.open_change(id).whose
			var other: bool = whose != "" and whose != state.player()
			for name: String in kept:
				if other and State.open_change(id).own.has(name):
					var pov: String = data.pov
					data.pov = whose
					parts.append("%s@%s=%s" % [name, whose, _told_apart(name, state.peek(name))])
					data.pov = pov
				elif not _plan.live.has(name) and state.peek(name):
					parts.append("%s=%s" % [name, _told_apart(name, state.peek(name))])
	if data.has("decided"):
		parts.append("decided " + JSON.stringify(data.decided, "", true))
	return ",".join(parts)


## The same by name, always in the same order.
func _told_of(state: State) -> Dictionary:
	var out := { protagonist = state.data.protagonist, chapter = state.data.chapter }
	for name in _plan.names:
		var value: Variant = state.peek(name)
		if value:
			out[name] = _told_apart(name, value)
	var visited: Dictionary = state.data.visited
	for place: String in _plan.visits:
		if visited.has(place):
			out["visited:" + place] = true
	# Topics already picked are remembered as "graph/segment/number".
	for pick: String in _plan.picks:
		if visited.has(pick):
			out["pick:" + pick] = true
	if state.data.pov != "":
		out.pov = state.data.pov
	if state.data.has("maybe"):
		var open: Array = state.data.maybe.keys()
		open.sort()
		out.maybe = ";".join(open)
		# What an open change depends on has to be told apart for as long as it is open.
		for id: String in open:
			var whose: String = State.open_change(id).whose
			var other: bool = whose != "" and whose != state.player()
			for name: String in _kept_of(id):
				if other and State.open_change(id).own.has(name):
					var pov: String = state.data.pov
					state.data.pov = whose
					out["%s@%s" % [name, whose]] = _told_apart(name, state.peek(name))
					state.data.pov = pov
				elif not _plan.live.has(name) and state.peek(name):
					out[name] = _told_apart(name, state.peek(name))
	if state.data.has("decided"):
		out.decided = JSON.stringify(state.data.decided, "", true)
	return out


## A number that only grows reads the same once it is past everything it is compared with.
func _told_apart(name: String, value: Variant) -> Variant:
	return mini(value, _ceiling[name]) if _ceiling.has(name) else value


## What situations are told apart by while a route is at these frames. A topic can be picked only once, so
## what can still be reached, and with that asked, depends on the topics already picked.
func _plan_for(frames: Array, visited: Dictionary) -> Dictionary:
	var where := ""
	for frame: Dictionary in frames:
		where += "%s/%s%s>" % [frame.graph, frame.segment, "*" if frame.has("inside") else ""]
	if not _near.has(where):
		_near[where] = _reach(frames, {}, false).keys().filter(func(name: String) -> bool:
			return name.begins_with("@") and _hubs.has(name.trim_prefix("@"))).map(func(name: String) -> String:
				return name.trim_prefix("@"))
	for hub: String in _near[where]:
		for pick: Array in _hubs[hub]:
			if visited.has(pick[0]):
				where += pick[0] + ">"
	if not _plans.has(where):
		var plan := { where = where, live = _reach(frames, visited, true), names = PackedStringArray(), visits = [], picks = [],
				flags = PackedStringArray(), has = PackedStringArray(), bonds = PackedStringArray(), counts = PackedStringArray(),
				bond_tops = PackedInt32Array(), count_tops = PackedInt32Array(), night = false }
		for name: String in plan.live.keys():
			if name.begins_with("visited:"):
				plan.visits.append(name.trim_prefix("visited:"))
			elif name.begins_with("@"):
				for pick: Array in _hubs.get(name.trim_prefix("@"), []):
					plan.picks.append(pick[0])
					plan.live["pick:" + pick[0]] = true
			elif name != "protagonist" and name != "chapter":
				plan.names.append(name)
		plan.names.sort()
		plan.visits.sort()
		plan.picks.sort()
		# The same names by kind, for making keys quickly.
		for name: String in plan.names:
			var of := name.get_slice(".", 1)
			match name.get_slice(".", 0):
				"flag": plan.flags.append(of)
				"has": plan.has.append(of)
				"bond":
					plan.bonds.append(of)
					plan.bond_tops.append(_ceiling.get(name, 1 << 30))
				"count":
					plan.counts.append(of)
					plan.count_tops.append(_ceiling.get(name, 1 << 30))
				"time": plan.night = true
		_plans[where] = plan
	return _plans[where]


## Everything that can still be asked from these frames on. With `picky`, topics already picked lead nowhere.
func _reach(frames: Array, visited: Dictionary, picky: bool) -> Dictionary:
	var live := _always.duplicate()
	var todo := []
	for i in frames.size():
		var place: String = frames[i].graph + "/" + frames[i].segment
		# A segment that runs a graph is over once the graph ends. Only its routes are still to come.
		var whole: bool = i == frames.size() - 1 or frames[i].has("inside") or not _inner.has(place)
		live.merge((_asks if whole else _routes).get(place, {}))
		_add_next(place, visited, picky, todo)
	var found := {}
	while todo.size() > 0:
		var next: String = todo.pop_back()
		if not found.has(next):
			found[next] = true
			live.merge(_asks.get(next, {}))
			_add_next(next, visited, picky, todo)
	return live


func _add_next(place: String, visited: Dictionary, picky: bool, todo: Array) -> void:
	todo.append_array(_leads.get(place, []))
	for pick: Array in _hubs.get(place, []):
		if pick[1] != "" and not (picky and visited.has(pick[0])):
			todo.append(pick[1])


## Nothing may become askable along a route that was not askable before: situations may already have been
## taken for one because of it.
func _check_step(before: Dictionary, now: Dictionary) -> void:
	var step: String = before.where + "|" + now.where
	if before.where == now.where or _checked.has(step):
		return
	for name: String in now.live:
		if not before.live.has(name):
			_strays[name] = true
	_checked[step] = true


## Reads what one segment can ask, and where it can lead.
func _study(graph: String, id: String, segment: Dictionary) -> void:
	var place := graph + "/" + id
	var hard := { "@" + place: true }
	var soft := []
	_scan(segment, graph, hard)
	_routes[place] = hard.duplicate()
	var type: String = content.segment_type(segment)
	if type != "":
		var rules: RefCounted = content.rules(type)
		# Trying the segment out once shows which files its rules read.
		var probe := State.new(content)
		probe.watch = { names = {}, also = {}, shield = {}, hit = "", hit_name = "", strays = {} }
		content.used = {}
		rules.plays(segment, content, graph)
		for clue: String in rules.needs(segment, content, graph):
			hard["has." + clue] = true
		rules.results(segment, content, graph, probe, func(_now: State) -> String: return "")
		var used: Dictionary = content.used
		content.used = null
		var told: Dictionary = rules.asks(segment, content, graph)
		for file: String in told:
			for ask: Dictionary in told[file]:
				var names := {}
				_add_names(ask.when, graph, names)
				if ask.has("does"):
					soft.append([names.keys(), State.names_of(ask.does)])
				else:
					hard.merge(names)
		for file: String in used:
			if not told.has(file) and content.files[file].kind != "graph":
				_scan(content.data(file), graph, hard)
		var picks: String = content.types[type].definition.get("picks", "")
		if picks != "":
			_hubs[place] = []
			for route: Variant in segment.get(picks, []):
				var to: Variant = route if route is String else route.get("to") if route is Dictionary else null
				_hubs[place].append(["%s/%d" % [place, _hubs[place].size()], graph + "/" + to if to is String else ""])
	if segment.has("graph"):
		_inner[place] = content.find("graph", str(segment.graph), graph)
	_hard[place] = hard
	_soft[place] = soft
	_add_leads(segment.get("next"), place)
	for route: Variant in segment.get("on", {}).values():
		_add_leads(route, place)


func _add_leads(route: Variant, place: String) -> void:
	if route is Array:
		for one: Variant in route:
			_add_leads(one, place)
	elif route is String or (route is Dictionary and route.get("to") is String):
		_leads.get_or_add(place, []).append(place.get_base_dir() + "/" + (route if route is String else route.to))


## Every condition in some data, and every clue it can use, as names in `out`.
func _scan(value: Variant, graph: String, out: Dictionary) -> void:
	if value is Array:
		for item: Variant in value:
			_scan(item, graph, out)
	elif value is Dictionary:
		for key: String in value:
			if key == "when" and value[key] is String:
				_add_names(value[key], graph, out)
			# Clues matter wherever they can be used, not only in conditions.
			elif key in ["ammo", "answers", "take"]:
				for clue: String in (value[key] if value[key] is Array else value[key].keys() if value[key] is Dictionary else [value[key]]):
					if not content.get_named("clue", clue).is_empty():
						out["has." + clue] = true
			_scan(value[key], graph, out)


func _add_names(condition: String, graph: String, out: Dictionary) -> void:
	for name: String in Conditions.parse(condition).names:
		var known := State.seen_as(name, graph)
		if known != "":
			out[known] = true


## Works out what can still be asked from each segment on.
func _solve() -> void:
	_plans = {}
	_near = {}
	_checked = {}
	_kept = {}
	# A condition on which only effects depend is asked only if something asks about what they change.
	var asked := _always.duplicate()
	_asked = asked
	for place: String in _hard:
		_asks[place] = _hard[place].duplicate()
		asked.merge(_hard[place])
	var grew := true
	while grew:
		grew = false
		for place: String in _soft:
			for ask: Array in _soft[place]:
				if Array(ask[1]).any(func(name: String) -> bool: return asked.has(name)) and not _asks[place].has_all(ask[0]):
					for name: String in ask[0]:
						_asks[place][name] = true
						asked[name] = true
					grew = true
	# A segment that runs a graph can ask whatever that graph can.
	var of_graph := {}
	for place: String in _inner:
		_asks[place].merge(_asks_of(_inner[place], of_graph, {}))


## Everything the segments of a graph can ask, and those of the graphs it runs.
func _asks_of(graph: String, known: Dictionary, within: Dictionary) -> Dictionary:
	if known.has(graph) or within.has(graph):
		return known.get(graph, {})
	within[graph] = true
	var out := {}
	for id: String in content.data(graph).get("segment", {}):
		var place := graph + "/" + id
		out.merge(_asks.get(place, {}))
		if _inner.has(place):
			out.merge(_asks_of(_inner[place], known, within))
	known[graph] = out
	return out


## A bond or a count that never goes down reads the same once it is past every number it is compared with.
func _find_ceilings() -> void:
	var exact := {}
	for path: String in content.files:
		_find_bounds(content.files[path].data, exact)
	for name: String in exact:
		_ceiling.erase(name)


func _find_bounds(value: Variant, exact: Dictionary) -> void:
	if value is Array:
		for item: Variant in value:
			_find_bounds(item, exact)
	elif value is Dictionary:
		for key: String in value:
			var inner: Variant = value[key]
			if key == "when" and inner is String:
				_bound(Conditions.parse(inner).tree, exact)
			elif key in ["bond", "count", "set_count"] and inner is Dictionary:
				for name: String in inner:
					if key == "set_count" or not inner[name] is int or inner[name] < 0:
						exact[("bond." if key == "bond" else "count.") + name] = true
			_find_bounds(inner, exact)


func _bound(tree: Array, exact: Dictionary) -> void:
	match tree[0]:
		"number":
			return
		"name":
			_raise(tree[1], 1)  # read as true or false
			return
		"or", "and":
			_bound(tree[1], exact)
			_bound(tree[2], exact)
			return
		"not":
			_bound(tree[1], exact)
			return
	var left: Array = tree[1]
	var right: Array = tree[2]
	if left[0] == "name" and right[0] == "number":
		_raise(left[1], right[1] + (0 if tree[0] in [">=", "<"] else 1))
	elif left[0] == "number" and right[0] == "name":
		_raise(right[1], left[1] + (0 if tree[0] in ["<=", ">"] else 1))
	else:
		# Compared with something that is not a plain number, so every value may matter.
		for side: Array in [left, right]:
			if side[0] == "name":
				exact[side[1]] = true
			else:
				_bound(side, exact)


func _raise(name: String, to: int) -> void:
	if name.begins_with("bond.") or name.begins_with("count."):
		_ceiling[name] = maxi(_ceiling.get(name, 0), to)


func _route_to(index: int) -> Array:
	var out := []
	while index >= 0:
		var steps: Array = Array(_nodes[index].passed)
		steps.append_array(out)
		out = steps
		index = _nodes[index].before
	return out


## The last few steps of a route, for a message.
func _after_route(index: int) -> String:
	if index < 0:
		return ""
	var steps := _route_to(index).map(func(place: String) -> String: return place.get_file())
	if steps.size() > 8:
		steps = ["..."] + steps.slice(-8)
	return " (route: %s)" % " > ".join(steps)
