@tool
extends "../segment_rules.gd"


func check(segment: Dictionary, at: String, _content: RefCounted, from: String, report: Callable) -> void:
	var count: int = segment.get("answers", {}).size() + segment.get("decoys", []).size()
	if count < 2 or count > 4:
		report.call(from, at, "a drive needs two to four answers and decoys together, not %d" % count)
