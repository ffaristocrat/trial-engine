@tool
extends "../segment_rules.gd"
## A scene can finish with any outcome named in its lines, or with `done` by running out of them.

const Conditions := preload("../../content/conditions.gd")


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


func asks(segment: Dictionary, content: RefCounted, from: String) -> Dictionary:
	var path: String = content.find("scene", str(segment.scene), from)
	return { path: asked_by(content.data(path)) } if path != "" else {}


## What a line can do, apart from being said.
enum { NOTHING, CHANGES, LEADS }


## Whether playing a scene can do anything but show its lines: change the story, or end with a named outcome.
static func acts(data: Dictionary) -> bool:
	for line: Dictionary in data.get("lines", []):
		if _does(line, data) != NOTHING:
			return true
	return false


## The conditions a scene can ask, as a segment's `asks` lists them. Those of lines that are only said are
## never asked.
static func asked_by(data: Dictionary) -> Array:
	var out := []
	if not acts(data):
		return out
	var all: Array = data.get("lines", []).duplicate()
	for branch: Dictionary in data.get("branch", {}).values():
		if branch.has("when"):
			out.append({ when = branch.when })
		all.append_array(branch.get("lines", []))
	for line: Dictionary in all:
		if line.has("when"):
			match _does(line, data):
				CHANGES: out.append({ when = line.when, does = line })
				LEADS: out.append({ when = line.when })
	return out


## For a scene that may or may not be played: the parts of it that have nothing to do with each other, so
## that each can be offered to the state as a change that stays open, as [{ id, lines, changes, reads, once,
## open }]. `lines` are the lines of the scene itself that belong to the part; what a choice among them
## leads to belongs to it too. A scene that can end with a named outcome is one part, without `lines`, since
## every line after that depends on it. `changes` and `reads` are names as State.seen_as gives them. `once`
## says that playing the part again could do nothing new, and `open` is false if it asks about something
## that changes without an effect, such as a visit. Then it cannot wait. Lines that change nothing a
## condition can read are left out.
static func parts(data: Dictionary, graph: String, path: String) -> Array:
	var lines: Array = data.get("lines", [])
	var all := lines.duplicate()
	for branch: Dictionary in data.get("branch", {}).values():
		all.append_array(branch.get("lines", []))
	if all.any(func(line: Dictionary) -> bool: return line.has("outcome")):
		var whole := _part(all, graph, asked_by(data).map(func(ask: Dictionary) -> String: return ask.when))
		whole.id = "scene " + path
		whole.erase("lines")
		return [whole] if whole.changes.size() > 0 else []
	# Lines belong together if one changes what the other reads or changes. Each group is a list of line
	# numbers.
	var groups: Array[Dictionary] = []
	for i in lines.size():
		if _does(lines[i], data) == NOTHING:
			continue
		var group := { lines = [i], within = [], conditions = [], choice = lines[i].has("choice") }
		_add_led_to(lines[i], data, group, {})
		var facts := _part([lines[i]] + group.within, graph, group.conditions.duplicate())
		group.changes = facts.changes
		group.names = facts.names
		for other: Dictionary in groups.duplicate():
			if other.changes.any(func(name: String) -> bool: return group.names.has(name)) or group.changes.any(func(name: String) -> bool: return other.names.has(name)):
				groups.erase(other)
				for key: String in ["lines", "within", "conditions", "changes"]:
					group[key].append_array(other[key])
				group.names.merge(other.names)
				group.choice = group.choice or other.choice
		groups.append(group)
	var found := []
	for group in groups:
		group.lines.sort()
		var own: Array = group.lines.map(func(i: int) -> Dictionary: return lines[i])
		var part := _part(own + group.within, graph, group.conditions)
		if part.changes.is_empty():
			continue
		part.lines = own
		if group.choice:
			# A different choice the second time makes a second time differ.
			part.once = false
			part.id = "scene %s %s" % [path, group.lines]
		else:
			# The same lines do the same in whichever scene they are.
			part.id = "lines " + JSON.stringify(own.map(func(line: Dictionary) -> Dictionary:
				var kept := {}
				for key: String in line:
					if key == "when" or key in State.EFFECTS:
						kept[key] = line[key]
				return kept), "", true)
		found.append(part)
	return found


