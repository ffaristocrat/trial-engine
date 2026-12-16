@tool
extends "../segment_rules.gd"


func ways(segment: Dictionary, _content: RefCounted, _from: String) -> Array:
	return segment.get("options", []).map(func(option: Dictionary) -> Dictionary:
		var way := { label = option.get("text", ""), outcome = option.get("outcome", "") }
		if option.has("when"):
			way.when = option.when
		return way)
