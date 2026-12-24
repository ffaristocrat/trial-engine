@tool
extends RefCounted
## Checks data against a schema. Schemas use a small part of JSON Schema draft-04, so the same
## definitions serve these checks and VS Code. Keys that start with x- are the engine's own:
##   x-names = "clue"        this text is the name of a clue
##   x-key-names = "clue"    the keys of this table, other than its listed properties, are such names
##   x-condition = true      this text is a condition
##   x-file = true           this text is the path of a file in the game folder
##   x-text = true           this text is shown to the player and may hold marks
##   x-key-text = true       the keys of this table are shown to the player
## `include` copies the properties of a shared definition into this one.

static var _definitions := {}
static var _formats := {}


static func definitions() -> Dictionary:
	if _definitions.is_empty():
		_definitions = _read("res://addons/trial_engine/formats/definitions.toml")
		for name: String in _definitions:
			_definitions[name] = expand(_definitions[name])
	return _definitions


## The schema for one kind of file, or {} if there is none.
static func format(kind: String) -> Dictionary:
	if not _formats.has(kind):
		var path := "res://addons/trial_engine/formats/%s.toml" % kind
		_formats[kind] = expand(_read(path)) if FileAccess.file_exists(path) else {}
	return _formats[kind]


## The full schema for one type of segment.
static func segment(type: String, definition: Dictionary) -> Dictionary:
	var out: Dictionary = format("segment").duplicate(true)
	out.properties.merge(expand(definition.get("keys", {})))
	out.properties[type] = expand(definition.get("value", { type = "string" }))
	out.required = [type] + definition.get("required", [])
	return out


## The schema for a scene whose lines can also have `line_settings`, as name -> schema.
static func scene(line_settings: Dictionary) -> Dictionary:
	var out: Dictionary = format("scene")
	if line_settings.is_empty():
		return out
	out = out.duplicate(true)
	var line: Dictionary = definitions().line.duplicate(true)
	line.properties.merge(expand(line_settings))
	out.properties.lines.items = line
	out.properties.branch.additionalProperties.properties.lines.items = line
	return out


static func expand(schema: Variant) -> Variant:
	if schema is Array:
		return schema.map(expand)
	if not schema is Dictionary:
		return schema
	var out := {}
	for key: String in schema:
		if key != "include":
			out[key] = expand(schema[key])
	for name: String in schema.get("include", []):
		var shared: Dictionary = expand(_definitions[name] if _definitions.has(name) else definitions()[name])
		if not out.has("properties"):
			out.properties = {}
		out.properties.merge(shared.properties)
	return out


## Calls `report` with (path, message) for each mistake, and `visit` with (path, value, schema) for
## each value that has x- keys.
static func check(value: Variant, schema: Dictionary, path: String, report: Callable, visit: Callable) -> void:
	if schema.has("$ref"):
		schema = definitions()[schema["$ref"].get_file()]
	if schema.has("anyOf"):
		for option: Dictionary in schema.anyOf:
			if option.has("$ref"):
				option = definitions()[option["$ref"].get_file()]
			if _fits(value, option):
				check(value, option, path, report, visit)
				return
		report.call(path, "this should be %s" % " or ".join(schema.anyOf.map(_describe)))
		return
	if not _fits(value, schema):
		report.call(path, "this should be %s" % _describe(schema))
		return
	if schema.has("enum") and not value in schema.enum:
		report.call(path, "'%s' is not one of: %s%s" % [value, ", ".join(schema.enum), suggest(str(value), schema.enum)])
	if schema.has("minimum") and value < schema.minimum:
		report.call(path, "this should be at least %s" % schema.minimum)
	for key: String in schema:
		if key.begins_with("x-"):
			visit.call(path, value, schema)
			break
	if value is Array and schema.has("items"):
		for i in value.size():
			check(value[i], schema.items, "%s/%d" % [path, i], report, visit)
	elif value is Dictionary:
		var known: Dictionary = schema.get("properties", {})
		for key: String in schema.get("required", []):
			if not value.has(key):
				report.call(path, "'%s' is missing" % key)
		for key: String in value:
			var here := "%s/%s" % [path, key]
			if known.has(key):
				check(value[key], known[key], here, report, visit)
				continue
			var other: Variant = schema.get("additionalProperties", false)
			if other is Dictionary:
				check(value[key], other, here, report, visit)
			elif not other:
				report.call(here, "'%s' is not a setting here%s" % [key, suggest(key, known.keys())])


## " Did you mean 'x'?" if one of `options` is close to `word`.
static func suggest(word: String, options: Array) -> String:
	var best := ""
	var fewest := maxi(word.length() / 3, 1) + 1
	for option: Variant in options:
		var changes := _distance(word.to_lower(), str(option).to_lower())
		if changes < fewest:
			fewest = changes
			best = str(option)
	return ". Did you mean '%s'?" % best if best != "" else ""


## How many letters must be added, dropped or changed to turn one word into the other.
static func _distance(a: String, b: String) -> int:
	var row := range(b.length() + 1)
	for i in a.length():
		var corner: int = row[0]
		row[0] = i + 1
		for j in b.length():
			var changed: int = corner + int(a[i] != b[j])
			corner = row[j + 1]
			row[j + 1] = mini(changed, mini(row[j], row[j + 1]) + 1)
	return row[-1]


static func _fits(value: Variant, schema: Dictionary) -> bool:
	if schema.has("anyOf"):
		return schema.anyOf.any(func(option: Dictionary) -> bool: return _fits(value, option))
	if schema.has("$ref"):
		return _fits(value, definitions()[schema["$ref"].get_file()])
	match schema.get("type", ""):
		"string": return value is String
		"integer": return value is int
		"number": return value is int or value is float
		"boolean": return value is bool
		"array": return value is Array
		"object": return value is Dictionary
	return true


static func _describe(schema: Dictionary) -> String:
	if schema.has("$ref"):
		schema = definitions()[schema["$ref"].get_file()]
	if schema.has("anyOf"):
		return " or ".join(schema.anyOf.map(_describe))
	return { string = "text in quotes", integer = "a whole number", number = "a number", boolean = "true or false",
			array = "a list", object = "a table" }.get(schema.get("type", ""), "something else")


static func _read(path: String) -> Dictionary:
	var reader := preload("toml_reader.gd").new()
	var data := reader.parse(FileAccess.get_file_as_string(path))
	if reader.error != "":
		push_error("%s:%d %s" % [path, reader.error_line, reader.error])
	return data
