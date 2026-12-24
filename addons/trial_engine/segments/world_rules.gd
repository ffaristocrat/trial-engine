@tool
extends "segment_rules.gd"
## Shared by the segments in which the player walks around. What a world offers can change the story in
## any combination, so each change that matters later is tried both made and not made. The order in which
## things open up is not followed exactly, so a few combinations are tried that no player could reach.
## Most of these changes are offered to the state, which lets the route bot leave them open until a
## condition asks about them. That is what keeps a story with many free times quick to check.

const SceneRules := preload("scene/rules.gd")

## Once the changes tried in every combination have led to more situations than two to this power, no further
## change is tried.
const MAX_COMBINED := 8
## The most a bond can grow in one slot of free time: an event, and a gift they love.
const BOND_PER_SLOT := 4

var _parts := {}  # path of a scene -> the parts of it that can be played or not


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
	var states := { same.call(ready): ready }
	for change: Variant in _changes(segment, content, from):
		if ready.interrupted():
			return []
		var after := {}
		for now: State in states.values():
			if change is Array and change[2] != "" and not _can_play(now, change, content, from):
				after[same.call(now)] = now
				continue  # a scene that cannot be played now
			# Whatever need not be tried here and now is offered to the state, to stay open until asked about.
			var open := now.offer(change, same) if change is Dictionary else _offer_part(now, change, content, from)
			after[same.call(now)] = now
			if open or after.size() > 1 << MAX_COMBINED:
				continue
			if change is Dictionary:
				var made := now.copy()
				made.apply(change)
				after[same.call(made)] = made
			else:
				for made: State in _play(now, same, change[0], change[1], from):
					after[same.call(made)] = made
		states = after
	var out := []
	for outcome: String in outcomes(segment, content, from):
		for now: State in states.values():
			now.reopen()
			out.append({ outcome = outcome, state = now.copy() })
	return out


## Whether the condition holds on which a part of a scene may be played.
func _can_play(now: State, change: Array, content: RefCounted, from: String) -> bool:
	var part: Dictionary = change[0]
	if part.open and (part.once or change[3]):
		# Often the condition is that the scene has not been played yet, and nothing need be told apart for that.
		var offered := []
		for file: String in change[5]:
			for other: Dictionary in _parts[file]:
				if other.open:
					offered.append([other.id, _kept(other, content), other.reads])
		return now.holds_before(change[2], from, offered)
	return now.holds(change[2], from)


## A part of a scene in a world may be played or not. Usually that can stay open too.
func _offer_part(now: State, change: Array, content: RefCounted, from: String) -> bool:
	var part: Dictionary = change[0]
	if not part.open:
		return false
	return now.offer_change(part.id, _play.bind(part, change[1], from), _kept(part, content), part.reads, part.once or change[3])


## What a part of a scene changes, by name. Clues that it gives are taken back afterwards, so they are no change.
func _kept(part: Dictionary, content: RefCounted) -> Array:
	if not part.has("kept"):
		part.kept = part.changes.filter(func(name: String) -> bool:
			return not name.begins_with("has.") or content.get_named("clue", name.trim_prefix("has.")).is_empty())
	return part.kept


## Every state that playing a part of a scene in a world can lead to.
static func _play(now: State, same: Callable, part: Dictionary, data: Dictionary, graph: String) -> Array:
	var out := SceneRules.play_part(part, data, graph, now, same)
	for made: State in out:
		# Clues are only ever found through must_find and may_find, so that routes stay predictable.
		made.belongings("clues").clear()
		made.belongings("clues").merge(now.belongings("clues"))
	return out


func asks(segment: Dictionary, content: RefCounted, from: String) -> Dictionary:
	var path: String = content.find("world", str(segment[type]), from)
	var out := { path: [] }
	for place: String in rooms(segment, content.data(path)):
		out[content.find("room", place, path)] = []
	for change: Variant in _changes(segment, content, from, out):
		if change is Array:
			if change[2] != "":
				out[path].append({ when = change[2] })
			out[change[4]] = SceneRules.asked_by(change[1])
	out.erase("")
	return out


## What can happen in a world, in the order it is listed: effects that may be made, and for each part of a
## scene that does more than show its lines, [the part, the scene's data, the condition for playing it,
## whether it is only ever played once, its path]. `seen` collects the files this was read from.
func _changes(segment: Dictionary, content: RefCounted, from: String, seen := {}) -> Array:
	var path: String = content.find("world", str(segment[type]), from)
	var world: Dictionary = content.data(path)
	var changes := []
	for clue: String in finds(segment).maybe:
		changes.append({ give = clue })
	var all := things(world)
	for place: String in rooms(segment, world):
		all.append_array(fixtures(content.get_named("room", place, path), place))
	for thing: Dictionary in all:
		var scenes := []
		for key: String in ["talk", "scene"]:
			if thing.has(key):
				_add_scene(changes, content, thing[key], path, thing.get("when", ""), false, seen, scenes)
		if thing.has("knock"):
			changes.append(thing.knock)
		if thing.has("play"):
			# Another graph can do any of the things its segments do.
			seen[content.find("graph", thing.play, path)] = []
			_collect_effects(content.get_named("graph", thing.play, path).get("segment", {}), changes)
		if thing.kind == "cast" and definition.get("bonds", false):
			var file: String = content.find("character", thing.name, path)
			seen[file] = []
			for event: Dictionary in content.data(file).get("bond", {}).get("event", []):
				var together := []
				for scene: String in (event.scene.values() if event.scene is Dictionary else [event.scene]):
					_add_scene(changes, content, scene, file, event.get("when", ""), true, seen, together)
			changes.append({ bond = { thing.name: segment.get("slots", 1) * BOND_PER_SLOT } })
	return changes


## Most scenes in a world only show their lines. Those change nothing, so they are not tried. `together`
## collects the files of the scenes that one condition allows.
func _add_scene(changes: Array, content: RefCounted, name: String, beside: String, condition: String, once: bool, seen: Dictionary, together: Array) -> void:
	var file: String = content.find("scene", name, beside)
	seen[file] = []
	together.append(file)
	if not _parts.has(file):
		_parts[file] = SceneRules.parts(content.data(file), "", file) if SceneRules.acts(content.data(file)) else []
	for part: Dictionary in _parts[file]:
		changes.append([part, content.data(file), condition, once, file, together])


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
