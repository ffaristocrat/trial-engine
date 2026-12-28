extends Control
## The player's handbook: a map, the clues found, the people met, and gifts.

signal closed
signal travel(room: String)

const Look := preload("look.gd")
const Controls := preload("controls.gd")
const Markup := preload("../stage/markup.gd")
const Portraits := preload("../stage/portraits.gd")

const PAGES := ["map", "clues", "people", "gifts"]
## How far a card too long for its panel moves for one press of a key, and in a second with the stick right over.
const SCROLL_STEP := 90.0
const SCROLL_SPEED := 700.0

var page := ""

var _content: RefCounted
var _runner: RefCounted
var _segment: Control
var _tabs := HBoxContainer.new()
var _list := Look.column(8)
var _detail := Look.column(12)
var _card: ScrollContainer
var _scrolled := 0.0


func setup(content: RefCounted, runner: RefCounted, segment: Control) -> void:
	_content = content
	_runner = runner
	_segment = segment


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Look.fill(self)
	add_child(Look.backdrop(Color(Look.back, 0.97)))
	Look.plate(self)
	var whole := Look.column(18)
	add_child(Look.fill(whole))
	whole.offset_left = 60
	whole.offset_right = -60
	whole.offset_top = 30
	whole.offset_bottom = -30
	whole.add_child(_tabs)
	for title: String in PAGES:
		if title == "map" and not _segment.has_method("open_rooms"):
			continue
		var tab := Look.button(_content.term(title), show_page.bind(title))
		tab.custom_minimum_size.x = 170
		tab.set_meta("page", title)
		_tabs.add_child(tab)
	var shut := Look.button(_content.term("close"), closed.emit)
	shut.custom_minimum_size.x = 120
	_tabs.add_child(shut)
	var halves := HBoxContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_theme_constant_override("separation", 40)
	whole.add_child(halves)
	for side: Control in [_list, _detail]:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.follow_focus = true
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(side)
		if side == _detail:
			_card = scroll
			var card := Look.panel()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.add_child(scroll)
			halves.add_child(card)
		else:
			halves.add_child(scroll)
	show_page(_tabs.get_child(0).get_meta("page"))


func show_page(title: String) -> void:
	page = title
	for tab in _tabs.get_children():
		Look.select_tab(tab, tab.get_meta("page", "") == title)
	_clear(_list)
	_clear(_detail)
	call("_show_" + title)
	if _list.get_child_count() == 0:
		_list.add_child(Look.label(_content.term("nothing_yet"), 20))
	if not Look.focus_first(_list):
		Look.focus_first(_tabs)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("trial_handbook") or event.is_action_pressed("trial_pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
	elif event is InputEventKey and _reading():
		# The keys that move along the list read to the end of a long card first.
		var way := int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true))
		if way != 0 and _scroll_card(way * SCROLL_STEP):
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var push := Controls.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y).y
	if push != 0.0:
		_scroll_card(push * SCROLL_SPEED * delta)


## Whether the list has the focus. On the tabs, the same keys only move the focus.
func _reading() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused != null and _list.is_ancestor_of(focused)


## Moves the open card's words, and says whether there were any more that way.
func _scroll_card(by: float) -> bool:
	var bar := _card.get_v_scroll_bar()
	# The bar holds whole pixels. What is left over from a slow push is kept, unless the mouse has moved the card since.
	if roundi(_scrolled) != _card.scroll_vertical:
		_scrolled = _card.scroll_vertical
	var place := clampf(_scrolled + by, 0.0, maxf(bar.max_value - bar.page, 0.0))
	if is_equal_approx(place, _scrolled):
		return false
	_scrolled = place
	_card.scroll_vertical = roundi(place)
	return true


func _show_map() -> void:
	var floors := {}
	for name: String in _segment._rooms:
		var room: Dictionary = _content.get_named("room", name, _segment.ctx.from)
		floors.get_or_add(room.get("floor", ""), []).append([name, room.get("name", name.capitalize())])
	var open: Array = _segment.open_rooms()
	for floor_name: String in floors:
		if floor_name != "":
			_list.add_child(Look.label(floor_name, 18, Look.accent))
		for entry: Array in floors[floor_name]:
			var here: bool = entry[0] == _segment.room_name
			var button := Look.button(entry[1] if not here else "%s  (%s)" % [entry[1], _content.term("you_are_here")], travel.emit.bind(entry[0]))
			# Rooms not seen yet have to be found on foot first.
			button.disabled = here or not entry[0] in open
			_list.add_child(button)
	var extra: Array = _segment.extra_action()
	if extra.size() > 0:
		_detail.add_child(Look.button(extra[0], func() -> void:
			closed.emit()
			extra[1].call()))


func _entry(text: String, preview: Callable) -> Button:
	var button := Look.button(text, preview)
	button.focus_entered.connect(preview)
	_list.add_child(button)
	return button


## Clue names are on paper labels. One not looked at yet is stamped new, until the handbook is next opened.
func _show_clues() -> void:
	var read: Dictionary = _runner.state.data.get_or_add("read", {})
	for clue: String in _runner.state.belongings("clues"):
		var data: Dictionary = _runner.state.clue_now(clue, _runner.graph())
		var entry := _entry(data.get("name", clue), func() -> void:
			read[clue] = true
			_show_detail(data.get("name", clue), [data.get("text", "")], _picture(data), true))
		Look.paper_button(entry)
		if not read.has(clue) and Look.graphics:
			Look.stamp_on(entry, _content.term("new").to_upper()).name = "New"


func _show_people() -> void:
	var portraits := Portraits.new(_content)
	for name: String in _runner.state.data.met:
		if name == _runner.state.player():
			continue
		var data: Dictionary = _content.get_named("character", name)
		var status: String = _runner.state.data.status.get(name, "")
		_entry(data.get("name", name), func() -> void:
			var lines := [data.get("title", "")]
			for entry: Dictionary in data.get("profile", []):
				if not entry.has("when") or _runner.state.holds(entry.when, _runner.graph()):
					lines.append(entry.text)
			# The dead and the missing are shown as they are in court: greyed, with a stamp over them.
			var face := portraits.marked(name, status) if status in ["dead", "unknown"] else portraits.picture(name, "default", status)
			_show_detail(data.get("name", name), lines, face))


func _show_gifts() -> void:
	var gifts: Dictionary = _runner.state.belongings("gifts")
	_detail.add_child(Look.label("%s: %d" % [_content.term("coins"), _runner.state.belongings("coins").get("amount", 0)], 20, Look.accent))
	for gift: String in gifts:
		var data: Dictionary = _content.get_named("gift", gift)
		_list.add_child(Look.button("%s  x%d" % [data.get("name", gift), gifts[gift]], func() -> void:
			_show_detail(data.get("name", gift), [data.get("text", "")], _picture(data))))


func _show_detail(title: String, lines: Array, picture: Texture2D, label := false) -> void:
	_clear(_detail)
	_card.scroll_vertical = 0
	var heading := Look.title(title, 30)
	if label:
		Look.paper_label(heading)
		heading.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_detail.add_child(heading)
	if picture != null:
		var frame := TextureRect.new()
		frame.texture = picture
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.custom_minimum_size.y = 260
		_detail.add_child(frame)
	for line: String in lines:
		if line != "":
			var words := Look.label(Markup.parse(line).text, 20)
			words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_detail.add_child(words)


func _picture(data: Dictionary) -> Texture2D:
	var path: String = _content.asset(data.get("image", ""))
	return load(path) if path != "" else null


func _clear(list: Control) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
