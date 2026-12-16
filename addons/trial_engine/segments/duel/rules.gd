@tool
extends "../segment_rules.gd"


func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var final: Dictionary = content.get_named("duel", str(segment.duel), from).get("final", {})
	return answer_ways(final.get("answers", {}))


func needs(segment: Dictionary, content: RefCounted, from: String) -> Array:
	return content.get_named("duel", str(segment.duel), from).get("ammo", [])


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("duel", str(segment.duel), from)
	for clue: String in content.data(path).get("final", {}).get("answers", {}):
		if not clue in content.data(path).get("ammo", []):
			report.call(path, "/final/answers/" + clue, "'%s' is not in this duel's ammo" % clue)
