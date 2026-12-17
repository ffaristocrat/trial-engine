extends "../../trial/trial_segment.gd"
## The closing comic: pages of panels, some with a gap to fill from a tray of pieces. A page is checked
## as a whole. Once every page is right, the whole story is told from the start.

const PANEL_TIME := 3.2

var page := 0
var held := ""  # the piece picked up
## Panel index -> piece, for the page being filled in.
var placed := {}

var _data := {}
var _telling := false
var _skip := false
var _panels := HFlowContainer.new()
var _tray := HFlowContainer.new()
var _check: Button


func start() -> void:
	_data = ctx.find("reconstruct", config.reconstruct)
	var dim := Look.backdrop(Color(0.05, 0.05, 0.09, 0.9))
	add_child(dim)
	var whole := Look.column(14)
	add_child(Look.fill(whole))
	whole.offset_left = 50
	whole.offset_right = -50
	whole.offset_top = 56
	whole.offset_bottom = -24
	_panels.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for flow: HFlowContainer in [_panels, _tray]:
		flow.alignment = FlowContainer.ALIGNMENT_CENTER
		flow.add_theme_constant_override("h_separation", 14)
		flow.add_theme_constant_override("v_separation", 12)
		whole.add_child(flow)
	_check = Look.button(ctx.content.term("check_page"), check_page)
	_check.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	whole.add_child(_check)
	move_child(gauges, -1)
	_show_page()


func hint() -> String:
	return _data.get("hint", "")


func panels() -> Array:
	return _data.page[page].panels


## Panels of this page that need a piece.
func gaps() -> Array:
	return range(panels().size()).filter(func(index: int) -> bool: return panels()[index].has("gap"))


func pick_up(piece: String) -> void:
	held = "" if held == piece else piece
	sounds.effect("pick")
	_show_page()


## Puts the held piece in a panel, or takes back what is there.
func put(index: int) -> void:
	if _over or _telling:
		return
	if held != "":
		for other: int in placed.keys():
			if placed[other] == held:
				placed.erase(other)
		placed[index] = held
		held = ""
	else:
		held = placed.get(index, "")
		placed.erase(index)
	sounds.effect("pick")
	_show_page()


func check_page() -> void:
	if _over or _telling or placed.size() < gaps().size():
		return
	var wrong := gaps().filter(func(index: int) -> bool: return placed[index] != panels()[index].gap)
	if wrong.size() > 0:
		for index: int in wrong:
			placed.erase(index)
		_show_page()
		mistake(ctx.content.term("wrong_piece"))
		return
	sounds.effect("win")
	if page + 1 < _data.page.size():
		page += 1
		placed = {}
		_show_page()
	else:
		_tell()


## Shows the finished story, panel by panel.
func _tell() -> void:
	_telling = true
	_tray.visible = false
	_check.visible = false
	for i: int in _data.page.size():
		page = i
		_clear(_panels)
		for panel: Dictionary in panels():
			_panels.add_child(_make_panel(panel, panel.get("gap", ""), true, Callable()))
			_skip = false
			var left := PANEL_TIME
			while left > 0.0 and not _skip:
				left -= get_process_delta_time()
				await get_tree().process_frame
	finish("done", 0.4)


func _input(event: InputEvent) -> void:
	if _telling and Look.is_advance(event):
		get_viewport().set_input_as_handled()
		_skip = true


func _show_page() -> void:
	_clear(_panels)
	_clear(_tray)
	for i in panels().size():
		var panel: Dictionary = panels()[i]
		_panels.add_child(_make_panel(panel, placed.get(i, ""), false, put.bind(i) if panel.has("gap") else Callable()))
	for piece: String in _data.piece:
		if piece in placed.values():
			continue
		var button := Look.button(_data.piece[piece].name, pick_up.bind(piece))
		button.custom_minimum_size = Vector2(170, 44)
		button.set_meta("piece", piece)
		button.modulate = Look.accent if piece == held else Color.WHITE
		_tray.add_child(button)
	_check.disabled = placed.size() < gaps().size()
	if held != "":
		Look.focus_first(_panels)
	elif not _check.disabled:
		_check.grab_focus()
	else:
		Look.focus_first(_tray)


func _make_panel(panel: Dictionary, piece: String, told: bool, pressed: Callable) -> Control:
	var frame: Control
	if pressed.is_valid():
		frame = Look.button("", pressed)
	else:
		frame = Look.panel(Color(0.14, 0.15, 0.22), 0)
	var count: int = panels().size()
	frame.custom_minimum_size = Vector2(360 if count <= 3 else 280, 300 if count <= 3 else 190)
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(Look.fill(inside))
	var path: String = ctx.content.asset(panel.get("image", ""))
	if path != "":
		var picture := TextureRect.new()
		picture.texture = load(path)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.clip_contents = true
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inside.add_child(Look.fill(picture))
		if panel.has("gap") and not told:
			# Only a shadow of what happened, or the picture would answer the question.
			picture.modulate = Color(0.05, 0.05, 0.07)
	if panel.has("gap"):
		var slot := Look.label("[ %s ]" % (_data.piece[piece].name if piece != "" else "?"), 22, Look.accent)
		slot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inside.add_child(slot)
		slot.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		slot.offset_top = 26
		var icon: String = ctx.content.asset(_data.piece[piece].get("image", "")) if piece != "" else ""
		if icon != "":
			var drawn := TextureRect.new()
			drawn.texture = load(icon)
			drawn.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			drawn.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			drawn.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inside.add_child(Look.fill(drawn))
	var words: String = panel.text if told or not panel.has("gap") else panel.get("hint", "")
	var caption := Look.label(Markup.parse(words).text, 17)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Look.outline(caption, 6)
	if path != "":
		# A strip behind the words, which a busy picture would hide.
		var strip := StyleBoxFlat.new()
		strip.bg_color = Look.panel_color
		strip.set_content_margin_all(10)
		caption.add_theme_stylebox_override("normal", strip)
	inside.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return frame


func _clear(list: Control) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
