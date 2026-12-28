@tool
extends RefCounted
## Finds mistakes in a game's files: wrong settings, names that lead nowhere, text marks that are
## never closed, and routes that go wrong. Nothing needs to be played.

const Content := preload("content.gd")
const Conditions := preload("conditions.gd")
const Schema := preload("schema.gd")
const Markup := preload("../stage/markup.gd")
const Translating := preload("translation.gd")
const Settings := preload("../trial/settings.gd")
const RouteBot := preload("../flow/route_bot.gd")

const GRAPH_SETTINGS := ["campaign", "chapter", "trial", "graph", "number", "title", "room", "start"]
const AUDIO := ["ogg", "wav", "mp3"]
const PICTURES := ["png", "webp", "svg", "jpg"]
const NO_FONT := "no font here has the character '%s'; on the web it shows as an empty box"
const ABOVE := "; settings for the whole file go above the first [section]"
const READABLE := ["flag", "has", "bond", "count", "skill", "visited", "chapter", "time"]

var content: Content
## { file, line, column, message, warning }. A warning does not stop the game from working.
var problems: Array[Dictionary] = []
## Pictures, sounds and scenes that the data names but that do not exist yet. The game runs without
## them. Path -> { file, line, uses }, where the file and line are the first that needs it.
var missing := {}
var bot: RouteBot

var _flags_read := {}  # flag -> [file, key]
var _flags_set := {}
var _counts_kept := {}
var _counts_read := {}  # name -> [path, at] of the first condition that reads it
var _fonts: Array = []
var _room_nodes := {}
var _scene_format := {}


func _init(of: Content) -> void:
	content = of


## Runs every check. Routes are walked only when the files themselves are in order, and for no longer than
## `walk_seconds`: 0 leaves the walk out, and a walk that runs out of time reports nothing.
func run(walk_seconds := INF) -> void:
	problems = content.problems.duplicate()
	if content.files.is_empty() or not content.problems.is_empty():
		# While a file cannot be read, everything in it would look missing, and that would hide the cause.
		return
	for path: String in content.files:
		_check_file(path)
	for flag: String in _flags_read:
		if not _flags_set.has(flag):
			_report(_flags_read[flag][0], _flags_read[flag][1], "reads 'flag.%s', which nothing ever sets%s"
					% [flag, Schema.suggest(flag, _flags_set.keys())])
	for name: String in _counts_read:
		if not _counts_kept.has(name):
			_report(_counts_read[name][0], _counts_read[name][1], "reads 'count.%s', which nothing ever counts%s"
					% [name, Schema.suggest(name, _counts_kept.keys())])
	_check_translations()
	if errors().is_empty() and walk_seconds > 0.0:
		bot = RouteBot.new(content, walk_seconds)
		bot.walk(func(graph: String, id: String, message: String) -> void:
			_report(graph, "/segment/" + id, "segment '%s' %s" % [id, message] if id != "" else message))
		_check_reached()
	problems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.line < b.line if a.file == b.file else a.file < b.file)


func errors() -> Array:
	return problems.filter(func(problem: Dictionary) -> bool: return not problem.get("warning", false))


static func describe(problem: Dictionary) -> String:
	return "%s:%d  %s" % [problem.file.trim_prefix("res://"), problem.line, problem.message]


func _report(file: String, key: String, message: String, warning := false) -> void:
	var line := content.line_of(file, key)
	for problem in problems:
		if problem.file == file and problem.line == line and problem.message == message:
			return
	problems.append({ file = file, line = line, column = 1, message = message, warning = warning })


func _report_line(file: String, line: int, message: String, warning := false) -> void:
	problems.append({ file = file, line = line, column = 1, message = message, warning = warning })


## A translation with a mistake would show broken marks, or a target that nobody can hit.
func _check_translations() -> void:
	var files := Translating.files(content)
	for language: String in files:
		var po := Translating.read(files[language])
		for error in po.errors:
			_report_line(files[language], error.line, error.message)
		for entry in po.entries:
			if entry.translation == "" or entry.fuzzy:
				continue
			var mistake := Translating.mistake(entry, content.styles().get("style", {}))
			if mistake != "":
				_report_line(files[language], entry.line, mistake)
			var letter := _letter_without_font(entry.translation)
			if letter != "":
				_report_line(files[language], entry.line, NO_FONT % letter, true)


## Notes that something in the game folder is needed but not there. `path` has no extension if any will do.
func _need(path: String, file: String, key: String) -> void:
	path = path.trim_prefix(content.root + "/")
	if missing.has(path):
		missing[path].uses += 1
	else:
		missing[path] = { file = file, line = content.line_of(file, key), uses = 1 }


