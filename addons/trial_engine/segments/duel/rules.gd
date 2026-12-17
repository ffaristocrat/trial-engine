@tool
extends "../segment_rules.gd"


const Markup := preload("../../stage/markup.gd")


func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var final: Dictionary = content.get_named("duel", str(segment.duel), from).get("final", {})
	return answer_ways(final.get("answers", {}))


func needs(segment: Dictionary, content: RefCounted, from: String) -> Array:
	return content.get_named("duel", str(segment.duel), from).get("ammo", [])


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("duel", str(segment.duel), from)
	var spans: Array = Markup.parse(str(content.data(path).get("final", {}).get("text", "")), content.styles().get("style", {})).spans
	if path != "" and not spans.any(func(span: Dictionary) -> bool: return span.has("target")):
		report.call(path, "/final/text", "the last phrase needs a part to hit, as in [a]this[/a]")
	for clue: String in content.data(path).get("final", {}).get("answers", {}):
		if not clue in content.data(path).get("ammo", []):
			report.call(path, "/final/answers/" + clue, "'%s' is not in this duel's ammo" % clue)
