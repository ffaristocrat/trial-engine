@tool
extends "../segment_rules.gd"


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("team_debate", str(segment.team_debate), from)
	var data: Dictionary = content.data(path)
	for i: int in data.get("clash", []).size():
		var clash: Dictionary = data.clash[i]
		var speakers := clash.keys().filter(func(key: String) -> bool: return content.names("character").has(key))
		if speakers.size() != 1:
			report.call(path, "/clash/%d" % i, "a clash needs one speaker from the other side")
		for who: String in clash.get("answer", {}):
			if not who in data.get("ours", []):
				report.call(path, "/clash/%d/answer/%s" % [i, who], "'%s' is not in 'ours'" % who)
	for who: String in data.get("ours", []):
		if not content.get_named("character", who).has("seat"):
			report.call(path, "/ours", "'%s' has no seat in the courtroom, so nobody can choose them" % who)
