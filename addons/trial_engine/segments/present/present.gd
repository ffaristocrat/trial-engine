extends "../../trial/question.gd"
## Answers with one of the clues found so far.

var _detail := Look.column(14)


func build(into: Control) -> void:
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 30)
	into.add_child(halves)
	halves.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	halves.offset_left = 120
	halves.offset_right = -120
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	var list := Look.column(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	halves.add_child(scroll)
	var side := Look.panel()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(_detail)
	halves.add_child(side)
	for clue: String in ctx.state().belongings("clues"):
		var button := Look.button(ctx.content.get_named("clue", clue).get("name", clue), submit.bind(clue))
		button.set_meta("answer", clue)
		button.focus_entered.connect(_show_clue.bind(clue))
		button.mouse_entered.connect(_show_clue.bind(clue))
		list.add_child(button)


func _show_clue(clue: String) -> void:
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	var data: Dictionary = ctx.state().clue_now(clue, ctx.graph)
	_detail.add_child(Look.label(data.get("name", clue), 26, Look.ACCENT))
	var path: String = ctx.content.asset(data.get("image", ""))
	if path != "":
		var picture := TextureRect.new()
		picture.texture = load(path)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size.y = 200
		_detail.add_child(picture)
	var words := Look.label(Markup.parse(data.get("text", "")).text, 20)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(words)
