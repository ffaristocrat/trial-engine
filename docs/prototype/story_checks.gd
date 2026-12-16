extends RefCounted
## Checks a game's data files and walks every route through its graphs.
## Prototype: it proves the approach and is meant to be rewritten, not extended.
## It does not report references to missing files, because the sample is abridged.

const Reader := preload("toml_reader.gd")
const Conditions := preload("conditions.gd")

const ASK := ["answers", "otherwise"]
## Each segment type: the settings it takes, and the outcomes it always has.
## Question and debate outcomes come from their answers instead.
const TYPES := {
	scene = [[], ["done"]], movie = [[], ["done"]], loadout = [[], ["done"]], reconstruct = [[], ["done"]],
	explore = [["rooms", "must_find", "may_find"], ["done"]], free_time = [["slots"], ["done"]], hub = [[], ["done"]],
	duel = [[], ["won"]], team_debate = [[], ["won"]], rhythm = [[], ["won"]], blocks = [[], ["solved"]],
	present = [ASK, []], person = [ASK, []], word = [ASK, []], spot = [ASK, []], vote = [ASK, []], drive = [ASK, []],
	choice = [["options", "otherwise"], []], debate = [[], []], graph = [[], []], end = [[], []],
}
const COMMON := ["next", "on", "do", "when", "pov"]
const FILE_SETTINGS := ["trial", "chapter", "campaign", "number", "title", "room", "start"]

var problems: PackedStringArray = []
var files := {}          # file name -> {data, lines}
var graphs := {}         # graph name -> file name
var debates := {}        # debate name -> file name
var routes := {}         # graph name -> {route as text: its ending}
var reached := {}        # "graph/segment" -> true

## `edits` maps a file name to [old text, new text]; run_checks.gd uses it to plant mistakes.
func read(dir: String, edits := {}) -> void:
	for d in DirAccess.get_directories_at(dir): read(dir.path_join(d), edits)
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".toml"): continue
		var text := FileAccess.get_file_as_string(dir.path_join(f))
		if edits.has(f):
			assert(text.contains(edits[f][0]), "text to replace not found in " + f)
			text = text.replace(edits[f][0], edits[f][1])
		var reader := Reader.new()
		var data := reader.parse(text)
		if reader.error != "": problems.append("%s:%s" % [f, reader.error]); continue
		files[f] = {data = data, lines = reader.line_of}
		if data.has("segment"): graphs["trial" if data.has("trial") else data.get("chapter", "campaign")] = f
		if data.has("debate"): debates[data.debate] = f

func check() -> void:
	for g in graphs: _check_graph(g)
	for d in debates: _check_debate(debates[d])
	for f in files: if files[f].data.has("lines"): _check_scene(f)
	_check_flags()

func _report(f: String, key: String, message: String) -> void:
	var line := "%s:%d  %s" % [f, files[f].lines.get(key, 0), message]
	if not line in problems: problems.append(line)

func _list(v) -> Array: return v if v is Array else [v]

func _type(s: Dictionary) -> String:
	for k in s: if TYPES.has(k): return k
	return ""

## A route is a name, or a table with `to`, an optional `when`, and effects.
func _targets(v) -> Array:
	return _list(v).map(func(r): return r.to if r is Dictionary else r)

func _outcomes(s: Dictionary) -> Array:
	var type := _type(s)
	var out: Array = TYPES[type][1].duplicate()
	if type == "graph" and graphs.has(s.graph):
		for x in files[graphs[s.graph]].data.segment.values(): if x.has("end"): out.append(x.end)
	elif type == "debate" and debates.has(s.debate):
		for st in files[debates[s.debate]].data.statement:
			for a in _answers(st).values(): if not a in out: out.append(a)
	elif TYPES[type][0] == ASK:
		for a in s.answers.values():
			var o: String = a.outcome if a is Dictionary else a
			if not o in out: out.append(o)
		if s.has("otherwise"): out.append(s.otherwise)
	return out if out.size() > 0 else ["solved"]

## What can be fired at a statement, and the outcome of each: {"clue" or "lie.clue": outcome}
func _answers(statement: Dictionary) -> Dictionary:
	var out := {}
	for kind in ["weak", "support"]:
		for t in statement.get(kind, {}).values():
			for c in t:
				if c == "lie": for l in t.lie: out["lie." + l] = t.lie[l]
				else: out[c] = t[c]
	return out

