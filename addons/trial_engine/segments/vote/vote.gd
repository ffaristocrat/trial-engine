extends "../../trial/people_question.gd"
## Everyone votes on who did it. The player's choice decides; the others follow.

const PER_VOTE := 0.14


## Only the living can be accused.
func people() -> Array:
	return super().filter(func(who: String) -> bool: return ctx.state().is_alive(who))


func choose(who: String) -> void:
	if _over:
		return
	var to: Variant = config.answers.get(who)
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
	sounds.effect("win")
	_over = false
	finish(to, 1.2)