func _check_file(path: String) -> void:
	var file: Dictionary = content.files[path]
	if file.kind == "scene" and _scene_format.is_empty():
		_scene_format = Schema.scene(content.line_settings())
	_check_value(file.data, _scene_format if file.kind == "scene" else Schema.format(file.kind), path, "")
	_find_set_flags(file.data)
	var same: Array = content.candidates(file.kind, file.name, path)
	if same.size() > 1 and same[0] != path:
		_report(path, "", "there is already a %s called '%s' in %s" % [file.kind, file.name, same[0].trim_prefix("res://")])
	match file.kind:
		"graph":
			_check_graph(path)
		"scene":
			_check_scene(path)
		"debate":
			for i: int in file.data.get("statement", []).size():
				var statement: Dictionary = file.data.statement[i]
				for who: String in statement:
					if who in content.names("character") and statement.get("voice") is String:
						_check_voice(who, statement.voice, path, "/statement/%d" % i)
		"duel":
			_check_duel_voices(path)
		"team_debate":
			for i: int in file.data.get("clash", []).size():
				var clash: Dictionary = file.data.clash[i]
				for who: String in clash:
					if who in content.names("character") and clash.get("voice") is String:
						_check_voice(who, clash.voice, path, "/clash/%d" % i)
				for who: String in clash.get("answer_voice", {}):
					if clash.answer_voice[who] is String:
						_check_voice(who, clash.answer_voice[who], path, "/clash/%d/answer_voice/%s" % [i, who])
		"room":
			_check_room(path)
		"world":
			_check_world(path)
		"skills":
			_check_skills(path)
		"theme":
			_check_theme(path)


func _check_value(value: Variant, schema: Dictionary, path: String, key: String) -> void:
	Schema.check(value, schema, key,
			func(at: String, message: String) -> void:
				_report(path, at, message + (ABOVE if message.contains("is not a setting") and _belongs_above(path, at) else "")),
			func(at: String, found: Variant, rule: Dictionary) -> void: _visit(path, at, found, rule))


func _visit(path: String, at: String, value: Variant, rule: Dictionary) -> void:
	if rule.has("x-names"):
		_check_name(path, at, value, rule["x-names"])
	if rule.has("x-key-names"):
		for name: String in value:
			if not rule.get("properties", {}).has(name):
				if _belongs_above(path, at + "/" + name):
					_report(path, at + "/" + name, "'%s' is not a setting here%s" % [name, ABOVE])
					continue
				_check_name(path, at + "/" + name, name, rule["x-key-names"], rule.get("properties", {}).keys())
	if rule.has("x-condition"):
		_check_condition(path, at, value)
	if rule.has("x-file") and value != "" and content.asset(value, path) == "":
		_need(value if content.files[path].kind != "room" else path.get_base_dir().path_join(value), path, at)
	if rule.has("x-text"):
		_check_letters(path, at, value)
		for error: String in Markup.parse(value, content.styles().get("style", {})).errors:
			_report(path, at, error)
		if not content.files[path].kind in ["debate", "duel", "team_debate"]:
			for span: Dictionary in Markup.parse(value, content.styles().get("style", {})).spans:
				if span.has("target"):
					_report(path, at, "there is no style called '%s'%s" % [span.target, Schema.suggest(span.target, Markup.STYLES.keys() + content.styles().get("style", {}).keys())])


## True for a setting of the whole file that has ended up inside a section.
func _belongs_above(path: String, at: String) -> bool:
	return at.count("/") > 1 and Schema.format(content.files[path].kind).get("properties", {}).has(at.get_file()) \
			and not content.names("character").has(at.get_file())


## Desktop systems fill in letters that a font lacks, but browsers show an empty box.
func _check_letters(path: String, at: String, text: String) -> void:
	var letter := _letter_without_font(text)
	if letter != "":
		_report(path, at, NO_FONT % letter, true)


func _letter_without_font(text: String) -> String:
	if _fonts.is_empty():
		_fonts = [ThemeDB.fallback_font]
		var own: Dictionary = content.theme().get("font", {})
		for name: String in [own.get("main", "")] + own.get("others", []):
			if content.asset(name) != "":
				_fonts.append(load(content.asset(name)))
		for name: String in content.styles().get("font", {}):
			var file := content.asset(content.styles().font[name])
			if file != "":
				_fonts.append(load(file))
	for letter in text:
		if letter.unicode_at(0) > 126 and not _fonts.any(func(font: Font) -> bool: return font.has_char(letter.unicode_at(0))):
			return letter
	return ""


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
		"setting_group":
			known = content.types.keys() + ["trial"]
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
			"count":
				if not _counts_read.has(of):
					_counts_read[of] = [path, at]
			"skill":
				_check_name(path, at, of, "skill")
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
			if key in ["count", "set_count"] and value[key] is Dictionary:
				for name: String in value[key]:
					_counts_kept[name] = true
			_find_set_flags(value[key])


