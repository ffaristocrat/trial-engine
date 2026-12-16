extends "../../world/walk_segment.gd"
## An investigation: ends once every clue in `must_find` is found and the player is ready.

var _asked := false


func status_text() -> String:
	var wanted: Array = config.get("must_find", [])
	if wanted.is_empty():
		return ""
	return "%s: %d / %d" % [ctx.content.term("clues_found"), wanted.filter(ctx.has_item).size(), wanted.size()]


func progress() -> Dictionary:
	return { asked = _asked }


func _carry_on(inside: Dictionary) -> void:
	_asked = inside.get("asked", false)


## Everything that has to be found has been.
func is_complete() -> bool:
	return config.get("must_find", []).all(ctx.has_item)


## For the handbook: a way to finish for those who chose to keep looking.
func extra_action() -> Array:
	return [ctx.content.term("finish_searching"), finish.bind("done")] if is_complete() and not config.get("must_find", []).is_empty() else []


func after_use() -> void:
	if _asked or not is_complete() or config.get("must_find", []).is_empty():
		return
	_asked = true
	keep()
	# Optional clues may be left, so the player decides when to stop.
	ask(ctx.content.term("all_found"), [
		[ctx.content.term("finish_searching"), finish.bind("done")],
		[ctx.content.term("keep_looking"), func() -> void: pass],
	])
