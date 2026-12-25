@tool
extends "../segment_rules.gd"

const Layouts := preload("layouts.gd")


func check(segment: Dictionary, _at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.find("reconstruct", str(segment.reconstruct), from)
	var data: Dictionary = content.data(path)
	var pages: Array = data.get("page", [])
	var pieces: Array = data.get("piece", {}).keys()
	var gaps := []
	for i in pages.size():
		var panels: Array = pages[i].get("panels", [])
		var at := "/page/%d" % i
		var outlines := Layouts.outlines(pages[i])
		if (pages[i].has("layout") or pages[i].has("shapes")) and outlines.size() != panels.size():
			report.call(path, at, "the page has %d panels and its layout has room for %d" % [panels.size(), outlines.size()])
		for said: Dictionary in pages[i].get("told", []):
			if int(said.get("upto", 0)) > panels.size():
				report.call(path, at + "/told", "a line is said over panel %d, and the page has %d" % [said.upto, panels.size()])
		for j: int in panels.size():
			var panel: Dictionary = panels[j]
			if not (panel.has("text") or panel.has("shows") or panel.has("image")):
				report.call(path, "%s/panels/%d" % [at, j], "a panel needs `text`, `shows` or an `image`")
			if not panel.has("gap"):
				continue
			gaps.append(panel.gap)
			if not panel.gap in pieces:
				report.call(path, "%s/panels/%d" % [at, j], "there is no [piece.%s]" % panel.gap)
	if path != "" and gaps.is_empty():
		report.call(path, "", "no panel has a gap, so there is nothing to fill in")