func _check_graph(path: String) -> void:
	var data := content.data(path)
	var segments: Variant = data.get("segment", {})
	if not segments is Dictionary:
		return
	if data.has("trial") and data.has("room"):
		_check_seats(path, data)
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
	var allowed := Schema.segment(type, definition)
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
	if segment.get("music", "") is String and segment.get("music", "") != "" and not _has_any("audio/" + segment.music, AUDIO):
		_need("audio/" + segment.music, path, at + "/music")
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
				_report(path, at, "segment '%s' can finish with '%s' but nothing handles it; add next, or on.%s" % [id, outcome, outcome])


func _suggest_type(segment: Dictionary) -> String:
	for key: String in segment:
		var hint := Schema.suggest(key, content.types.keys())
		if hint != "" and not Schema.format("segment").properties.has(key):
			return hint
	return ""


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
			_check_line_files(line, path, "%s/%d" % [at, i])
			var speakers := line.keys().filter(func(key: String) -> bool: return content.names("character").has(key))
			if speakers.size() > 1:
				_report(path, "%s/%d" % [at, i], "one line can have only one speaker, not %s" % " and ".join(speakers))
	for name: String in branches:
		if not offered.has(name):
			_report(path, "/branch/" + name, "[branch.%s] is never offered as a choice" % name)


## Pictures and sounds that a line of dialogue uses.
func _check_line_files(line: Dictionary, path: String, at: String) -> void:
	for key: String in ["sound", "music"]:
		if line.get(key, "") is String and line.get(key, "") != "" and not _has_any("audio/" + line[key], AUDIO):
			_need("audio/" + line[key], path, at)
	for who: String in line:
		if not who in content.names("character"):
			continue
		_check_pose(who, line[who].keys()[0] if line[who] is Dictionary and line[who].size() > 0 else "default", path, at)
		if line.get("voice") is String:
			_check_voice(who, line.voice, path, at)


func _check_voice(who: String, voice: String, path: String, at: String) -> void:
	var file := "characters/%s/%s/%s" % [who, content.get_named("character", who).get("voice", "voice"), voice]
	if not _has_any(file, AUDIO):
		_need(file, path, at)


## A duel's phrases are all said by its opponent.
func _check_duel_voices(path: String) -> void:
	var data := content.data(path)
	var said := { "/final": data.get("final", {}) }
	for round: int in data.get("rounds", []).size():
		for i: int in data.rounds[round].size():
			said["/rounds/%d/%d" % [round, i]] = data.rounds[round][i]
	for at: String in said:
		if said[at] is Dictionary and said[at].get("voice") is String:
			_check_voice(str(data.get("opponent", "")), said[at].voice, path, at)


func _check_pose(who: String, pose: String, path: String, at: String) -> void:
	var home := content.find("character", who, path).get_base_dir().trim_prefix(content.root + "/")
	var sheet: Variant = content.get_named("character", who).get("sprites", {}).get("default", "art/default")
	var picture := "%s/%s/%s" % [home, sheet if sheet is String else sheet.get("dir", ""), pose]
	if not _has_any(picture, PICTURES):
		_need(picture, path, at)


func _has_any(name: String, kinds: Array) -> bool:
	return kinds.any(func(kind: String) -> bool: return ResourceLoader.exists("%s/%s.%s" % [content.root, name, kind]))


## Every node name in a room's scene, without opening it. Empty if the scene does not exist.
func _nodes_in(room_path: String) -> Dictionary:
	if not _room_nodes.has(room_path):
		var out := {}
		var scene: Variant = content.data(room_path).get("scene", "")
		var file := content.asset(scene, room_path) if scene is String else ""
		if file != "":
			_collect_nodes(load(file), out)
		_room_nodes[room_path] = out
	return _room_nodes[room_path]


func _collect_nodes(scene: PackedScene, out: Dictionary) -> void:
	var state := scene.get_state()
	for i in state.get_node_count():
		out[str(state.get_node_name(i))] = true
		if state.get_node_instance(i) != null:
			_collect_nodes(state.get_node_instance(i), out)


func _check_marker(title: String, room_path: String, path: String, at: String) -> void:
	var nodes := _nodes_in(room_path)
	if not nodes.is_empty() and not nodes.has(title):
		_report(path, at, "the room '%s' has no marker called '%s'%s" % [content.files[room_path].name, title, Schema.suggest(title, nodes.keys())])


