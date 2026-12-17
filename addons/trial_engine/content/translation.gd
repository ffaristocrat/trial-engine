@tool
extends RefCounted
## Collects every text the player can see, keeps translators' files up to date, and puts a translation
## in place of the originals. The schemas say which settings are shown to the player, so a new segment
## type is covered as soon as it has one.
##
## Files are translations/<language>.po in the game folder. The same words said by two people are two
## entries, because many languages would not say them the same way.

const PoFile := preload("po_file.gd")
const Schema := preload("schema.gd")
const Markup := preload("../stage/markup.gd")

const FOLDER := "translations"
const STRINGS := ""  # stands in for a path, for the on-screen terms
const CLOSE := 0.6  # how alike a changed line must be to offer its old translation


## Every text, as { context, text, uses, notes }. A use is { file, keys, is_key }.
static func collect(content: RefCounted) -> Array[Dictionary]:
	var found := {}
	var paths: Array = content.files.keys()
	paths.sort()
	for path: String in paths:
		var file: Dictionary = content.files[path]
		if file.kind == "strings":
			continue
		var visit := _visit.bind(content, path, found)
		Schema.check(file.data, Schema.format(file.kind), "", _ignore, visit)
		if file.kind == "graph":
			for id: String in file.data.get("segment", {}):
				var segment: Variant = file.data.segment[id]
				var type: String = content.segment_type(segment) if segment is Dictionary else ""
				if type != "":
					Schema.check(segment, Schema.segment(type, content.types[type].definition), "/segment/" + id, _ignore, visit)
	for term: String in content.strings:
		_add(found, "screen:" + term, content.strings[term], { file = STRINGS, keys = [term], is_key = false }, "")
	var out: Array[Dictionary] = []
	out.assign(found.values())
	return out


## Languages that have a file: { language: path }.
static func files(content: RefCounted) -> Dictionary:
	var out := {}
	var folder: String = content.root.path_join(FOLDER)
	if DirAccess.dir_exists_absolute(folder):
		for name in DirAccess.get_files_at(folder):
			if name.get_extension() == "po":
				out[name.get_basename()] = folder.path_join(name)
	return out


static func read(path: String) -> PoFile:
	var po := PoFile.new()
	po.read(FileAccess.get_file_as_string(path))
	return po


## What changes for one language, as [file, keys, new text, is_key]. Anything without a finished
## translation stays as it was.
static func changes(content: RefCounted, po: PoFile) -> Array:
	var known := {}
	for entry in po.entries:
		if entry.translation != "" and not entry.fuzzy:
			known[PoFile.key(entry.context, entry.text)] = entry.translation
	var out := []
	for text in collect(content):
		var translated: Variant = known.get(PoFile.key(text.context, text.text))
		if translated != null:
			for use: Dictionary in text.uses:
				out.append([use.file, use.keys, translated, use.is_key])
	return out


static func apply(content: RefCounted, list: Array) -> void:
	for change: Array in list:
		var at: Variant = content.strings if change[0] == STRINGS else content.data(change[0])
		var keys: Array = change[1]
		for i in keys.size() - 1:
			at = at[keys[i]]
		if change[3]:
			_rename(at, keys[-1], change[2])
		else:
			at[keys[-1]] = change[2]


