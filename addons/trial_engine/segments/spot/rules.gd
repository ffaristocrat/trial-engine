@tool
extends "../segment_rules.gd"


func check(segment: Dictionary, at: String, content: RefCounted, from: String, report: Callable) -> void:
	var path: String = content.asset(str(segment.get("picture", "")), from)
	if path == "" or not path.ends_with(".tscn"):
		return
	var names := []
	var state: SceneState = (load(path) as PackedScene).get_state()
	for i in state.get_node_count():
		names.append(str(state.get_node_name(i)))
	for place: String in segment.get("answers", {}):
		if not place in names:
			report.call(from, "%s/answers/%s" % [at, place], "the picture has nothing called '%s'" % place)
