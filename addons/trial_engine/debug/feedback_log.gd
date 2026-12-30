extends RefCounted
## Where feedback goes: one line of JSON for each note, beside the screenshots that the lines name.

const FILE := "feedback.jsonl"

var folder := ""


func _init(content: RefCounted) -> void:
	folder = "user://feedback/%s" % str(content.game.get("game", "game")).validate_filename()


## Writes the picture, then the note that names it. `about` is whatever else is known of the moment.
func add(category: String, words: String, picture: Image, about := {}) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		return error
	var name := ""
	if picture != null:
		name = _free_name(str(about.get("segment", "")))
		error = picture.save_png(folder.path_join(name))
		if error != OK:
			return error
	var path := folder.path_join(FILE)
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.seek_end()
	var note := { time = Time.get_datetime_string_from_system(false, true), category = category, feedback = words, screenshot = name }
	file.store_line(JSON.stringify(note.merged(about), "", false))
	return file.get_error()


## Every note so far, oldest first.
func read() -> Array:
	var out := []
	for line in FileAccess.get_file_as_string(folder.path_join(FILE)).split("\n", false):
		var note: Variant = JSON.parse_string(line)
		if note is Dictionary:
			out.append(note)
	return out


func _free_name(segment: String) -> String:
	var stem := Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-")
	if segment != "":
		stem += "_" + segment.validate_filename()
	var name := stem + ".png"
	var number := 2
	while FileAccess.file_exists(folder.path_join(name)):
		name = "%s_%d.png" % [stem, number]
		number += 1
	return name
