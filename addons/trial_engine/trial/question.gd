extends "trial_segment.gd"
## What the questions share: a prompt, something to pick, and what a right or wrong answer does.

var _prompt := Look.label("", 30)
var _body := Control.new()


func start() -> void:
	if court != null:
		court.look(ctx.player(), "wide")
	var back := Look.panel(Look.panel_color, 16)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	back.offset_left = 180
	back.offset_right = -180
	back.offset_top = 56
	_prompt.text = Markup.parse(prompt()).text
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back.add_child(_prompt)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.fill(_body))
	_body.offset_top = 150
	_body.offset_bottom = -30
	build(_body)
	Look.focus_first.call_deferred(_body)


func prompt() -> String:
	var main: Variant = config[ctx.content.segment_type(config)]
	return main if main is String else ""


## For subclasses: what there is to pick from.
func build(_into: Control) -> void:
	pass


## Gives an answer. One that is not listed is a mistake, unless `otherwise` has a place for it.
func submit(answer: String) -> void:
	if _over:
		return
	var to: Variant = config.get("answers", {}).get(answer)
	if to is Dictionary:
		to = to.outcome if ctx.is_open(to) else null
	if to == null:
		to = config.get("otherwise")
	settle(to)


## Finishes with an outcome, or counts a mistake if there is none.
func settle(outcome: Variant) -> void:
	if _over:
		return
	if outcome == null:
		mistake(ctx.content.term("not_that"))
		return
	sounds.effect("win")
	finish(outcome, 0.5)


## A column of buttons down the middle: [[text, callable], ...]
func list_buttons(into: Control, entries: Array) -> void:
	var list := Look.column(10)
	for entry: Array in entries:
		var button := Look.button(entry[0], entry[1])
		button.custom_minimum_size.x = 480
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	into.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.anchor_left = 0.5
	scroll.anchor_right = 0.5
	scroll.offset_left = -250
	scroll.offset_right = 250
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
