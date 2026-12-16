extends Control
## The player's handbook: a map, the clues found, the people met, and gifts.

signal closed
signal travel(room: String)

const Look := preload("look.gd")
const Markup := preload("../stage/markup.gd")
const Portraits := preload("../stage/portraits.gd")

const PAGES := ["map", "clues", "people", "gifts"]

var page := ""

var _content: RefCounted
var _runner: RefCounted
var _segment: Control
var _tabs := HBoxContainer.new()
var _list := Look.column(8)
var _detail := Look.column(12)


func setup(content: RefCounted, runner: RefCounted, segment: Control) -> void:
	_content = content
	_runner = runner
	_segment = segment


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Look.fill(self)
	add_child(Look.backdrop(Color(0.05, 0.055, 0.09, 0.96)))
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
		halves.add_child(scroll)
	show_page(_tabs.get_child(0).get_meta("page"))


func show_page(title: String) -> void:
	page = title
	for tab in _tabs.get_children():
		tab.modulate = Look.ACCENT if tab.get_meta("page", "") == title else Color.WHITE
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


func _show_map() -> void:
	var floors := {}
	for name: String in _segment._rooms:
		var room: Dictionary = _content.get_named("room", name, _segment.ctx.from)
		floors.get_or_add(room.get("floor", ""), []).append([name, room.get("name", name.capitalize())])
	var open: Array = _segment.open_rooms()
	for floor_name: String in floors:
		if floor_name != "":
			_list.add_child(Look.label(floor_name, 18, Look.ACCENT))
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


func _show_clues() -> void:
	for clue: String in _runner.state.belongings("clues"):
		var data := clue_now(clue)
		_list.add_child(Look.button(data.get("name", clue), func() -> void:
			_show_detail(data.get("name", clue), [data.get("text", "")], _picture(data))))


## A clue as it stands now: the last of its versions whose condition holds.
func clue_now(clue: String) -> Dictionary:
	var data: Dictionary = _content.get_named("clue", clue).duplicate()
	for version: Dictionary in data.get("versions", []):
		if _runner.state.holds(version.when, _runner.graph()):
			data.merge(version, true)
	return data


func _show_people() -> void:
	var portraits := Portraits.new(_content)
	for name: String in _runner.state.data.met:
		if name == _runner.state.player():
			continue
		var data: Dictionary = _content.get_named("character", name)
		var status: String = _runner.state.data.status.get(name, "")
		_list.add_child(Look.button(data.get("name", name), func() -> void:
			var lines := [data.get("title", "")]
			for entry: Dictionary in data.get("profile", []):
				if not entry.has("when") or _runner.state.holds(entry.when, _runner.graph()):
					lines.append(entry.text)
			_show_detail(data.get("name", name), lines, portraits.picture(name, "default", status))))


func _show_gifts() -> void:
	var gifts: Dictionary = _runner.state.belongings("gifts")
	_detail.add_child(Look.label("%s: %d" % [_content.term("coins"), _runner.state.belongings("coins").get("amount", 0)], 20, Look.ACCENT))
	for gift: String in gifts:
		var data: Dictionary = _content.get_named("gift", gift)
		_list.add_child(Look.button("%s  x%d" % [data.get("name", gift), gifts[gift]], func() -> void:
			_show_detail(data.get("name", gift), [data.get("text", "")], _picture(data))))


func _show_detail(title: String, lines: Array, picture: Texture2D) -> void:
	_clear(_detail)
	_detail.add_child(Look.label(title, 28, Look.ACCENT))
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
