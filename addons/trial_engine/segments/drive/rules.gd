@tool
extends "../segment_rules.gd"


func check(segment: Dictionary, at: String, _content: RefCounted, from: String, report: Callable) -> void:
	var count: int = segment.get("answers", {}).size() + segment.get("decoys", []).size()
	if count < 2 or count > 4:
		report.call(from, at, "a drive needs two to four answers and decoys together, not %d" % count)
	var checkpoints: Array = segment.get("checkpoints", [])
	if checkpoints.size() > 4:
		report.call(from, at, "a drive supports up to four checkpoints before the final question")
	for item in checkpoints:
		if item is not Dictionary or item.get("decoys") is not Array:
			continue # Structural errors are reported by the schema.
		var options: Array = [item.get("correct")] + item.decoys
		if options.size() < 2 or options.size() > 4:
			report.call(from, at, "a checkpoint needs one to three decoys")
		for option in options:
			if options.count(option) > 1:
				report.call(from, at, "checkpoint choices must be distinct")
				break
