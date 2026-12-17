@tool
extends RefCounted
## Works out what could come next while typing in a story file. It follows the same definitions as the
## checks, so a new kind of file or segment needs no changes here.

const Schema := preload("../content/schema.gd")
const Checks := preload("../content/checks.gd")
const Conditions := preload("../content/conditions.gd")
const Markup := preload("../stage/markup.gd")

var _content: RefCounted
var _names_of := {}  # setting -> what its text names, such as talk -> scene


func _init(content: RefCounted) -> void:
	_content = content
	for kind: String in ["game", "graph", "scene", "world", "room", "character", "debate", "duel", "clues", "gifts", "skills", "styles"]:
		_collect(Schema.format(kind), "")
	for type: String in content.types:
		_collect(Checks.segment_schema(type, content.types[type].definition), "")
	for name: String in Schema.definitions():
		_collect(Schema.definitions()[name], "")


## Words that fit at a place in a file. `lines` is the text, and `line` and `column` count from 0.
func at(path: String, lines: PackedStringArray, line: int, column: int) -> Array:
	var before := lines[line].left(column)
	var found: Array = _inside_text(path, before, lines) if _is_in_text(before) else _setting(path, before, lines, line)
	var out := []
	for word: String in found:
		if word != "" and not word in out:
			out.append(word)
	out.sort()
	return out


static func _is_in_text(before: String) -> bool:
	return RegEx.create_from_string("(?<!\\\\)\"").search_all(before).size() % 2 == 1


func _inside_text(path: String, before: String, lines: PackedStringArray) -> Array:
	var typed := before.get_slice("\"", before.count("\""))
	# A mark inside what someone says.
	if typed.rfind("[") > typed.rfind("]"):
		return _content.styles().get("style", {}).keys() + Markup.STYLES.keys() + Markup.SETTINGS
	var keys := RegEx.create_from_string("([A-Za-z0-9_.]+)\\s*=").search_all(RegEx.create_from_string("\"[^\"]*\"").sub(before, "", true))
	if keys.is_empty():
		return []
	var key: String = keys[-1].get_string(1)
	var last := key.get_slice(".", key.count("."))
	if key.begins_with("on."):
		last = "next"
	if last == "when":
		return _condition_words(path, lines)
	return _known(_names_of.get(last, ""), path, lines)


func _known(kind: String, path: String, lines: PackedStringArray) -> Array:
	match kind:
		"":
			return []
		"segment":
			# From the text itself, so that a segment can be named as soon as it is written.
			var out := []
			for text in lines:
				if text.strip_edges().begins_with("[segment."):
					out.append(text.get_slice("[segment.", 1).get_slice("]", 0))
			return out
		"item":
			return _content.names("clue") + _content.names("gift")
		"style", "motion", "font":
			return _content.styles().get(kind, {}).keys() + Markup.BUILT_IN.get(kind, [])
	return _content.names(kind)


func _condition_words(path: String, lines: PackedStringArray) -> Array:
	var out := ["chapter", "time.night", "and", "or", "not"]
	for clue: String in _known("item", path, lines):
		out.append("has." + clue)
	for who: String in _content.names("character"):
		out.append("bond." + who)
	for id: String in _known("segment", path, lines):
		out.append("visited." + id)
	var flags := {}
	for file: String in _content.files:
		_find_flags(_content.files[file].data, flags)
	for flag: String in flags:
		out.append("flag." + flag)
	return out


static func _find_flags(value: Variant, flags: Dictionary) -> void:
	if value is Array:
		for item: Variant in value:
			_find_flags(item, flags)
	elif value is Dictionary:
		for key: String in value:
			if key == "set":
				for flag: Variant in (value.set if value.set is Array else [value.set]):
					flags[str(flag)] = true
			_find_flags(value[key], flags)