func _check_graph(g: String) -> void:
	var f: String = graphs[g]
	var d: Dictionary = files[f].data
	var found := {d.start: true}
	var todo: Array = [d.start]
	for id in d.segment:
		var s: Dictionary = d.segment[id]
		var at := "/segment/%s" % id
		var types := s.keys().filter(func(k): return TYPES.has(k))
		if types.size() != 1: _report(f, at, "segment '%s' needs exactly one type, such as scene or debate; it has %d" % [id, types.size()]); continue
		for k in s:
			if k in COMMON or k == types[0] or k in TYPES[types[0]][0]: continue
			var hint := "; settings for the whole file go above the first [section]" if k in FILE_SETTINGS else ""
			_report(f, at + "/" + k, "'%s' is not a setting for '%s' segments%s" % [k, types[0], hint])
		if types[0] == "end": continue
		var can := _outcomes(s)
		for o in s.get("on", {}):
			if o != "failed" and not o in can: _report(f, "%s/on/%s" % [at, o], "segment '%s' can never finish with '%s' (possible: %s)" % [id, o, ", ".join(can)])
		if not s.has("next"):
			for o in can: if not s.get("on", {}).has(o): _report(f, at, "segment '%s' can finish with '%s' but nothing handles it" % [id, o])
	while todo.size() > 0:
		var id: String = todo.pop_back()
		var s: Dictionary = d.segment[id]
		var ways := {"next": s.get("next", []), "hub": s.get("hub", [])}
		for o in s.get("on", {}): ways["on/" + o] = s.on[o]
		for w in ways: for t in _targets(ways[w]):
			if not d.segment.has(t): _report(f, "/segment/%s/%s" % [id, w], "route to '%s', which does not exist" % t)
			elif not found.has(t): found[t] = true; todo.append(t)
	for id in d.segment: if not found.has(id): _report(f, "/segment/" + id, "segment '%s' can never be reached" % id)

func _check_debate(f: String) -> void:
	var d: Dictionary = files[f].data
	var have: Array = d.ammo.duplicate()
	for s in d.statement: have.append_array(s.get("absorb", {}).values())
	for i in d.statement.size():
		var s: Dictionary = d.statement[i]
		var text := ""
		for k in s: if s[k] is Dictionary and not k in ["weak", "support", "absorb"]: text = s[k].values()[0]
		for kind in ["weak", "support", "absorb"]: for t in s.get(kind, {}):
			if not (text.contains("[%s]" % t) and text.contains("[/%s]" % t)): _report(f, "/statement/%d" % i, "target '%s' is not marked in the text" % t)
		for a in _answers(s):
			if not a.trim_prefix("lie.") in have: _report(f, "/statement/%d" % i, "answer '%s' is not available in this debate" % a)
			elif a.begins_with("lie.") and not d.get("lies", {}).has(a.trim_prefix("lie.")): _report(f, "/statement/%d" % i, "[lies] has no text for '%s'" % a.trim_prefix("lie."))

func _check_scene(f: String) -> void:
	var d: Dictionary = files[f].data
	var branches: Dictionary = d.get("branch", {})
	var lists := {"/lines": d.lines}
	for b in branches: lists["/branch/%s/lines" % b] = branches[b].get("lines", [])
	var offered := {}
	for at in lists: for i in lists[at].size(): for b in lists[at][i].get("choice", []):
		offered[b] = true
		if not branches.has(b): _report(f, "%s/%d" % [at, i], "choice '%s' has no [branch.%s]" % [b, b])
	for b in branches: if not offered.has(b): _report(f, "/branch/" + b, "[branch.%s] is never offered as a choice" % b)

func _check_flags() -> void:
	var reads := {}
	var sets := {}
	for f in files: _find_flags(files[f].data, f, "", reads, sets)
	for r in reads: if not sets.has(r): _report(reads[r][0], reads[r][1], "reads 'flag.%s', which nothing ever sets" % r)

