@tool
extends "../segment_rules.gd"


func needs(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var final: Dictionary = content.get_named("rhythm", str(segment.rhythm), from).get("final", {})
	return [final.clue] if final.has("clue") else []


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("rhythm", str(segment.rhythm), from)
	if path == "":
		return
	var data: Dictionary = content.data(path)
	var stages: Array = data.get("stage", [])
	for i in stages.size():
		var beats := 0
		var before := "."
		for j: int in stages[i].get("bars", []).size():
			var at := "/stage/%d/bars/%d" % [i, j]
			for place in str(stages[i].bars[j]).replace(" ", ""):
				if not place in "ldur*-.":
					report.call(path, at, "a bar can only have l, d, u, r, *, -, . and spaces, not '%s'" % place)
				elif place == "-" and before == ".":
					report.call(path, at, "'-' holds what came before it, but there is a rest before this one")
				beats += int(place in "ldur*")
				before = place
		if beats == 0:
			report.call(path, "/stage/%d" % i, "this stage has nothing to press")
	var pieces: Array = data.get("final", {}).get("pieces", [])
	var different := {}
	for piece: Variant in pieces:
		different[piece] = true
	if pieces.size() != 4:
		report.call(path, "/final/pieces", "the last part needs four pieces, one for each button, not %d" % pieces.size())
	elif different.size() < 4:
		report.call(path, "/final/pieces", "two pieces are the same, so their order cannot be told")
