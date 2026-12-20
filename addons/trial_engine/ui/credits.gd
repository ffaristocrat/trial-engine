extends Control
## Who made the game, from credits.toml, and the licences that have to be shown.

signal closed

const Look := preload("look.gd")
const Markup := preload("../stage/markup.gd")

var _content: RefCounted
var _list := Look.column(6)
var _scroll := ScrollContainer.new()
var _buttons := HBoxContainer.new()


func setup(content: RefCounted) -> void:
	_content = content


func _ready() -> void:
	Look.fill(self)
	add_child(Look.backdrop())
	Look.plate(self)
	add_child(Look.fill(_scroll))
	_scroll.offset_left = 120
	_scroll.offset_right = -120
	_scroll.offset_top = 40
	_scroll.offset_bottom = -90
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 16)
	add_child(_buttons)
	_buttons.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_buttons.offset_top = -72
	_buttons.offset_bottom = -24
	_buttons.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_buttons.add_child(Look.button(_content.term("licences"), show_licences))
	_buttons.add_child(Look.button(_content.term("back"), closed.emit))
	_show_names()


func _show_names() -> void:
	_clear()
	_line(_content.game.get("title", ""), 40, Look.accent)
	for section: Dictionary in _content.credits():
		_line("", 12)
		if section.has("title"):
			_line(section.title, 20, Look.accent)
		for line: String in section.lines:
			_line(line, 22)
	_line("", 12)
	_line(_content.term("made_with"), 18, Look.dim)
	_buttons.get_child(0).grab_focus()


## The engine's, Godot's, and those of everything inside Godot. All of them ask to be shown.
func show_licences() -> void:
	_clear()
	_line("Trial Engine", 24, Look.accent)
	_line(_content.licence, 14)
	_line("Godot Engine", 24, Look.accent)
	_line(Engine.get_license_text(), 14)
	for part: Dictionary in Engine.get_copyright_info():
		if part.name == "Godot Engine":
			continue
		_line(part.name, 16, Look.accent)
		for piece: Dictionary in part.parts:
			_line("© %s\n%s" % ["\n© ".join(piece.copyright), piece.license], 13)
	var texts := Engine.get_license_info()
	for name: String in texts:
		_line(name, 16, Look.accent)
		_line(texts[name], 13)
	_buttons.get_child(1).grab_focus()


func _process(delta: float) -> void:
	# The keys and stick scroll, because the text has nothing to focus on.
	var push := Input.get_axis("ui_up", "ui_down")
	_scroll.scroll_vertical += roundi(push * 900.0 * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _line(text: String, size: int, color := Look.text_color) -> void:
	var label := Look.label(Markup.parse(text).text if size > 14 else text, size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(label)


func _clear() -> void:
	_scroll.scroll_vertical = 0
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
