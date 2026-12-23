@tool
extends "../segment_rules.gd"


const Markup := preload("../../stage/markup.gd")


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("team_debate", str(segment.team_debate), from)
	var data: Dictionary = content.data(path)
	# Those always on the player's side, and those who are only while a condition holds.
	var always := []
	var sometimes := []
	for member: Variant in data.get("ours", []):
		if member is String:
			always.append(member)
		elif member is Dictionary:
			sometimes.append(str(member.get("who", "")))
	for i: int in data.get("clash", []).size():
		var clash: Dictionary = data.clash[i]
		var speakers := clash.keys().filter(func(key: String) -> bool: return content.names("character").has(key))
		if speakers.size() != 1:
			report.call(path, "/clash/%d" % i, "a clash needs one speaker from the other side")
		elif speakers[0] in always:
			report.call(path, "/clash/%d/%s" % [i, speakers[0]], "'%s' is in 'ours', so cannot speak for the other side" % speakers[0])
		for who: String in clash.get("answer", {}):
			if not who in always + sometimes:
				report.call(path, "/clash/%d/answer/%s" % [i, who], "'%s' is not in 'ours'" % who)
			var spans: Array = Markup.parse(clash.answer[who], content.styles().get("style", {})).spans
			if not spans.any(func(span: Dictionary) -> bool: return span.has("target")):
				report.call(path, "/clash/%d/answer/%s" % [i, who], "mark the words that show what this answer is about, as in [a]this[/a]; the player sees only those")
	for who: String in always + sometimes:
		if not content.get_named("character", who).has("seat"):
			report.call(path, "/ours", "'%s' has no seat in the courtroom, so nobody can choose them" % who)
