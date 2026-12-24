extends SceneTree
## Writes JSON Schema files for text editors such as VS Code, from the same definitions that the
## checks use. Run it again after adding a segment type:
##   godot --headless --path . -s addons/trial_engine/cli/write_schemas.gd

const Content := preload("../content/content.gd")
const Schema := preload("../content/schema.gd")

const FOLDER := "res://addons/trial_engine/schemas"
const KINDS := ["game", "graph", "scene", "world", "room", "character", "debate", "duel", "reconstruct", "team_debate", "rhythm", "clues", "gifts", "skills", "strings", "styles", "theme", "credits"]


func _initialize() -> void:
	var content := Content.new()
	content.open()
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var definitions := Schema.definitions().duplicate(true)
	definitions.line.properties.merge(Schema.expand(content.line_settings()))
	for kind: String in KINDS:
		var schema := Schema.format(kind).duplicate(true)
		if kind == "graph":
			schema.properties.segment.additionalProperties = { "anyOf": _segments(content) }
		schema["$schema"] = "http://json-schema.org/draft-04/schema#"
		schema.definitions = definitions
		var file := FileAccess.open("%s/%s.json" % [FOLDER, kind], FileAccess.WRITE)
		file.store_string(JSON.stringify(_plain(schema), "\t") + "\n")
	print("%d schemas written to %s" % [KINDS.size(), FOLDER])
	quit()


func _segments(content: Content) -> Array:
	var out := []
	var types := content.types.keys()
	types.sort()
	for type: String in types:
		var schema := Schema.segment(type, content.types[type].definition)
		schema.description = content.types[type].definition.get("about", "")
		out.append(schema)
	return out


## Leaves out the engine's own keys.
func _plain(value: Variant) -> Variant:
	if value is Array:
		return value.map(_plain)
	if not value is Dictionary:
		return value
	var out := {}
	for key: String in value:
		if not key.begins_with("x-"):
			out[key] = _plain(value[key])
	return out
