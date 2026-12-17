extends "../../trial/question.gd"


func build(into: Control) -> void:
	list_buttons(into, config.options.filter(ctx.is_open).map(func(option: Dictionary) -> Array:
		# An option without an outcome is a wrong answer.
		return [Markup.parse(option.text).text, settle.bind(option.get("outcome"))]))
