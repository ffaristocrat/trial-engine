@tool
extends "../segment_rules.gd"


const Markup := preload("../../stage/markup.gd")


func ways(segment: Dictionary, content: RefCounted, from: String) -> Array:
	var data: Dictionary = content.get_named("duel", str(segment.duel), from)
	if not data.has("final"):
		return [{ label = "", outcome = "won" }]  # won by cutting down every phrase
	# Ammo that the player does not have is left out of the duel, so only an answer is needed.
	var out := answer_ways(data.final.get("answers", {}))
	for way: Dictionary in out:
		way.clue = way.label
	return out


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("duel", str(segment.duel), from)
	var spans: Array = Markup.parse(str(content.data(path).get("final", {}).get("text", "")), content.styles().get("style", {})).spans
	if path == "" or not content.data(path).has("final"):
		return
	if not spans.any(func(span: Dictionary) -> bool: return span.has("target")):
		report.call(path, "/final/text", "the last phrase needs a part to hit, as in [a]this[/a]")
	for clue: String in content.data(path).get("final", {}).get("answers", {}):
		if not clue in content.data(path).get("ammo", []):
			report.call(path, "/final/answers/" + clue, "'%s' is not in this duel's ammo" % clue)
