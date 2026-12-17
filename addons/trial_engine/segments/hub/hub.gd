extends "../../trial/question.gd"
## Picks the next topic. Each can be picked once.

signal picked(index: int)


func prompt() -> String:
	return ctx.content.term("choose_topic")


func build(into: Control) -> void:
	list_buttons(into, ctx.open_picks().map(func(open: Dictionary) -> Array:
		return [topic_name(open.route, ctx), func() -> void:
			if not _over:
				_over = true
				picked.emit(open.index)]))


## A topic's own text, or the question it leads to, or that segment's name.
static func topic_name(route: Dictionary, ctx: SegmentContext) -> String:
	if route.has("text"):
		return Markup.parse(route.text).text
	var segment: Dictionary = ctx.content.data(ctx.graph).segment[route.to]
	var main: Variant = segment[ctx.content.segment_type(segment)]
	return Markup.parse(main).text if main is String and main.contains(" ") else route.to.capitalize()