## Brings a language's file up to date with the story, and creates it if there is none. Gives
## { total, done, unsure, old }.
static func update(content: RefCounted, language: String) -> Dictionary:
	var folder: String = content.root.path_join(FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(language + ".po")
	var before := read(path) if FileAccess.file_exists(path) else PoFile.new()
	var known := before.by_key()
	var after := PoFile.new()
	after.language = language
	var new_ones: Array[Dictionary] = []
	for text in collect(content):
		var entry := _entry(content, text)
		var key := PoFile.key(text.context, text.text)
		if known.has(key):
			for part: String in ["translation", "fuzzy", "comments"]:
				entry[part] = known[key][part]
			known.erase(key)
		else:
			new_ones.append(entry)
		after.entries.append(entry)
	# A line that was only reworded starts from its old translation, marked for checking.
	for entry in new_ones:
		var best := CLOSE
		for old: Dictionary in known.values():
			if old.translation != "" and old.context == entry.context and old.text.similarity(entry.text) > best:
				best = old.text.similarity(entry.text)
				entry.translation = old.translation
				entry.comments = old.comments
				entry.fuzzy = true
	for old: Dictionary in known.values():
		if old.translation != "":
			after.old.append(old)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(after.write())
	return count(after)


## The file a translator starts from: every text, with nothing filled in.
static func write_template(content: RefCounted) -> int:
	var folder: String = content.root.path_join(FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var po := PoFile.new()
	for text in collect(content):
		po.entries.append(_entry(content, text))
	var file := FileAccess.open(folder.path_join("template.pot"), FileAccess.WRITE)
	file.store_string(po.write())
	return po.entries.size()


static func count(po: PoFile) -> Dictionary:
	var unsure := po.entries.filter(func(entry: Dictionary) -> bool: return entry.fuzzy).size()
	var empty := po.entries.filter(func(entry: Dictionary) -> bool: return entry.translation == "").size()
	return { total = po.entries.size(), done = po.entries.size() - unsure - empty, unsure = unsure, old = po.old.size() }


## What is wrong with a translation, or "". Marks and places for names must survive it.
static func mistake(entry: Dictionary, styles: Dictionary) -> String:
	var to := Markup.parse(entry.translation, styles)
	if to.errors.size() > 0:
		return to.errors[0]
	var marks := _targets(Markup.parse(entry.text, styles))
	if marks != _targets(to):
		return "the original marks %s, but the translation marks %s" % [_list(marks), _list(_targets(to))]
	if entry.context.begins_with("screen:"):
		for part: String in ["%s", "%d"]:
			if entry.text.count(part) != entry.translation.count(part):
				return "the translation must keep %s" % part
		for found in RegEx.create_from_string("\\{[a-z_]+\\}").search_all(entry.text):
			if not entry.translation.contains(found.get_string()):
				return "the translation must keep %s" % found.get_string()
	return ""


static func _targets(parsed: Dictionary) -> Array:
	var out := []
	for span: Dictionary in parsed.spans:
		if span.has("target") and not span.target in out:
			out.append(span.target)
	out.sort()
	return out


static func _list(marks: Array) -> String:
	return ", ".join(marks.map(func(mark: String) -> String: return "[%s]" % mark)) if marks.size() > 0 else "nothing"


static func _entry(content: RefCounted, text: Dictionary) -> Dictionary:
	var places := []
	for use: Dictionary in text.uses:
		if use.file != STRINGS:
			places.append("%s:%d" % [use.file.trim_prefix(content.root + "/"), content.line_of(use.file, "/" + "/".join(use.keys.map(str)))])
	return { context = text.context, text = text.text, translation = "", fuzzy = false, comments = [], notes = text.notes, places = places }


static func _visit(at: String, value: Variant, rule: Dictionary, content: RefCounted, path: String, found: Dictionary) -> void:
	var keys := []
	var here: Variant = content.data(path)
	for part in at.trim_prefix("/").split("/"):
		var key: Variant = part.to_int() if here is Array else part
		if here is Dictionary and not here.has(key):
			return  # a name with a slash in it
		keys.append(key)
		here = here[key]
	var speaker := ""
	for i in range(keys.size() - 1, -1, -1):
		if keys[i] is String and content.find("character", keys[i], path) != "":
			speaker = keys[i]
			break
	if rule.has("x-text"):
		_add(found, speaker, value, { file = path, keys = keys, is_key = false }, _note(content, speaker, path))
	if rule.has("x-key-text"):
		for key: String in value:
			_add(found, "answer", key, { file = path, keys = keys + [key], is_key = true }, "An answer the player has to give.")


static func _note(content: RefCounted, speaker: String, path: String) -> String:
	return "Said by %s" % content.get_named("character", speaker, path).get("name", speaker) if speaker != "" else ""


static func _add(found: Dictionary, context: String, text: String, use: Dictionary, note: String) -> void:
	if text.strip_edges() == "":
		return
	var key := PoFile.key(context, text)
	if not found.has(key):
		found[key] = { context = context, text = text, uses = [], notes = [note] if note != "" else [] }
	found[key].uses.append(use)


static func _ignore(_at: String, _message: String) -> void:
	pass


## Changes a key but keeps its place, because the order of answers can matter.
static func _rename(table: Dictionary, from: String, to: String) -> void:
	if not table.has(from):
		return
	var copy := table.duplicate()
	table.clear()
	for key: String in copy:
		table[to if key == from else key] = copy[key]
