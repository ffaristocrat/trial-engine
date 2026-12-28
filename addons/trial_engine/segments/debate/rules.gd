@tool
extends "../segment_rules.gd"

const Markup := preload("../../stage/markup.gd")
const TARGETS := ["weak", "support", "absorb", "bonus"]


## Every shot that does something: { label, outcome, clue, lie }. `clue` is what the player must have to
## make it. A shot with a phrase taken from the debate itself has none. Ammo that the player does not have
## is left out of the debate, so the rest of the ammo is not needed.
func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var statements: Array = content.get_named("debate", str(segment.debate), from).get("statement", [])
	var taken := []
	for statement: Dictionary in statements:
		taken.append_array(statement.get("absorb", {}).values())
	var out := []
	for statement: Dictionary in statements:
		for kind: String in ["weak", "support"]:
			for answers: Variant in statement.get(kind, {}).values():
				for shot: Dictionary in _shots(answers, kind):
					var with: String = shot.get("lie", shot.label.get_slice(" with ", 1))
					if not with in taken:
						shot.clue = with
					out.append(shot)
	return out


func _shots(answers: Dictionary, kind: String) -> Array:
	var out := []
	for clue: String in answers:
		if clue == "lie" and answers.lie is Dictionary:
			for lie: String in answers.lie:
				out.append({ label = "lie with " + lie, outcome = str(answers.lie[lie]), lie = lie })
		else:
			out.append({ label = "%s with %s" % ["contradict" if kind == "weak" else "support", clue], outcome = str(answers[clue]) })
	return out


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("debate", str(segment.debate), from)
	if path == "":
		return
	var data: Dictionary = content.data(path)
	var lies: Dictionary = data.get("lies", {})
	var ammo: Array = data.get("ammo", []).duplicate()
	for statement: Dictionary in data.get("statement", []):
		ammo.append_array(statement.get("absorb", {}).values())
	for lie: String in lies:
		if not lie in ammo:
			report.call(path, "/lies/" + lie, "[lies] has a text for '%s', which is not in this debate's ammo" % lie)
	if outcomes(segment, content, from).is_empty():
		report.call(path, "", "this debate can never be won: no statement has an answer")
	var occupied := {}
	for i: int in data.get("statement", []).size():
		if data.get("crossfire") == true:
			var row: Dictionary = data.statement[i]
			var lane: int = row.lane if row.get("lane") is int else 1
			var at := "/statement/%d" % i
			if lane == 1:
				occupied.clear()
			if (i == 0 and lane != 1) or lane > 3 or occupied.has(lane) or row.has("noise"):
				report.call(path, at, "Crossfire needs a speaker in lane 1 followed by distinct speakers in lanes 2 or 3")
			for name: String in content.names("character"):
				if row.has(name):
					if name in occupied.values():
						report.call(path, at, "a witness cannot speak in two panels in one round")
					occupied[lane] = name
			if row.get("loud") == true and (lane == 1 or TARGETS.any(func(key: String) -> bool: return row.has(key))):
				report.call(path, at, "a loud interruption needs an unmarked line in lane 2 or 3")
		_check_statement(data.statement[i], path, "/statement/%d" % i, content, ammo, lies, report)


func _check_statement(statement: Dictionary, path: String, at: String, content: RefCounted, ammo: Array, lies: Dictionary, report: Callable) -> void:
	var speakers := statement.keys().filter(func(key: String) -> bool: return content.names("character").has(key))
	if speakers.size() > 1 or speakers.size() == int(statement.has("noise")):
		report.call(path, at, "a statement needs one speaker, or 'noise'")
		return
	var spoken: Variant = statement.get(speakers[0] if speakers.size() > 0 else "noise")
	var marks := []
	for span: Dictionary in Markup.parse(str(spoken.values()[0] if spoken is Dictionary else spoken), content.styles().get("style", {})).spans:
		if span.has("target"):
			marks.append(span.target)
	var used := []
	for kind: String in TARGETS:
		for target: String in statement.get(kind, {}):
			used.append(target)
			if not target in marks:
				report.call(path, "%s/%s/%s" % [at, kind, target], "target '%s' is not marked in the text%s" % [target, "; what is marked: [%s]" % "], [".join(marks) if marks.size() > 0 else ""])
		if not kind in ["weak", "support"]:
			continue
		for target: String in statement.get(kind, {}):
			for shot: Dictionary in _shots(statement[kind][target], kind):
				var clue: String = shot.get("lie", shot.label.get_slice(" with ", 1))
				if not clue in ammo:
					report.call(path, "%s/%s/%s" % [at, kind, target], "'%s' is not in this debate's ammo" % clue)
				elif shot.has("lie") and not lies.has(clue):
					report.call(path, "%s/%s/%s" % [at, kind, target], "[lies] has no text for '%s'" % clue)
	for mark: String in marks:
		if not mark in used:
			report.call(path, at, "[%s] is marked in the text, but nothing says what it reacts to" % mark)
