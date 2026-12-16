@tool
extends RefCounted
## Finds mistakes in a game's files: wrong settings, names that lead nowhere, text marks that are
## never closed, and routes that go wrong. Nothing needs to be played.

const Content := preload("content.gd")
const Conditions := preload("conditions.gd")
const Schema := preload("schema.gd")
const Markup := preload("../stage/markup.gd")
const RouteBot := preload("../flow/route_bot.gd")

const GRAPH_SETTINGS := ["campaign", "chapter", "trial", "number", "title", "room", "start"]
const READABLE := ["flag", "has", "bond", "visited", "chapter", "time"]

var content: Content
## { file, line, column, message, missing_file }. The last is true if only a picture, sound or scene is
## missing, which a stand-in covers.
var problems: Array[Dictionary] = []
var bot: RouteBot

var _flags_read := {}  # flag -> [file, key]
var _flags_set := {}
var _fonts: Array = []


func _init(of: Content) -> void:
	content = of


## Runs every check. Routes are walked only when the files themselves are in order.
func run() -> void:
	problems = content.problems.duplicate()
	if content.files.is_empty():
		return
	for path: String in content.files:
		_check_file(path)
	for flag: String in _flags_read:
		if not _flags_set.has(flag):
			_report(_flags_read[flag][0], _flags_read[flag][1], "reads 'flag.%s', which nothing ever sets%s"
					% [flag, Schema.suggest(flag, _flags_set.keys())])
	if errors().is_empty():
		bot = RouteBot.new(content)
		bot.walk(func(graph: String, id: String, message: String) -> void:
			_report(graph, "/segment/" + id, "segment '%s' %s" % [id, message] if id != "" else message))
		_check_reached()
	problems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.line < b.line if a.file == b.file else a.file < b.file)


func errors() -> Array:
	return problems.filter(func(problem: Dictionary) -> bool: return not problem.get("missing_file", false))


static func describe(problem: Dictionary) -> String:
	return "%s:%d  %s" % [problem.file.trim_prefix("res://"), problem.line, problem.message]


func _report(file: String, key: String, message: String, missing_file := false) -> void:
	var line := content.line_of(file, key)
	for problem in problems:
		if problem.file == file and problem.line == line and problem.message == message:
			return
	problems.append({ file = file, line = line, column = 1, message = message, missing_file = missing_file })


func _check_file(path: String) -> void:
	var file: Dictionary = content.files[path]
	_check_value(file.data, Schema.format(file.kind), path, "")
	_find_set_flags(file.data)
	var same: Array = content.candidates(file.kind, file.name, path)
	if same.size() > 1 and same[0] != path:
		_report(path, "", "there is already a %s called '%s' in %s" % [file.kind, file.name, same[0].trim_prefix("res://")])
	match file.kind:
		"graph":
			_check_graph(path)
		"scene":
			_check_scene(path)


func _check_value(value: Variant, schema: Dictionary, path: String, key: String) -> void:
	Schema.check(value, schema, key,
			func(at: String, message: String) -> void: _report(path, at, message),
			func(at: String, found: Variant, rule: Dictionary) -> void: _visit(path, at, found, rule))


func _visit(path: String, at: String, value: Variant, rule: Dictionary) -> void:
	if rule.has("x-names"):
		_check_name(path, at, value, rule["x-names"])
	if rule.has("x-key-names"):
		for name: String in value:
			if not rule.get("properties", {}).has(name):
				_check_name(path, at + "/" + name, name, rule["x-key-names"], rule.get("properties", {}).keys())
	if rule.has("x-condition"):
		_check_condition(path, at, value)
	if rule.has("x-file") and content.asset(value, path) == "":
		_report(path, at, "the file '%s' is missing; a stand-in is used" % value, true)
	if rule.has("x-text"):
		_check_letters(path, at, value)
		for error: String in Markup.parse(value, content.styles().get("style", {})).errors:
			_report(path, at, error)


## Desktop systems fill in letters that a font lacks, but browsers show an empty box.
func _check_letters(path: String, at: String, text: String) -> void:
	if _fonts.is_empty():
		_fonts = [ThemeDB.fallback_font]
		for name: String in content.styles().get("font", {}):
			var file := content.asset(content.styles().font[name])
			if file != "":
				_fonts.append(load(file))
	for letter in text:
		if letter.unicode_at(0) > 126 and not _fonts.any(func(font: Font) -> bool: return font.has_char(letter.unicode_at(0))):
			_report(path, at, "no font here has the character '%s'; on the web it shows as an empty box" % letter, true)
			return


func _check_name(path: String, at: String, name: String, kind: String, also := []) -> void:
	var known: Array
	match kind:
		"segment":
			known = content.data(path).get("segment", {}).keys()
		"item":
			known = content.names("clue") + content.names("gift")
		"gift_or_tag":
			known = content.names("gift")
			for gift: String in content.names("gift"):
				for tag: String in content.get_named("gift", gift).get("tags", []):
					known.append("tag." + tag)
		"style", "motion", "font":
			known = content.styles().get(kind, {}).keys() + Markup.BUILT_IN.get(kind, [])
		_:
			known = content.names(kind)
			var found := content.candidates(kind, name, path)
			if found.size() > 1:
				_report(path, at, "'%s' could be any of: %s" % [name, ", ".join(found.map(func(file: String) -> String:
					return file.trim_prefix(content.root + "/")))])
	if not name in known:
		_report(path, at, "there is no %s called '%s'%s" % [kind.replace("_", " "), name, Schema.suggest(name, known + also)])