## Adds to a group the lines and conditions of every branch that a line's choice can lead to.
static func _add_led_to(line: Dictionary, data: Dictionary, group: Dictionary, within: Dictionary) -> void:
	for name: String in line.get("choice", []):
		if within.has(name):
			continue
		within[name] = true
		var branch: Dictionary = data.get("branch", {}).get(name, {})
		if branch.has("when"):
			group.conditions.append(branch.when)
		for inner: Dictionary in branch.get("lines", []):
			group.within.append(inner)
			_add_led_to(inner, data, group, within)


## What lines change and what their conditions read. `conditions` are those of anything but the lines.
static func _part(lines: Array, graph: String, conditions := []) -> Dictionary:
	var out := { lines = lines, changes = [], reads = [], names = {}, once = true, open = true }
	for line: Dictionary in lines:
		if line.has("when") and not line.when in conditions:
			conditions.append(line.when)
	for condition: String in conditions:
		for name: String in Conditions.parse(condition).names:
			var known := State.seen_as(name, graph)
			if known == "" or known.begins_with("visited:"):
				out.open = out.open and name.begins_with("skill.")
			elif not known in out.reads:
				out.reads.append(known)
				out.names[known] = true
	for line: Dictionary in lines:
		for name in State.names_of(line):
			if not name in out.changes:
				out.changes.append(name)
				out.names[name] = true
		# Something that adds up makes a second time differ.
		if ["give", "take", "bond", "count", "coins"].any(func(key: String) -> bool: return line.has(key)):
			out.once = false
	if out.changes.any(func(name: String) -> bool: return name in out.reads):
		out.once = false
	return out


## Every state that playing one part of a scene can lead to.
static func play_part(part: Dictionary, data: Dictionary, graph: String, state: State, same: Callable) -> Array:
	if not part.has("lines"):
		return play(data, graph, state, same).map(func(result: Dictionary) -> State: return result.state)
	return _read_lines(data, part.lines, graph, [state.copy()], same, [], 0)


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
		var does := _does(line, data)
		if does == NOTHING:
			continue  # whether it is said or not changes nothing, so its condition need not be asked
		var after := {}
		for now: State in states:
			if line.has("when"):
				# If all that depends on the condition can never be asked about, nor need the condition be.
				var met := now.holds(line.when, graph) if does == LEADS or now.shows(line) else now.holds_unseen(line.when, graph)
				if not met:
					after[same.call(now)] = now
					continue
			now.apply(line)
			if line.has("outcome"):
				finished.append({ outcome = line.outcome, state = now })
				continue
			var open: Array = [] if does != LEADS else (line.get("choice", []) as Array).filter(func(name: String) -> bool:
				var branch: Dictionary = data.get("branch", {}).get(name, {})
				return not branch.has("when") or now.holds(branch.when, graph))
			if open.is_empty():
				after[same.call(now)] = now
			for name: String in open:
				for next: State in _read_lines(data, data.get("branch", {}).get(name, {}).get("lines", []), graph, [now.copy()], same, finished, depth + 1):
					after[same.call(next)] = next
		states = after.values()
	return states


## LEADS for a line that ends the scene or offers a choice on which something depends, CHANGES for one that
## only has effects, and NOTHING for one that is only said.
static func _does(line: Dictionary, data: Dictionary, within := {}) -> int:
	if line.has("outcome"):
		return LEADS
	for name: String in line.get("choice", []):
		if within.has(name):
			continue  # a branch that offers itself again
		within[name] = true
		for inner: Dictionary in data.get("branch", {}).get(name, {}).get("lines", []):
			if _does(inner, data, within) != NOTHING:
				return LEADS
	for key: String in State.EFFECTS:
		if line.has(key):
			return CHANGES
	return NOTHING
