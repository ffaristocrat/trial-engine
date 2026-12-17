@tool
extends "../segment_rules.gd"


func ways(segment: Dictionary, _content: RefCounted, _from: String) -> Array:
	return segment.get("options", []).filter(func(option: Dictionary) -> bool: return option.has("outcome")).map(func(option: Dictionary) -> Dictionary:
		var way := { label = option.get("text", ""), outcome = option.get("outcome", "") }
		if option.has("when"):
			way.when = option.when
		return way)
