extends Control
## The options: reading, help with playing, sound, picture, and what every button does.

signal closed
## The player chose another language. Only offered where `languages` was given.
signal language_chosen(to: String)

const Look := preload("look.gd")
const Options := preload("options.gd")
const Controls := preload("controls.gd")
const Calibrate := preload("calibrate.gd")
const Saves := preload("../state/saves.gd")

## Each tab's options: [name, choices]. Choices are [value, term] pairs, "switch" or "slider".
const PAGES := {
	reading = [["text_size", [[1.0, "normal"], [1.2, "large"], [1.4, "largest"]]],
			["text_speed", [["slow", "slow"], ["normal", "normal"], ["fast", "fast"], ["instant", "instant"]]],
			["auto_read", "switch"], ["calm", "switch"], ["captions", "switch"]],
	aids = [["time", [["normal", "normal"], ["longer", "longer"], ["none", "none"]]],
			["pace", [[1.0, "normal"], [0.7, "slower"]]],
			["aim_help", "switch"], ["hold_to_mash", "switch"], ["no_losing", "switch"], ["can_skip", "switch"]],
	sound_and_picture = [["music", "slider"], ["sounds", "slider"], ["voices", "slider"], ["look_speed", "slider"],
			["invert_look", "switch"], ["full_screen", "switch"]],
	controls = [],
}
const ROW := 640.0

var page := ""
var _scroll := ScrollContainer.new()
## Language code -> its own name. With fewer than two, there is nothing to choose.
var languages := {}

var _content: RefCounted
var _saves: Saves
var _tabs := HFlowContainer.new()
var _list := Look.column(8)
var _waiting := {}  # while the player picks a button: { action, pad }


func setup(content: RefCounted, saves: Saves) -> void:
	_content = content
	_saves = saves


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Look.fill(self)
	add_child(Look.backdrop())
	Look.plate(self)
	var whole := Look.column(18)
	add_child(Look.fill(whole))
	whole.offset_left = 60
	whole.offset_right = -60
	whole.offset_top = 30
	whole.offset_bottom = -30
	whole.add_child(_tabs)
	_tabs.add_theme_constant_override("h_separation", 8)
	for title: String in PAGES:
		var tab := Look.button(_content.term(title), show_page.bind(title))
		tab.custom_minimum_size.x = 190
		tab.set_meta("page", title)
		_tabs.add_child(tab)
	var back := Look.button(_content.term("back"), closed.emit)
	back.custom_minimum_size.x = 120
	_tabs.add_child(back)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	whole.add_child(_scroll)
	var middle := CenterContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(middle)
	var card := Look.panel(Look.panel_color, 28)
	middle.add_child(card)
	card.add_child(_list)
	show_page("reading")


func show_page(title: String) -> void:
	page = title
	_waiting = {}
	for tab in _tabs.get_children():
		Look.select_tab(tab, tab.get_meta("page", "") == title)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if title == "reading" and languages.size() > 1:
		_add_language()
	for option: Array in PAGES[title]:
		if option[1] is Array:
			_add_choice(option[0], option[1])
		elif option[1] == "switch":
			if option[0] != "full_screen" or not OS.has_feature("mobile"):
				_add_choice(option[0], [[false, "off"], [true, "on"]])
		else:
			_add_slider(option[0])
	if title == "sound_and_picture":
		_row("sound_timing", Look.button("%d ms" % roundi(Options.sound_delay * 1000), _calibrate))
	elif title == "controls":
		_add_controls()
	Look.focus_first(_list)


## Changes one option and puts it into effect.
func choose(option: String, value: Variant) -> void:
	Options.now[option] = value
	_saves.save_options()
	match option:
		"music", "sounds", "voices":
			Options.set_volumes()
		"full_screen":
			Options.set_window()
		"text_size":
			Look.resize(get_tree().root)


func _row(name: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = ROW
	var words := Look.label(_content.term(name), 20)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	control.custom_minimum_size.x = 260
	control.set_meta("option", name)
	row.add_child(control)
	_list.add_child(row)


func _add_choice(option: String, choices: Array) -> void:
	var button := Look.button("", Callable())
	var show_now := func() -> void:
		for choice: Array in choices:
			if choice[0] == Options.now[option]:
				button.text = _content.term(choice[1])
	button.pressed.connect(func() -> void:
		var at := 0
		for i in choices.size():
			if choices[i][0] == Options.now[option]:
				at = i
		choose(option, choices[(at + 1) % choices.size()][0])
		show_now.call())
	show_now.call()
	_row(option, button)


func _add_slider(option: String) -> void:
	var slider := HSlider.new()
	slider.min_value = 0.25 if option == "look_speed" else 0.0
	slider.max_value = 2.0 if option == "look_speed" else 1.0
	slider.step = 0.25 if option == "look_speed" else 0.1
	slider.value = Options.now[option]
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 40
	slider.value_changed.connect(func(to: float) -> void: choose(option, to))
	_row(option, slider)


func _add_language() -> void:
	var codes := languages.keys()
	var button := Look.button(languages.get(_content.language, languages.values()[0]), func() -> void:
		var at := maxi(codes.find(_content.language), 0)
		language_chosen.emit(codes[(at + 1) % codes.size()]))
	_row("language", button)


func _add_controls() -> void:
	var head := Look.label("%s  /  %s" % [_content.term("keyboard_and_mouse"), _content.term("gamepad")], 16, Look.dim)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_list.add_child(head)
	for group: String in Controls.GROUPS:
		_list.add_child(Look.label(_content.term(group), 20, Look.accent))
		for action: String in Controls.GROUPS[group]:
			var pair := HBoxContainer.new()
			for pad: bool in [false, true]:
				var button := Look.button(Controls.name_of(_content, action, pad), Callable())
				button.custom_minimum_size.x = 170
				button.pressed.connect(func() -> void:
					if _waiting.is_empty():
						_waiting = { action = action, pad = pad, button = button }
						button.text = _content.term("press_new"))
				pair.add_child(button)
			_row(action, pair)
	_list.add_child(Look.button(_content.term("reset_controls"), func() -> void:
		Options.now.keys = {}
		Controls.use({})
		_saves.save_options()
		show_page("controls")))


func _calibrate() -> void:
	var calibrate := Calibrate.new()
	calibrate.setup(_content)
	add_child(calibrate)
	calibrate.done.connect(func(seconds: float) -> void:
		calibrate.queue_free()
		if seconds >= 0.0:
			Options.sound_delay = seconds
			_saves.save_options()
		show_page("sound_and_picture"), CONNECT_ONE_SHOT)


func _input(event: InputEvent) -> void:
	if not _waiting.is_empty():
		_listen(event)
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		closed.emit()


## Takes the next button of the right kind. Escape leaves things as they were.
func _listen(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE:
		pass
	elif Controls.is_pad(event) != _waiting.pad or event is InputEventJoypadMotion and \
			(not event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] or event.axis_value < 0.6):
		return
	else:
		Controls.change(Options.now.keys, _waiting.action, event)
		_saves.save_options()
	get_viewport().set_input_as_handled()
	var place := _scroll.scroll_vertical
	show_page("controls")
	await get_tree().process_frame
	_scroll.scroll_vertical = place