func _check_room(path: String) -> void:
	var data := content.data(path)
	for name: String in data.get("exits", {}):
		_check_marker(name, path, path, "/exits/" + name)
		var exit: Dictionary = data.exits[name]
		var other := content.find("room", str(exit.get("to", "")), path)
		if other != "" and exit.has("at"):
			_check_marker(exit.at, other, path, "/exits/%s/at" % name)
			var doors: Array = content.data(other).get("exits", {}).keys()
			if _nodes_in(other).is_empty() and not exit.at in doors:
				# Without a scene the engine makes up a place to arrive, so this may be meant.
				_report(path, "/exits/%s/at" % name, "the room '%s' has no scene yet, and no exit called '%s'%s" % [exit.to, exit.at, Schema.suggest(exit.at, doors)], true)
	for name: String in data.get("spots", {}):
		_check_marker(name, path, path, "/spots/" + name)
	for name: String in data.get("variants", {}):
		for key: String in data.variants[name]:
			for node: String in data.variants[name][key]:
				_check_marker(node, path, path, "/variants/%s/%s" % [name, key])


func _check_world(path: String) -> void:
	var data := content.data(path)
	for name: String in data.get("room", {}):
		var room: Dictionary = data.room[name]
		var at := "/room/" + name
		var home := content.find("room", name, path)
		if home == "":
			continue
		if room.has("variant") and not content.data(home).get("variants", {}).has(room.variant):
			_report(path, at + "/variant", "the room '%s' has no variant called '%s'%s" % [name, room.variant,
					Schema.suggest(room.variant, content.data(home).get("variants", {}).keys())])
		for who: String in room.get("cast", {}):
			var person: Dictionary = room.cast[who]
			if not person.has("at"):
				_report(path, "%s/cast/%s" % [at, who], "'%s' needs 'at', the marker to stand at" % who)
			else:
				_check_marker(person.at, home, path, "%s/cast/%s" % [at, who])
			_check_pose(who, person.get("pose", "default"), path, "%s/cast/%s" % [at, who])
		for spot: String in room.get("spots", {}):
			_check_marker(spot, home, path, "%s/spots/%s" % [at, spot])


func _check_skills(path: String) -> void:
	for name: String in content.data(path):
		var changes: Variant = content.data(path)[name].get("change", {})
		if not changes is Dictionary:
			continue
		for group: String in changes:
			# Minigames that are still stand-ins have no settings to compare with.
			var known: Dictionary = content.trial_settings if group == "trial" else Settings.all(content, group)
			if group != "trial" and not content.types.get(group, {}).get("definition", {}).has("settings"):
				continue
			for setting: String in changes[group]:
				if not known.has(setting):
					_report(path, "/%s/change/%s/%s" % [name, group, setting], "'%s' is not a setting of %s%s" % [setting, group, Schema.suggest(setting, known.keys())])


func _check_theme(path: String) -> void:
	var data := content.data(path)
	for name: String in data.get("color", {}):
		if data.color[name] is String and not _is_color(data.color[name]):
			_report(path, "/color/" + name, "'%s' is not a colour; use a name such as 'white', or #rrggbb" % data.color[name])
	var music: Variant = data.get("title", {}).get("music", "")
	if music is String and music != "" and not _has_any("audio/" + music, AUDIO):
		_need("audio/" + music, path, "/title/music")


static func _is_color(text: String) -> bool:
	return Color.from_string(text, Color(-1, 0, 0)).r >= 0.0


## Everyone in a trial needs a seat of their own.
func _check_seats(path: String, data: Dictionary) -> void:
	var home := content.find("room", str(data.room), path)
	var taken := {}
	for who: String in content.names("character"):
		var file := content.find("character", who, path)
		var seat: Variant = content.data(file).get("seat")
		if not seat is int:
			continue
		if taken.has(seat):
			_report(file, "/seat", "%s already has seat %d" % [taken[seat], seat])
		taken[seat] = who
		if home != "" and not _nodes_in(home).is_empty() and not _nodes_in(home).has("seat_%d" % seat):
			_report(file, "/seat", "the room '%s' has no marker called 'seat_%d'" % [data.room, seat])


func _check_reached() -> void:
	if bot.gave_up or bot.ran_out:
		return
	for path: String in content.files:
		if content.files[path].kind != "graph":
			continue
		for id: String in content.data(path).segment:
			if not bot.reached.has(path + "/" + id):
				_report(path, "/segment/" + id, "segment '%s' can never be reached" % id)
