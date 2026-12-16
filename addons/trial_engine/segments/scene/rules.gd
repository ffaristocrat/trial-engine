@tool
extends "../segment_rules.gd"
## A scene can finish with any outcome named in its lines, or with `done` by running out of them.


func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var data: Dictionary = content.get_named("scene", str(segment.scene), from)
	var out := []
	var all: Array = data.get("lines", []).duplicate()
	for branch: Dictionary in data.get("branch", {}).values():
		all.append_array(branch.get("lines", []))
	for line: Dictionary in all:
		if line.has("outcome"):
			out.append({ label = "", outcome = line.outcome })
	var always_named: bool = data.get("lines", []).any(func(line: Dictionary) -> bool:
		return line.has("outcome") and not line.has("when"))
	if not always_named:
		out.append({ label = "", outcome = "done" })
	return out


func results(segment: Dictionary, content: RefCounted, from: String, state: State, same: Callable) -> Array:
	return play(content.get_named("scene", str(segment.scene), from), from, state, same)


## Every way a scene can go, as [{ outcome, state }].
static func play(data: Dictionary, graph: String, state: State, same: Callable) -> Array:
	var finished := []
	var open := _read_lines(data, data.get("lines", []), graph, [state.copy()], same, finished, 0)
	for left: State in open:
		finished.append({ outcome = "done", state = left })
	var out := {}
	for result: Dictionary in finished:
		out["%s|%s" % [result.outcome, same.call(result.state)]] = result
	return out.values()


static func _read_lines(data: Dictionary, lines: Array, graph: String, states: Array, same: Callable, finished: Array, depth: int) -> Array:
	if depth > 20:
		return states  # branches that offer each other for ever
	for line: Dictionary in lines:
		var after := {}
		for now: State in states:
			if line.has("when") and not now.holds(line.when, graph):
				after[same.call(now)] = now
				continue
			now.apply(line)
			if line.has("outcome"):
				finished.append({ outcome = line.outcome, state = now })
				continue
			var open := (line.get("choice", []) as Array).filter(func(name: String) -> bool:
				var branch: Dictionary = data.get("branch", {}).get(name, {})
				return not branch.has("when") or now.holds(branch.when, graph))
			if open.is_empty():
				after[same.call(now)] = now
			for name: String in open:
				for next: State in _read_lines(data, data.get("branch", {}).get(name, {}).get("lines", []), graph, [now.copy()], same, finished, depth + 1):
					after[same.call(next)] = next
		states = after.values()
	return states
