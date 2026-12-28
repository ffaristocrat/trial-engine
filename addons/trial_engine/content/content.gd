@tool
extends RefCounted
## Everything a game's text files say. Reads the folder that holds the game file, works out what each
## file is, and finds things by name. An exported game reads one packed file instead.

const Reader := preload("toml_reader.gd")
const Rules := preload("../segments/segment_rules.gd")
const Translating := preload("translation.gd")

const ENGINE := "res://addons/trial_engine"
const PACK := "res://trial_engine.pack"
const SETTING := "trial_engine/game_file"

## A key that says what kind of file this is. A trial also names a room and a room also names a scene, so order matters.
const KIND_KEYS := { game = "game", campaign = "graph", chapter = "graph", trial = "graph", world = "world",
		graph = "graph", room = "room", debate = "debate", duel = "duel", reconstruct = "reconstruct",
		team_debate = "team_debate", rhythm = "rhythm", character = "character", scene = "scene" }
## Files that hold a list of named things are known by their own name.
const LISTS := ["clues", "gifts", "skills", "strings", "styles", "theme", "credits"]

var root := ""  # the game folder
var game := {}
var files := {}  # path -> { kind, name, data, lines }
var types := {}  # segment type -> { definition, folder, rules }
var strings := {}
var default_strings := {}  # before game overrides and translations
var trial_settings := {}  # what every trial segment shares
var licence := ""  # the engine's own, for the credits
## The language in use, or "" for the one the game is written in.
var language := ""
## Mistakes that stopped a file from being read: { file, line, column, message }
var problems: Array[Dictionary] = []
## While this is a dictionary, the path of every file that is read from is noted in it. The route bot uses
## it to learn which files a segment looks at.
var used: Variant = null

var _first_name := ""  # what the original language calls itself, once translated
var _by_name := {}  # kind -> name -> [paths]
var _lists := {}  # list -> name -> its data
var _translations := {}  # in an exported game: language -> { name, changes }


static func game_file() -> String:
	return ProjectSettings.get_setting(SETTING, "res://game/game.toml")


## Reads a game. `edits` maps a file's path to text to use instead of what is on disk.
func open(path := "", edits := {}) -> void:
	if path == "":
		path = game_file()
	if not FileAccess.file_exists(path) and FileAccess.file_exists(PACK):
		_unpack()
		return
	root = path.get_base_dir()
	_read_types(ENGINE + "/segments", {})
	strings = _read_engine_file(ENGINE + "/ui/strings.toml")
	trial_settings = _read_engine_file(ENGINE + "/trial/settings.toml").get("settings", {})
	licence = FileAccess.get_file_as_string(ENGINE + "/LICENSE")
	if not FileAccess.file_exists(path):
		_problem(path, 0, 0, "the game file does not exist")
		return
	_read_folder(root, edits)
	_read_types(root.path_join("segments"), edits)
	_index()
	if not files.has(path) or files[path].kind != "game":
		if problems.is_empty():
			_problem(path, 1, 1, "the game file needs a 'game' setting with the game's name")


## The path of the thing called `name`, looking first beside the file that refers to it, then in each
## folder above. "" if there is none. `kind` is "graph", "scene", "debate" and so on.
func find(kind: String, name: String, from: String) -> String:
	var found := candidates(kind, name, from)
	return found[0] if found.size() > 0 else ""


## Every equally near match, so that a tie can be reported.
func candidates(kind: String, name: String, from: String) -> Array:
	var all: Array = _by_name.get(kind, {}).get(name, [])
	var folder := from.get_base_dir()
	while all.size() > 1:
		var near := all.filter(func(path: String) -> bool: return path.begins_with(folder + "/"))
		if near.size() > 0 or folder == root or folder.length() <= root.length():
			return near if near.size() > 0 else all
		folder = folder.get_base_dir()
	return all


func data(path: String) -> Dictionary:
	if used != null and files.has(path):
		used[path] = true
	return files[path].data if files.has(path) else {}


## The data of something found by name, or {}.
func get_named(kind: String, name: String, from := "") -> Dictionary:
	if kind + "s" in LISTS:
		return _lists.get(kind + "s", {}).get(name, {})
	return data(find(kind, name, from if from != "" else root + "/game.toml"))


## All names of a kind: "clue", "gift", "skill", "character", "scene" and so on.
func names(kind: String) -> Array:
	if kind + "s" in LISTS:
		return _lists.get(kind + "s", {}).keys()
	if kind == "segment_type":
		return types.keys()
	return _by_name.get(kind, {}).keys()


func styles() -> Dictionary:
	return _lists.get("styles", {})


## The game's look: colours, fonts and title screen. See formats/theme.toml.
func theme() -> Dictionary:
	return _lists.get("theme", {})


func credits() -> Array:
	return _lists.get("credits", {}).get("section", [])


## Every language the game can be played in, the original first: { language: its own name }. The original
## is "" unless the game file names it.
func languages() -> Dictionary:
	var out := { game.get("language", ""): strings.get("language_name", "") if language == "" else _first_name }
	for code: String in _translations:
		out[code] = _translations[code].name
	if _translations.is_empty() and root != "":
		for code: String in Translating.files(self):
			out[code] = _name_of(Translating.read(Translating.files(self)[code]), code)
	return out


## Puts every text into another language. What has no translation stays in the original. A content that
## has been translated cannot go back, so open the game again for that.
func translate(to: String) -> bool:
	if to == "" or to == game.get("language", "") or language != "":
		return false
	_first_name = strings.get("language_name", "")
	if _translations.has(to):
		Translating.apply(self, _translations[to].changes)
	elif Translating.files(self).has(to):
		Translating.apply(self, Translating.changes(self, Translating.read(Translating.files(self)[to])))
	else:
		return false
	language = to
	return true


