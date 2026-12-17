@tool
extends RefCounted
## Reads and writes gettext files (.po and .pot), the format translators' tools use.

## { context, text, translation, fuzzy, comments, notes, places, line }
var entries: Array[Dictionary] = []
## Entries whose text has left the story, kept in case it comes back.
var old: Array[Dictionary] = []
var language := ""
## { line, message }
var errors: Array[Dictionary] = []


static func key(context: String, text: String) -> String:
	return context + "\u0004" + text


func read(source: String) -> void:
	var now := _blank()
	var part := ""
	var number := 0
	for raw in source.split("\n"):
		number += 1
		var line := raw.strip_edges()
		var is_old := line.begins_with("#~")
		if is_old:
			line = line.trim_prefix("#~").strip_edges()
		if line == "":
			now = _keep(now)
			part = ""
			continue
		# Anything after a translation belongs to the next entry.
		if part == "translation" and (line.begins_with("#") or line.begins_with("msgctxt") or line.begins_with("msgid")):
			now = _keep(now)
			part = ""
		now.old = now.old or is_old
		if line.begins_with("#"):
			match line.substr(0, 2):
				"#,":
					now.fuzzy = line.contains("fuzzy")
				"#.", "#:", "#|":
					pass  # written again from the story each time
				_:
					now.comments.append(line.substr(1).strip_edges())
			continue
		for word: Array in [["msgctxt", "context"], ["msgid", "text"], ["msgstr", "translation"]]:
			if line.begins_with(word[0] + " "):
				part = word[1]
				if part == "translation" or now.line == 0:
					now.line = number
				line = line.trim_prefix(word[0]).strip_edges()
				break
		if part == "" or line.length() < 2 or not line.begins_with("\"") or not line.ends_with("\""):
			errors.append({ line = number, message = "this line is not part of a translation file" })
			continue
		now[part] += line.substr(1, line.length() - 2).c_unescape()
	_keep(now)


func write() -> String:
	var out := "msgid \"\"\nmsgstr \"\"\n\"Language: %s\\n\"\n\"MIME-Version: 1.0\\n\"\n\"Content-Type: text/plain; charset=UTF-8\\n\"\n\"Content-Transfer-Encoding: 8bit\\n\"\n" % language
	for entry in entries:
		out += "\n" + _write(entry, "")
	for entry in old:
		out += "\n" + _write(entry, "#~ ")
	return out


func by_key() -> Dictionary:
	var out := {}
	for entry in old + entries:
		out[key(entry.context, entry.text)] = entry
	return out


func _blank() -> Dictionary:
	return { context = "", text = "", translation = "", fuzzy = false, comments = [], notes = [], places = [], line = 0, old = false }


func _keep(entry: Dictionary) -> Dictionary:
	if entry.line == 0:
		return entry  # nothing yet, or only comments
	if entry.text == "":
		for line: String in entry.translation.split("\n"):
			if line.begins_with("Language:"):
				language = line.trim_prefix("Language:").strip_edges()
	elif entry.old:
		old.append(entry)
	else:
		entries.append(entry)
	return _blank()


func _write(entry: Dictionary, before: String) -> String:
	var out := ""
	for comment: String in entry.comments:
		out += "# %s\n" % comment
	for note: String in entry.notes:
		out += "#. %s\n" % note
	for place: String in entry.places:
		out += "#: %s\n" % place
	if entry.fuzzy:
		out += "#, fuzzy\n"
	if entry.context != "":
		out += before + "msgctxt %s\n" % _quote(entry.context)
	out += before + "msgid %s\n" % _quote(entry.text)
	out += before + "msgstr %s\n" % _quote(entry.translation)
	return out


static func _quote(text: String) -> String:
	return "\"%s\"" % text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t")