func _check_condition(path: String, at: String, condition: String) -> void:
	var parsed := Conditions.parse(condition)
	if parsed.error != "":
		_report(path, at, "in the condition \"%s\": %s" % [condition, parsed.error])
		return
	for name: String in parsed.names:
		var of := name.get_slice(".", 1)
		match name.get_slice(".", 0):
			"flag":
				if not _flags_read.has(of):
					_flags_read[of] = [path, at]
			"has":
				_check_name(path, at, of, "item")
			"bond":
				_check_name(path, at, of, "character")
			"visited":
				if content.files[path].kind == "graph":
					_check_name(path, at, of, "segment")
			"chapter", "time":
				pass
			_:
				_report(path, at, "conditions cannot read '%s'; they can read: %s" % [name, ", ".join(READABLE)])


func _find_set_flags(value: Variant) -> void:
	if value is Array:
		value.map(_find_set_flags)
	elif value is Dictionary:
		for key: String in value:
			if key == "set":
				for flag: Variant in (value.set if value.set is Array else [value.set]):
					_flags_set[str(flag)] = true
			_find_set_flags(value[key])


func _check_graph(path: String) -> void:
	var data := content.data(path)
	var segments: Variant = data.get("segment", {})
	if not segments is Dictionary:
		return
	for id: String in segments:
		if segments[id] is Dictionary:
			_check_segment(path, id, segments[id])


func _check_segment(path: String, id: String, segment: Dictionary) -> void:
	var at := "/segment/" + id
	var found := segment.keys().filter(func(key: String) -> bool: return content.types.has(key))
	if found.size() != 1:
		_report(path, at, "segment '%s' needs exactly one type, such as scene or debate; it has %s%s" % [id,
				" and ".join(found) if found.size() > 0 else "none",
				_suggest_type(segment) if found.is_empty() else ""])
		return
	var type: String = found[0]
	var definition: Dictionary = content.types[type].definition
	var allowed := segment_schema(type, definition)
	for key: String in segment:
		if not allowed.properties.has(key):
			_report(path, "%s/%s" % [at, key], "'%s' is not a setting for '%s' segments%s" % [key, type,
					"; settings for the whole file go above the first [section]" if key in GRAPH_SETTINGS
					else Schema.suggest(key, allowed.properties.keys())])
	var known := segment.duplicate()
	for key: String in segment:
		if not allowed.properties.has(key):
			known.erase(key)
	_check_value(known, allowed, path, at)
	if segment.has("when") and not segment.has("next"):
		_report(path, at + "/when", "a segment with 'when' needs 'next', which is followed when it is skipped")
	if type == "end":
		return
	var rules: RefCounted = content.rules(type)
	rules.check(segment, at, content, path, _report)
	var possible: Array = graph_endings(segment, path) if type == "graph" else rules.outcomes(segment, content, path)
	if definition.get("can_fail", false):
		possible.append("failed")
	if segment.get("on") is Dictionary:
		for outcome: String in segment.on:
			if not outcome in possible:
				_report(path, "%s/on/%s" % [at, outcome], "segment '%s' can never finish with '%s' (possible: %s)" % [id, outcome, ", ".join(possible)])
	if not segment.has("next"):
		for outcome: String in possible:
			# A loss that leads nowhere means trying again.
			if outcome != "failed" and not segment.get("on", {}).has(outcome):
				_report(path, at, "segment '%s' can finish with '%s' but nothing handles it" % [id, outcome])


func _suggest_type(segment: Dictionary) -> String:
	for key: String in segment:
		var hint := Schema.suggest(key, content.types.keys())
		if hint != "" and not Schema.format("segment").properties.has(key):
			return hint
	return ""


## The full schema for one type of segment.
static func segment_schema(type: String, definition: Dictionary) -> Dictionary:
	var out: Dictionary = Schema.format("segment").duplicate(true)
	out.properties.merge(Schema.expand(definition.get("keys", {})))
	out.properties[type] = Schema.expand(definition.get("value", { type = "string" }))
	out.required = [type] + definition.get("required", [])
	return out


func graph_endings(segment: Dictionary, path: String) -> Array:
	var out := []
	for inner: Variant in content.get_named("graph", str(segment.graph), path).get("segment", {}).values():
		if inner is Dictionary and inner.has("end") and not inner.end in out:
			out.append(inner.end)
	return out


func _check_scene(path: String) -> void:
	var data := content.data(path)
	var branches: Dictionary = data.get("branch", {})
	var lists := { "/lines": data.get("lines", []) }
	for name: String in branches:
		lists["/branch/%s/lines" % name] = branches[name].get("lines", [])
	var offered := {}
	for at: String in lists:
		for i: int in lists[at].size():
			var line: Dictionary = lists[at][i]
			for name: String in line.get("choice", []):
				offered[name] = true
				if not branches.has(name):
					_report(path, "%s/%d" % [at, i], "choice '%s' has no [branch.%s]%s" % [name, name, Schema.suggest(name, branches.keys())])
			var speakers := line.keys().filter(func(key: String) -> bool: return content.names("character").has(key))
			if speakers.size() > 1:
				_report(path, "%s/%d" % [at, i], "one line can have only one speaker, not %s" % " and ".join(speakers))
	for name: String in branches:
		if not offered.has(name):
			_report(path, "/branch/" + name, "[branch.%s] is never offered as a choice" % name)


func _check_reached() -> void:
	if bot.gave_up:
		return
	for path: String in content.files:
		if content.files[path].kind != "graph":
			continue
		for id: String in content.data(path).segment:
			if not bot.reached.has(path + "/" + id):
				_report(path, "/segment/" + id, "segment '%s' can never be reached" % id)
