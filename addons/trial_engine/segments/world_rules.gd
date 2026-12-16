@tool
extends "segment_rules.gd"
## Shared by the segments in which the player walks around. What a world offers can change the story in
## any combination, so each change that matters later is tried both made and not made. The order in which
## things open up is not followed exactly, so a few combinations are tried that no player could reach.

const SceneRules := preload("scene/rules.gd")

## Beyond this many, changes are tried one at a time instead of in every combination.
const MAX_COMBINED := 8
## The most a bond can grow in one slot of free time: an event, and a gift they love.
const BOND_PER_SLOT := 4


func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var out := super(segment, content, from)
	for thing: Dictionary in things(content.get_named("world", str(segment[type]), from)):
		if thing.has("outcome"):
			out.append({ label = thing.name, outcome = thing.outcome })
	return out


## Everyone and everything in a world, with `name`, `room` and `kind` added.
static func things(world: Dictionary) -> Array:
	var out := []
	for place: String in world.get("room", {}):
		var room: Dictionary = world.room[place]
		for kind: String in ["cast", "spots"]:
			for name: String in room.get(kind, {}):
				out.append(room[kind][name].merged({ name = name, room = place, kind = kind }))
		if room.has("enter"):
			out.append(room.enter.merged({ name = "enter", room = place, kind = "enter" }))
	return out


## Things that are always in a room, from its own file.
static func fixtures(room: Dictionary, place: String) -> Array:
	var out := []
	for name: String in room.get("spots", {}):
		out.append(room.spots[name].merged({ name = name, room = place, kind = "spots" }))
	return out


## The rooms a segment covers: those it lists, or else those its world mentions.
static func rooms(segment: Dictionary, world: Dictionary) -> Array:
	return segment.rooms if segment.has("rooms") else world.get("room", {}).keys()


func results(segment: Dictionary, content: RefCounted, from: String, state: State, same: Callable) -> Array:
	var ready := state.copy()
	var clues := finds(segment)
	ready.apply({ give = clues.always })
	var path: String = content.find("world", str(segment[type]), from)
	var world: Dictionary = content.data(path)
	var states := { same.call(ready): ready }
	var changes: Array[Callable] = []
	for clue: String in clues.maybe:
		changes.append(_give.bind({ give = clue }))
	var all := things(world)
	for place: String in rooms(segment, world):
		all.append_array(fixtures(content.get_named("room", place, path), place))
	for thing: Dictionary in all:
		for key: String in ["talk", "scene"]:
			if thing.has(key):
				changes.append(_scene.bind(content.get_named("scene", thing[key], path), thing.get("when", ""), from, same))
		if thing.has("knock"):
			changes.append(_give.bind(thing.knock))
		if thing.has("play"):
			# Another graph can do any of the things its segments do.
			var effects := []
			_collect_effects(content.get_named("graph", thing.play, path).get("segment", {}), effects)
			for effect: Dictionary in effects:
				changes.append(_give.bind(effect))
		if thing.kind == "cast" and definition.get("bonds", false):
			for event: Dictionary in content.get_named("character", thing.name).get("bond", {}).get("event", []):
				for scene: String in (event.scene.values() if event.scene is Dictionary else [event.scene]):
					changes.append(_scene.bind(content.get_named("scene", scene, content.find("character", thing.name, path)), "", from, same))
			changes.append(_give.bind({ bond = { thing.name: segment.get("slots", 1) * BOND_PER_SLOT } }))
	for change in changes:
		for now: State in states.values():
			if states.size() > 1 << MAX_COMBINED:
				break
			for next: State in change.call(now.copy()):
				if change.get_method() == "_scene":
					# Clues are only ever found through must_find and may_find, so that routes stay predictable.
					next.belongings("clues").clear()
					next.belongings("clues").merge(now.belongings("clues"))
				states[same.call(next)] = next
	var out := []
	for outcome: String in outcomes(segment, content, from):
		for now: State in states.values():
			out.append({ outcome = outcome, state = now.copy() })
	return out


## Graphs that this segment can play on the way, for telling which segments can be reached.
func plays(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var path: String = content.find("world", str(segment[type]), from)
	var world: Dictionary = content.data(path)
	var out := []
	var all := things(world)
	for place: String in rooms(segment, world):
		all.append_array(fixtures(content.get_named("room", place, path), place))
	for thing: Dictionary in all:
		if thing.has("play"):
			out.append(content.find("graph", thing.play, path))
	return out


static func _give(now: State, effects: Dictionary) -> Array:
	now.apply(effects)
	return [now]


static func _scene(now: State, data: Dictionary, condition: String, graph: String, same: Callable) -> Array:
	if condition != "" and not now.holds(condition, graph):
		return []
	return SceneRules.play(data, graph, now, same).map(func(result: Dictionary) -> State: return result.state)


static func _collect_effects(value: Variant, out: Array) -> void:
	if value is Array:
		for item: Variant in value:
			_collect_effects(item, out)
	elif value is Dictionary:
		var effects := {}
		for key: String in value:
			if key in State.EFFECTS:
				effects[key] = value[key]
			else:
				_collect_effects(value[key], out)
		if not effects.is_empty():
			out.append(effects)


func check(segment: Dictionary, at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("world", str(segment[type]), from)
	if path == "":
		return
	var world: Dictionary = content.data(path)
	var open := rooms(segment, world)
	for place: String in world.get("room", {}):
		if not place in open:
			report.call(from, at + "/rooms", "the world '%s' uses the room '%s', which is not in this segment's rooms" % [segment[type], place])
	_check_ways_in(open, path, content, from, at, report)
	var given := {}
	for thing: Dictionary in things(world):
		for key: String in ["talk", "scene"]:
			if thing.has(key):
				_find_given(content.get_named("scene", thing[key], path), given)
		_find_given(thing, given)
	var clues := finds(segment)
	for clue: String in clues.always + clues.maybe:
		if not given.has(clue):
			report.call(from, at, "nothing in the world '%s' gives the clue '%s'" % [segment[type], clue])
	for clue: String in given:
		if not content.get_named("clue", clue).is_empty() and not clue in clues.always + clues.maybe:
			report.call(from, at, "'%s' can be found here, but is in neither must_find nor may_find" % clue)


## Every room must be within reach of the first one.
func _check_ways_in(open: Array, path: String, content: RefCounted, from: String, at: String, report: Callable) -> void:
	if open.is_empty():
		return
	var found := [open[0]]
	for place: String in found:  # grows as it goes
		for exit: Dictionary in content.get_named("room", place, path).get("exits", {}).values():
			if exit.get("to") in open and not exit.to in found:
				found.append(exit.to)
	for place: String in open:
		if not place in found and not content.get_named("room", place, path).is_empty():
			report.call(from, at, "no exit leads from '%s' to the room '%s'" % [open[0], place])


static func _find_given(value: Variant, given: Dictionary) -> void:
	if value is Array:
		for item: Variant in value:
			_find_given(item, given)
	elif value is Dictionary:
		for key: String in value:
			if key == "give":
				for name: String in (value.give if value.give is Array else [value.give]):
					given[name] = true
			_find_given(value[key], given)
