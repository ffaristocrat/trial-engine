extends "../../trial/people_question.gd"
## Everyone votes on who did it. The player's choice decides; the others follow.

const PER_VOTE := 0.14


func choose(who: String) -> void:
	if _over:
		return
	var to: Variant = config.get("answers", {}).get(who)
	if to is Dictionary:
		to = to.outcome if ctx.is_open(to) else null
	if to == null:
		to = config.get("otherwise")
	if to == null:
		mistake(ctx.content.term("not_that"))
		return
	_over = true
	for button: Button in _body.find_children("*", "Button", true, false):
		button.disabled = true
	_prompt.text = ""
	if court != null:
		court.speak(who, "default", "push_in")
	for i in people().size():
		await get_tree().create_timer(PER_VOTE, false).timeout
		sounds.effect("pick")
		_prompt.text += "I "
	_prompt.text = "%s: %s" % [ctx.content.term("chosen"), ctx.content.get_named("character", who).get("name", who)]
	_stamp_guilty()
	sounds.effect("win")
	_over = false
	finish(to, 1.2)


## A GUILTY stamp across the screen. It slams down, or is simply there for less movement.
func _stamp_guilty() -> void:
	if not Look.graphics:
		return
	var mark := Control.new()
	mark.name = "Guilty"
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.fill(mark))
	var words: String = ctx.content.term("guilty").to_upper()
	mark.draw.connect(func() -> void: Look.stamp(mark, mark.size * Vector2(0.5, 0.6), words, Look.health, 92))
	if not Options.now.calm and Look.response > 0:
		mark.pivot_offset = get_viewport_rect().size * Vector2(0.5, 0.6)
		mark.scale = Vector2.ONE * 1.7
		mark.modulate.a = 0.0
		var slam := mark.create_tween().set_parallel()
		slam.tween_property(mark, "scale", Vector2.ONE, Look.response).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		slam.tween_property(mark, "modulate:a", 1.0, Look.response * 0.5)
