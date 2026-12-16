extends CanvasLayer
## What both tests share on screen: control hints, the tuning panel, and the way back to the menu.

const Tuning := preload("tuning.gd")
const Controls := preload("controls.gd")
const REPEAT_DELAY := 0.35
const REPEAT_EVERY := 0.06

var section: String
var mouse_hint: String
var pad_hint: String
var using_pad := false

var _panel: PanelContainer
var _scroll: ScrollContainer
var _rows: Array[Dictionary] = []
var _selected := 0
var _hint := Label.new()
var _held := ""
var _held_for := 0.0
var _unsaved_for := 0.0


func _init(for_section: String, mouse: String, pad: String) -> void:
	section = for_section
	mouse_hint = mouse
	pad_hint = pad
	layer = 10


func _ready() -> void:
	Controls.setup()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)
	_build_panel()
	_refresh()
	_show_hint()
	_capture_mouse(true)


func _exit_tree() -> void:
	Tuning.save()
	_capture_mouse(false)


func is_open() -> bool:
	return _panel.visible


func _input(event: InputEvent) -> void:
	var pad := using_pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		pad = true
	elif event is InputEventMouse or event is InputEventKey:
		pad = false
	if pad != using_pad:
		using_pad = pad
		_show_hint()
	if event.is_action_pressed("tuning"):
		_panel.visible = not _panel.visible
		_capture_mouse(not _panel.visible)
		Tuning.save()
		_show_hint()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu"):
		get_tree().change_scene_to_file.call_deferred("res://feel_tests/menu.tscn")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("fullscreen"):
		var window := get_window()
		window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	elif event is InputEventMouseButton and event.pressed and not _panel.visible \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# A browser frees the mouse by itself, so a click takes it back.
		_capture_mouse(true)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if Tuning.dirty:
		_unsaved_for += delta
		if _unsaved_for > 0.5:
			_unsaved_for = 0.0
			Tuning.save()
	if not _panel.visible:
		return
	for action: String in ["tune_up", "tune_down", "tune_less", "tune_more", "tune_reset"]:
		if Input.is_action_just_pressed(action):
			_held = action
			_held_for = 0.0
			_tune(action)
	if _held != "" and Input.is_action_pressed(_held) and _held != "tune_reset":
		_held_for += delta
		while _held_for > REPEAT_DELAY:
			_held_for -= REPEAT_EVERY
			_tune(_held)
	else:
		_held = ""


func _tune(action: String) -> void:
	var row := _rows[_selected]
	var slider: HSlider = row.slider
	match action:
		"tune_up":
			_selected = posmod(_selected - 1, _rows.size())
		"tune_down":
			_selected = posmod(_selected + 1, _rows.size())
		"tune_less":
			slider.value -= slider.step
		"tune_more":
			slider.value += slider.step
		"tune_reset":
			slider.value = row.default
	_refresh()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	_panel.offset_left = -560
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.06, 0.09, 0.86)
	back.set_content_margin_all(10)
	back.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", back)
	add_child(_panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 1)
	_scroll.add_child(list)
	for def: Array in Tuning.DEFS[section]:
		var line := HBoxContainer.new()
		var label := Label.new()
		label.text = def[1]
		label.custom_minimum_size.x = 270
		label.add_theme_font_size_override("font_size", 14)
		var slider := HSlider.new()
		slider.min_value = def[3]
		slider.max_value = def[4]
		slider.step = def[5]
		slider.value = Tuning.value(section + "/" + def[0])
		slider.focus_mode = Control.FOCUS_NONE
		slider.scrollable = false
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var number := Label.new()
		number.custom_minimum_size.x = 130
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.add_theme_font_size_override("font_size", 14)
		line.add_child(label)
		line.add_child(slider)
		line.add_child(number)
		list.add_child(line)
		var index := _rows.size()
		_rows.append({ line = line, label = label, slider = slider, number = number, default = def[2], names = def[6] if def.size() > 6 else [] })
		slider.value_changed.connect(func(to: float) -> void:
			Tuning.change(section + "/" + def[0], to)
			_selected = index
			_refresh())


## Yellow marks the selected row. A dot marks a number that differs from its default.
func _refresh() -> void:
	for i in _rows.size():
		var row := _rows[i]
		var slider: HSlider = row.slider
		var changed := not is_equal_approx(slider.value, row.default)
		row.number.text = ("• " if changed else "") + (String.num(slider.value, 3) if row.names.is_empty() else row.names[int(slider.value)])
		row.label.modulate = Color.YELLOW if i == _selected else Color.WHITE
		row.number.modulate = row.label.modulate
	if _panel.visible:
		_scroll.ensure_control_visible(_rows[_selected].line)


func _show_hint() -> void:
	var tuning := "Back: tuning" if using_pad else "Tab: tuning"
	_hint.offset_right = -580 if _panel.visible else -12
	if _panel.visible:
		tuning = "D-pad: change numbers   Y: reset" if using_pad else "Sliders or arrows: change numbers   Backspace: reset"
	_hint.text = "%s   %s   %s" % [pad_hint if using_pad else mouse_hint, tuning, "Start: menu" if using_pad else "Esc: menu"]


func _capture_mouse(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
