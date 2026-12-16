extends Segment
## Takes the place of any segment type that is not built yet: says what would happen here, and lets you
## pick how it ends.

signal picked(index: int)

const Look := preload("../ui/look.gd")
const Markup := preload("../stage/markup.gd")

var _finds: Array[CheckBox] = []


func begin(config: Dictionary, ctx: SegmentContext) -> void:
	var content := ctx.content
	var type: String = content.segment_type(config)
	var rules: RefCounted = content.rules(type)
	add_child(Look.backdrop(Color(0.1, 0.09, 0.15)))
	var list := Look.column(8)
	list.add_child(Look.label(type.capitalize(), 34, Look.ACCENT))
	list.add_child(Look.label(rules.definition.get("about", ""), 18, Color(0.75, 0.75, 0.85)))
	if config[type] is String:
		var about := Look.label(Markup.parse(config[type]).text, 24)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(about)

	var finds: Dictionary = rules.finds(config)
	if finds.always.size() > 0:
		list.add_child(Look.label("Finds: " + ", ".join(finds.always.map(_name.bind(content))), 18))
	for clue: String in finds.maybe:
		var box := CheckBox.new()
		box.text = "Also finds: " + _name(clue, content)
		box.set_meta("clue", clue)
		_finds.append(box)
		list.add_child(box)

	for open: Dictionary in ctx.open_picks():
		list.add_child(Look.button(_topic(open.route, content, ctx.graph), picked.emit.bind(open.index)))
	if ctx.open_picks().is_empty():
		for way: Dictionary in rules.ways(config, content, ctx.graph):
			var text: String = way.outcome
			if way.label != "":
				text = "%s  →  %s" % [way.label, way.outcome]
			var button := Look.button(text, _finish.bind(way.outcome, finds.always, ctx))
			button.disabled = (way.has("when") and not ctx.holds(way.when)) or (way.has("clue") and not ctx.has_item(way.clue))
			list.add_child(button)
		if rules.definition.get("can_fail", false):
			list.add_child(Look.button("Lose", _finish.bind("failed", [], ctx)))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Look.fill(scroll)
	scroll.offset_left = 120
	scroll.offset_right = -120
	scroll.offset_top = 60
	scroll.offset_bottom = -40
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	add_child(scroll)
	Look.focus_first(list)


func _finish(outcome: String, always: Array, ctx: SegmentContext) -> void:
	ctx.apply({ give = always + _finds.filter(func(box: CheckBox) -> bool: return box.button_pressed)
			.map(func(box: CheckBox) -> String: return box.get_meta("clue")) })
	finished.emit(outcome, {})


func _name(clue: String, content: RefCounted) -> String:
	return content.get_named("clue", clue).get("name", clue)


func _topic(route: Dictionary, content: RefCounted, graph: String) -> String:
	if route.has("text"):
		return Markup.parse(route.text).text
	var segment: Dictionary = content.data(graph).segment[route.to]
	var main: Variant = segment[content.segment_type(segment)]
	return Markup.parse(main).text if main is String and main.contains(" ") else route.to.capitalize()
