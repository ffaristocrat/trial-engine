@tool
extends RefCounted
## What the checks, the route bot and the stand-in screens need to know about a segment type.
## This version works from segment.toml alone. A type can do more with its own rules.gd.

const State := preload("../state/story_state.gd")

var type: String
var definition: Dictionary


func _init(of_type: String, with_definition: Dictionary) -> void:
	type = of_type
	definition = with_definition


## Every way this segment can finish, apart from `failed`, as [{ label, outcome, when, clue }].
## `label` says what the player does, `when` and `clue` what they need. The last three may be missing.
func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var out := []
	for outcome: String in definition.get("outcomes", []):
		out.append({ label = "", outcome = outcome })
	out.append_array(answer_ways(segment.get("answers", {})))
	if segment.has("otherwise"):
		out.append({ label = "anything else", outcome = segment.otherwise })
	return out


func answer_ways(answers: Dictionary) -> Array:
	var by_clue: bool = definition.get("keys", {}).get("answers", {}).get("x-key-names") == "clue"
	var out := []
	for answer: String in answers:
		var to: Variant = answers[answer]
		var way := { label = answer, outcome = to if to is String else to.get("outcome", "") }
		if to is Dictionary and to.has("when"):
			way.when = to.when
		if by_clue:
			way.clue = answer
		out.append(way)
	return out


func outcomes(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var out := []
	for way: Dictionary in ways(segment, content, from):
		if not way.outcome in out:
			out.append(way.outcome)
	return out


## Clues the player must already have for this segment to work.
func needs(_segment: Dictionary, _content: RefCounted, _from: String) -> Array:
	return []


## Clues a stand-in hands over: those always found, and those that may be missed.
func finds(segment: Dictionary) -> Dictionary:
	return { always = segment.get(definition.get("gives", ""), []), maybe = segment.get(definition.get("may_give", ""), []) }


## Every way the segment can leave the story, as [{ outcome, state }]. `same` turns a state into text that
## is equal for states no later condition can tell apart, so that they need not all be listed.
func results(segment: Dictionary, content: RefCounted, from: String, state: State, _same: Callable) -> Array:
	var out := []
	for way: Dictionary in ways(segment, content, from):
		# One way to an outcome is enough, and the less is asked, the fewer situations there are to tell apart.
		if out.any(func(result: Dictionary) -> bool: return result.outcome == way.outcome):
			continue
		if way.has("clue") and not state.has_item(way.clue):
			continue
		if way.has("when") and not state.holds(way.when, from):
			continue
		out.append({ outcome = way.outcome, state = state.copy() })
	return out


## For the route bot, which tells two situations apart only while a condition can still ask about the
## difference. It takes every condition in a file this segment reads to be one that can be asked. A type that
## knows better says so here, as path of a file -> [{ when, does }], which then stands for that whole file.
## `does` holds the effects that are all that depends on the condition; leave it out if more does. Conditions
## must be asked through the state's `holds`, `look` and `has_item` for the bot to see them.
func asks(_segment: Dictionary, _content: RefCounted, _from: String) -> Dictionary:
	return {}


## Paths of graphs that can be played in the middle of this segment.
func plays(_segment: Dictionary, _content: RefCounted, _from: String) -> Array:
	return []


## Extra checks. `report` takes (file, key path, message).
func check(_segment: Dictionary, _path: String, _content: RefCounted, _from: String, _report: Callable) -> void:
	pass