func _find_flags(v, f: String, at: String, reads: Dictionary, sets: Dictionary) -> void:
	if v is Array: for i in v.size(): _find_flags(v[i], f, "%s/%d" % [at, i], reads, sets)
	if not v is Dictionary: return
	for k in v:
		var here := "%s/%s" % [at, k]
		if k == "when": for n in Conditions.names(v[k]): if n.begins_with("flag."): reads[n.trim_prefix("flag.")] = [f, here]
		if k == "set": for x in _list(v[k]): sets[x] = true
		_find_flags(v[k], f, here, reads, sets)

## Walks every route and returns [[ending, state], ...]. Lists routes one by one, so it only suits short graphs;
## merge_routes.gd shows how to keep long ones fast.
func walk(g: String, state := {has = {}, flags = {}, visited = {}, protagonist = ""}) -> Array:
	var f: String = graphs[g]
	var segments: Dictionary = files[f].data.segment
	var endings := []
	var todo := [[files[f].data.start, state.duplicate(true), []]]
	while todo.size() > 0:
		var now: Array = todo.pop_back()
		var id: String = now[0]
		var st: Dictionary = now[1]
		var trail: Array = now[2] + [id]
		if not segments.has(id): continue
		var s: Dictionary = segments[id]
		var type := _type(s)
		if type == "": continue
		reached[g + "/" + id] = true
		_apply(st, s.get("do", {}))
		if type == "end":
			if not routes.has(g): routes[g] = {}
			routes[g][" > ".join(trail)] = s.end
			endings.append([s.end, st]); continue
		var results := []                                  # [outcome, state after it]
		match type:
			"graph": results = walk(s.graph, st) if graphs.has(s.graph) else [["done", st]]
			"hub":
				var open := false
				for i in s.hub.size():
					var key := "%s/%s/%d" % [g, id, i]
					var r := _pick(g, s.hub[i], st)
					if st.visited.has(key) or r.is_empty(): continue
					open = true
					var s2 := st.duplicate(true); s2.visited[key] = true
					todo.append([r.to, s2, trail])
				if open: continue
				results = [["done", st]]
			"explore":
				for c in s.get("must_find", []): st.has[c] = true
				var extra: Array = s.get("may_find", [])   # each optional clue is found or missed
				for mask in 1 << extra.size():
					var s2 := st.duplicate(true)
					for i in extra.size(): if mask & (1 << i): s2.has[extra[i]] = true
					results.append(["done", s2])
			_:
				var needs: Array = files[debates[s.debate]].data.ammo if type == "debate" and debates.has(s.debate) else s.answers.keys() if type == "present" else []
				for c in needs: if not st.has.has(c): _report(f, "/segment/" + id, "needs clue '%s', which is missing on this route: %s" % [c, " > ".join(trail)])
				var can := _outcomes(s)
				for a in s.get("answers", {}).values(): if a is Dictionary and a.has("when") and not Conditions.eval(a.when, _look(g, st)): can.erase(a.outcome)
				if s.get("on", {}).has("failed"): can.append("failed")
				for o in can: results.append([o, st])
		for r in results:
			var s2: Dictionary = r[1].duplicate(true)
			s2.visited[g + "/" + id] = true
			var way = s.get("on", {}).get(r[0], s.get("next"))
			if way == null: continue
			var to := _pick(g, way, s2)
			if to.is_empty(): _report(f, "/segment/" + id, "no route matches after '%s'" % r[0]); continue
			if trail.size() > 60: _report(f, "/segment/" + id, "this route never ends"); continue
			_apply(s2, to)
			todo.append([to.to, s2, trail])
	return endings

## The first route whose condition holds, as a table.
func _pick(g: String, way, st: Dictionary) -> Dictionary:
	for r in _list(way):
		if r is String: return {to = r}
		if not r.has("when") or Conditions.eval(r.when, _look(g, st)): return r
	return {}

func _apply(st: Dictionary, effects: Dictionary) -> void:
	for c in _list(effects.get("give", [])): st.has[c] = true
	for x in _list(effects.get("set", [])): st.flags[x] = true
	if effects.has("protagonist"): st.protagonist = effects.protagonist

func _look(g: String, st: Dictionary) -> Callable:
	return func(name: String):
		var part := name.split(".", true, 1)
		match part[0]:
			"has": return st.has.has(part[1])
			"flag": return st.flags.has(part[1])
			"visited": return st.visited.has(g + "/" + part[1])
		return false
