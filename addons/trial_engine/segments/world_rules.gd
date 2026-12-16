@tool
extends "segment_rules.gd"
## Shared by the segments in which the player walks around: what a world offers can change the story
## in any combination, so each change that matters later is tried both made and not made.

const SceneRules := preload("scene/rules.gd")

## Beyond this many, changes are tried one at a time instead of in every combination.
const MAX_COMBINED := 8


func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var out := super(segment, content, from)
	for thing: Dictionary in things(content.get_named("world", str(segment[type]), from)):
		if thing.has("outcome"):
			out.append({ label = thing.name, outcome = thing.outcome })
	return out


## Everyone and everything in a world, with `name` added.
static func things(world: Dictionary) -> Array:
	var out := []
	for room: Dictionary in world.get("room", {}).values():
		for group: Dictionary in [room.get("cast", {}), room.get("spots", {}), { "entering": room.enter } if room.has("enter") else {}]:
			for name: String in group:
				out.append(group[name].merged({ name = name }))
	return out


func results(segment: Dictionary, content: RefCounted, from: String, state: State, same: Callable) -> Array:
	var ready := state.copy()
	var clues := finds(segment)
	ready.apply({ give = clues.always })
	var path: String = content.find("world", str(segment[type]), from)
	var states := { same.call(ready): ready }
	var changes: Array[Callable] = []
	for clue: String in clues.maybe:
		changes.append(func(now: State) -> Array:
			now.apply({ give = clue })
			return [now])
	for thing in things(content.data(path)):
		for key: String in ["talk", "scene"]:
			if thing.has(key):
				var data: Dictionary = content.get_named("scene", thing[key], path)
				changes.append(func(now: State) -> Array:
					if thing.has("when") and not now.holds(thing.when, from):
						return []
					return SceneRules.play(data, from, now, same).map(func(result: Dictionary) -> State: return result.state))
	for i in changes.size():
		for now: State in states.values():
			if states.size() > 1 << MAX_COMBINED:
				break
			for next: State in changes[i].call(now.copy()):
				# Clues are only ever found through must_find and may_find, so that routes stay predictable.
				next.belongings("clues").merge(now.belongings("clues"), true)
				states[same.call(next)] = next
	var out := []
	for outcome: String in outcomes(segment, content, from):
		for now: State in states.values():
			out.append({ outcome = outcome, state = now.copy() })
	return out


func check(segment: Dictionary, at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("world", str(segment[type]), from)
	if path == "":
		return
	var given := {}
	for thing in things(content.data(path)):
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
