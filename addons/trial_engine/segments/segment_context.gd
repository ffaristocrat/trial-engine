class_name SegmentContext
extends RefCounted
## What a segment may use. Segments change state only through `apply`.

const Runner := preload("../flow/runner.gd")

var content: RefCounted
## The file that holds this segment, for finding things by name.
var graph: String

var _runner: Runner


func _init(runner: Runner) -> void:
	_runner = runner
	content = runner.content
	graph = runner.graph()


func apply(effects: Dictionary) -> void:
	_runner.state.apply(effects)


func holds(condition: String) -> bool:
	return _runner.state.holds(condition, graph)


## True if `thing` has no `when`, or its `when` holds.
func is_open(thing: Dictionary) -> bool:
	return not thing.has("when") or holds(thing.when)


func has_item(name: String) -> bool:
	return _runner.state.has_item(name)


func player() -> String:
	return _runner.state.player()


func find(kind: String, name: String) -> Dictionary:
	return content.data(content.find(kind, name, graph))


func open_picks() -> Array:
	return _runner.open_picks()
