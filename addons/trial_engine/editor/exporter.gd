@tool
extends EditorExportPlugin
## Puts the whole game's text into one packed file, so that an exported game starts quickly and keeps
## no spoilers in plain text. Stops nothing, but reports mistakes in the export log.

const Content := preload("../content/content.gd")
const Checks := preload("../content/checks.gd")


func _get_name() -> String:
	return "TrialEngine"


func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	var content := Content.new()
	content.open()
	var checks := Checks.new(content)
	checks.run()
	for problem: Dictionary in checks.errors():
		push_error("Story: " + Checks.describe(problem))
	add_file(Content.PACK, content.pack(), false)


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if path.get_extension() in ["toml", "po", "pot"]:
		skip()
