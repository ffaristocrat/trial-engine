@tool
extends "../segment_rules.gd"


func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var data: Dictionary = content.get_named("rhythm", str(segment.rhythm), from)
	return answer_ways(data.final.get("answers", {})) if data.has("final") else [{ label = "", outcome = "won" }]


func needs(segment: Dictionary, content: RefCounted, from: String) -> Array:
	return content.get_named("rhythm", str(segment.rhythm), from).get("ammo", [])


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("rhythm", str(segment.rhythm), from)
	var data: Dictionary = content.data(path)
	for i: int in data.get("bars", []).size():
		for beat in str(data.bars[i]):
			if not beat in "xo. ":
				report.call(path, "/bars/%d" % i, "a bar can only have x, o, . and spaces, not '%s'" % beat)
				break
	for clue: String in data.get("final", {}).get("answers", {}):
		if not clue in data.get("ammo", []):
			report.call(path, "/final/answers/" + clue, "'%s' is not in this rhythm's ammo" % clue)
