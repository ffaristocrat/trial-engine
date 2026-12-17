extends RefCounted
## Saved games, and the small file that belongs to the player rather than to one save.
## Files hold plain values only, so a save from a stranger cannot run anything.

const Options := preload("../ui/options.gd")
const Controls := preload("../ui/controls.gd")

const VERSION := 1
const MARK := "TRIALSAV"  # the first bytes of every save
const AUTO := "auto"
const SLOTS := ["1", "2", "3"]

var folder := ""


func _init(content: RefCounted) -> void:
	folder = "user://saves/%s" % str(content.game.get("game", "game")).validate_filename()


func write(slot: String, snapshot: Dictionary, label: String) -> Error:
	DirAccess.make_dir_recursive_absolute(folder)
	# Write to the side first, so that a crash cannot leave half a save.
	var file := FileAccess.open(_path(slot) + ".new", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(MARK.to_ascii_buffer())
	file.store_var({ version = VERSION, label = label, time = Time.get_datetime_string_from_system(false, true),
			frames = snapshot.frames, state = snapshot.state }.merged(snapshot))
	file.close()
	return DirAccess.rename_absolute(_path(slot) + ".new", _path(slot))


## { label, time, frames, state }, or {} if there is no usable save.
func read(slot: String) -> Dictionary:
	var file := FileAccess.open(_path(slot), FileAccess.READ)
	if file == null or file.get_buffer(MARK.length()) != MARK.to_ascii_buffer():
		return {}
	var save: Variant = file.get_var()
	if not save is Dictionary or save.get("version") != VERSION or not save.get("frames") is Array or not save.get("state") is Dictionary:
		return {}
	return save


func has_any() -> bool:
	return not read(AUTO).is_empty()


func endings() -> Array:
	return _player_file().get_value("player", "endings", [])


func add_ending(name: String) -> void:
	var file := _player_file()
	var found: Array = file.get_value("player", "endings", [])
	if not name in found:
		found.append(name)
		file.set_value("player", "endings", found)
		DirAccess.make_dir_recursive_absolute(folder)
		file.save(folder + "/player.cfg")


## The difficulty new games start with: whatever was chosen last.
func difficulty() -> String:
	return _player_file().get_value("player", "difficulty", "normal")


func set_difficulty(name: String) -> void:
	var file := _player_file()
	file.set_value("player", "difficulty", name)
	DirAccess.make_dir_recursive_absolute(folder)
	file.save(folder + "/player.cfg")


## Puts the player's own choices into effect.
func load_options() -> void:
	var file := _player_file()
	Options.reset()
	for name: String in Options.DEFAULTS:
		var value: Variant = file.get_value("options", name, Options.DEFAULTS[name])
		if typeof(value) == typeof(Options.DEFAULTS[name]):
			Options.now[name] = value.duplicate(true) if value is Dictionary else value
	Options.sound_delay = file.get_value("player", "sound_delay", 0.0)
	Options.set_volumes()
	Options.set_window()
	Controls.use(Options.now.keys)


func save_options() -> void:
	var file := _player_file()
	for name: String in Options.DEFAULTS:
		file.set_value("options", name, Options.now[name])
	file.set_value("player", "sound_delay", Options.sound_delay)
	DirAccess.make_dir_recursive_absolute(folder)
	file.save(folder + "/player.cfg")


func _player_file() -> ConfigFile:
	var file := ConfigFile.new()
	file.load(folder + "/player.cfg")
	return file


func _path(slot: String) -> String:
	return "%s/%s.save" % [folder, slot]