## The name of a setting, or of whoever speaks.
func _setting(path: String, before: String, lines: PackedStringArray, line: int) -> Array:
	var word := RegEx.create_from_string("[A-Za-z0-9_.]*$").search(before).get_string()
	if before.strip_edges().begins_with("#") or before.strip_edges().begins_with("["):
		return []
	# After "=", only a value can follow, unless a { opens a new table.
	var open := before.rfind("{")
	if before.contains("=") and open < before.rfind("="):
		var since := before.substr(maxi(open, 0))
		if open < 0 or since.rfind(",") < since.rfind("="):
			return []
	if word.contains("."):
		return _after_dot(word, path, lines, line)
	var kind: String = _content.files[path].kind if _content.files.has(path) else ""
	var section := _section(lines, line)
	if kind == "graph" and section.begins_with("segment."):
		var type := _type_in(lines, line)
		if type == "":
			return _content.types.keys() + Schema.format("segment").properties.keys()
		return Checks.segment_schema(type, _content.types[type].definition).properties.keys()
	if kind == "scene" and open >= 0:
		return _content.names("character") + Schema.definitions().line.properties.keys()
	if kind == "debate" and section == "statement":
		return _content.names("character") + Schema.format("debate").properties.statement.items.properties.keys()
	if kind == "world" and open >= 0:
		return Schema.definitions().world_thing.properties.keys()
	return Schema.format(kind).get("properties", {}).keys() if section == "" else []


func _after_dot(word: String, _path: String, lines: PackedStringArray, line: int) -> Array:
	var head := word.get_slice(".", 0)
	if head in _content.names("character"):
		return _poses(head)
	var type := _type_in(lines, line)
	match head:
		"answers":
			return _content.names(_content.types.get(type, {}).get("definition", {}).get("keys", {}).get("answers", {}).get("x-key-names", ""))
		"on":
			return ["failed", "solved", "won", "done"]
		"do":
			return Schema.definitions().effects.properties.keys()
		"cast":
			return _content.names("character")
	return []


## Poses that have a picture, or that some line already uses.
func _poses(who: String) -> Array:
	var out := ["default"]
	for file: String in _content.files:
		_find_poses(_content.files[file].data, who, out)
	return out


static func _find_poses(value: Variant, who: String, out: Array) -> void:
	if value is Array:
		for item: Variant in value:
			_find_poses(item, who, out)
	elif value is Dictionary:
		for key: String in value:
			if key == who and value[key] is Dictionary and value[key].size() == 1 and value[key].values()[0] is String:
				out.append(value[key].keys()[0])
			_find_poses(value[key], who, out)


static func _section(lines: PackedStringArray, line: int) -> String:
	for i in range(line, -1, -1):
		var text := lines[i].strip_edges()
		if text.begins_with("[") and not lines[i].begins_with("\t") and text.contains("]"):
			return text.trim_prefix("[").trim_prefix("[").get_slice("]", 0)
	return ""


## The type of the segment around a line.
func _type_in(lines: PackedStringArray, line: int) -> String:
	var first := line
	while first > 0 and not lines[first].begins_with("["):
		first -= 1
	for i in range(first + 1, lines.size()):
		if lines[i].begins_with("["):
			break
		var key := lines[i].get_slice("=", 0).strip_edges()
		if _content.types.has(key):
			return key
	return ""


func _collect(schema: Variant, setting: String) -> void:
	if not schema is Dictionary:
		return
	if schema.has("$ref"):
		schema = Schema.definitions().get(str(schema["$ref"]).get_file(), {})
		if setting == "":
			return
	if schema.get("x-names") is String and setting != "" and not _names_of.has(setting):
		_names_of[setting] = schema["x-names"]
	for option: Variant in schema.get("anyOf", []) if schema.get("anyOf") is Array else []:
		_collect(option, setting)
	if schema.get("items") is Dictionary:
		_collect(schema.items, setting)
	if schema.get("additionalProperties") is Dictionary:
		_collect(schema.additionalProperties, setting if schema.get("type", "") != "object" else "")
	if schema.get("properties") is Dictionary:
		for name: String in schema.properties:
			_collect(schema.properties[name], name)
