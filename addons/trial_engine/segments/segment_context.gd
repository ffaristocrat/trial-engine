class_name SegmentContext
extends RefCounted
## What a segment may use. Segments change state only through `apply`.

## Something worth keeping has happened, and a save should be made.
signal checkpointed
## The story has moved to another segment without this one finishing.
signal moved

const Runner := preload("../flow/runner.gd")

var content: RefCounted
## The file that holds this segment.
var graph: String
## The file that names are looked up from. Usually the same; see `beside`.
var from: String

var _runner: Runner


func _init(runner: Runner) -> void:
	_runner = runner
	content = runner.content
	graph = runner.graph()
	from = graph


## The same context, but finding names from another file, such as a world.
func beside(path: String) -> SegmentContext:
	var other := SegmentContext.new(_runner)
	other.from = path
	other.checkpointed.connect(checkpointed.emit)
	return other


## Reading only. Change it through `apply`.
func state() -> RefCounted:
	return _runner.state


func place() -> String:
	return _runner.place()


## Where to carry on from, if this segment was left part way through. Otherwise {}.
func inside() -> Dictionary:
	return _runner.inside


func checkpoint(where: Dictionary) -> void:
	_runner.checkpoint(where)
	checkpointed.emit()


## Plays another graph, then comes back to this segment with `where` as its `inside`.
func play_graph(name: String, where: Dictionary) -> void:
	_runner.play_graph(name, where)
	moved.emit()


## Remembers that something in this segment has been done.
func mark(what: String) -> void:
	_runner.state.data.visited["%s/%s" % [place(), what]] = true


func is_marked(what: String) -> bool:
	return _runner.state.data.visited.has("%s/%s" % [place(), what])


func meet(character: String) -> void:
	_runner.state.data.met[character] = true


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
	return content.data(content.find(kind, name, from))


func open_picks() -> Array:
	return _runner.open_picks()
