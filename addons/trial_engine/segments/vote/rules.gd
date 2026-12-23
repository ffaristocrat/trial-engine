@tool
extends "../../trial/people_rules.gd"


func check(segment: Dictionary, at: String, content: RefCounted, from: String, report: Callable) -> void:
	super(segment, at, content, from, report)
	if segment.get("answers", {}).is_empty() and not segment.has("otherwise"):
		report.call(from, at, "a vote needs 'answers', or 'otherwise' for a vote that any answer settles")