static func _name_of(po: RefCounted, code: String) -> String:
	for entry: Dictionary in po.entries:
		if entry.context == "screen:language_name" and entry.translation != "":
			return entry.translation
	return code


## An on-screen term.
func term(name: String) -> String:
	return strings.get(name, name.capitalize())


## The type of a segment, or "" if it has none or several.
func segment_type(segment: Dictionary) -> String:
	var found := segment.keys().filter(func(key: String) -> bool: return types.has(key))
	return found[0] if found.size() == 1 else ""


func rules(type: String) -> Rules:
	return types[type].rules


func line_of(path: String, key: String) -> int:
	var lines: Dictionary = files[path].lines if files.has(path) else {}
	while key != "" and not lines.has(key):
		key = key.get_base_dir() if key.count("/") > 1 else ""
	return lines.get(key, 1)


## A file named in the data, given from the game folder or from beside the file that names it. While a
## translation is in use, sign.fr.png is used instead of sign.png, if there is one.
func asset(name: String, from := "") -> String:
	for folder: String in [from.get_base_dir(), root]:
		var path := folder.path_join(name).simplify_path()
		if language != "" and name != "" and folder != "":
			var own := "%s.%s.%s" % [path.get_basename(), language, path.get_extension()]
			if ResourceLoader.exists(own):
				return own
		if name != "" and folder != "" and ResourceLoader.exists(path):
			return path
	return ""


## Everything an exported game needs, as one block of bytes.
func pack() -> PackedByteArray:
	var kept := {}
	for path: String in files:
		kept[path] = { kind = files[path].kind, name = files[path].name, data = files[path].data }
	var kinds := {}
	for type: String in types:
		kinds[type] = { definition = types[type].definition, folder = types[type].folder }
	var translations := {}
	var found := Translating.files(self)
	for code: String in found:
		var po: RefCounted = Translating.read(found[code])
		translations[code] = { name = _name_of(po, code), changes = Translating.changes(self, po) }
	return var_to_bytes({ root = root, files = kept, types = kinds, translations = translations, licence = licence,
			strings = _read_engine_file(ENGINE + "/ui/strings.toml"), trial_settings = trial_settings }) \
			.compress(FileAccess.COMPRESSION_GZIP)


static func read_pack(bytes: PackedByteArray) -> Dictionary:
	return bytes_to_var(bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP))


func _unpack() -> void:
	var packed: Dictionary = read_pack(FileAccess.get_file_as_bytes(PACK))
	root = packed.root
	files = packed.files
	strings = packed.strings
	trial_settings = packed.trial_settings
	licence = packed.licence
	_translations = packed.translations
	for type: String in packed.types:
		_add_type(type, packed.types[type].definition, packed.types[type].folder)
	_index()


func _read_folder(folder: String, edits: Dictionary) -> void:
	for name in DirAccess.get_directories_at(folder):
		# segments/ holds new segment types, which are read separately.
		if not (folder == root and name == "segments") and not name.begins_with("."):
			_read_folder(folder.path_join(name), edits)
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() != "toml" or name.begins_with("."):
			continue
		var path := folder.path_join(name)
		var read := _read(path, edits)
		if read.is_empty():
			continue
		var kind := ""
		var title := name.get_basename()
		for key: String in KIND_KEYS:
			if read.data.get(key) is String:
				kind = KIND_KEYS[key]
				# Campaigns and trials are known by their file's name, everything else by the name inside.
				if not key in ["campaign", "trial", "game"]:
					title = read.data[key]
				break
		if kind == "" and title in LISTS:
			kind = title
		if kind == "":
			_problem(path, 1, 1, "this file does not say what it is; its first setting should be one of: %s" % ", ".join(KIND_KEYS.keys()))
			continue
		files[path] = { kind = kind, name = title, data = read.data, lines = read.lines }


func _read(path: String, edits: Dictionary) -> Dictionary:
	var reader := Reader.new()
	var parsed := reader.parse(edits[path] if edits.has(path) else FileAccess.get_file_as_string(path))
	if reader.error != "":
		_problem(path, reader.error_line, reader.error_column, reader.error)
		return {}
	return { data = parsed, lines = reader.lines }


func _read_engine_file(path: String) -> Dictionary:
	var read := _read(path, {})
	return read.data if not read.is_empty() else {}


## Settings that the game's own kind of scene adds to a line of dialogue, as name -> schema. They are the
## [line] table of its segment.toml, and its scene script acts on them in `_command`.
func line_settings() -> Dictionary:
	return types.get("scene", {}).get("definition", {}).get("line", {})


func _read_types(folder: String, edits: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name in DirAccess.get_directories_at(folder):
		var path := folder.path_join(name).path_join("segment.toml")
		if not FileAccess.file_exists(path):
			continue
		var read := _read(path, edits)
		if not read.is_empty():
			_add_type(read.data.get("segment_type", name), read.data, folder.path_join(name))


func _add_type(type: String, definition: Dictionary, folder: String) -> void:
	var script := folder.path_join("rules.gd")
	var maker: GDScript = load(script) if ResourceLoader.exists(script) else Rules
	types[type] = { definition = definition, folder = folder, rules = maker.new(type, definition) }


func _index() -> void:
	default_strings = strings.duplicate()
	for path: String in files:
		var file: Dictionary = files[path]
		if file.kind == "game":
			game = file.data
		elif file.kind == "strings":
			strings.merge(file.data, true)
		elif file.kind in LISTS:
			_lists[file.kind] = file.data
		else:
			if not _by_name.has(file.kind):
				_by_name[file.kind] = {}
			_by_name[file.kind].get_or_add(file.name, []).append(path)


func _problem(file: String, line: int, column: int, message: String) -> void:
	problems.append({ file = file, line = line, column = column, message = message })
