@tool
extends "../segment_rules.gd"


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("reconstruct", str(segment.reconstruct), from)
	var data: Dictionary = content.data(path)
	var pages: Array = data.get("page", [])
	var pieces: Array = data.get("piece", {}).keys()
	var gaps := []
	for i in pages.size():
		for j: int in pages[i].get("panels", []).size():
			var panel: Dictionary = pages[i].panels[j]
			if not panel.has("gap"):
				continue
			gaps.append(panel.gap)
			if not panel.gap in pieces:
				report.call(path, "/page/%d/panels/%d" % [i, j], "there is no [piece.%s]" % panel.gap)
	if path != "" and gaps.is_empty():
		report.call(path, "", "no panel has a gap, so there is nothing to fill in")
