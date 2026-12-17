@tool
extends "../segments/segment_rules.gd"
## In a trial, people are chosen by looking at their seat, so an answer needs to have one.


func check(segment: Dictionary, at: String, content: RefCounted, from: String, report: Callable) -> void:
	if not content.data(from).has("trial") or not content.data(from).has("room"):
		return
	for who: String in segment.get("answers", {}):
		var person: Dictionary = content.get_named("character", who)
		if not person.is_empty() and not person.has("seat"):
			report.call(from, "%s/answers/%s" % [at, who], "'%s' has no seat in the courtroom, so nobody can choose them" % who)
