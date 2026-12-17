extends Control
## Saving, loading and leaving, over a paused segment.

signal resumed
signal restart
signal to_title
signal save_game(slot: String)
signal load_game(slot: String)

const Look := preload("look.gd")
const Saves := preload("../state/saves.gd")
const Options := preload("options.gd")
const Calibrate := preload("calibrate.gd")

var _content: RefCounted
var _saves: Saves
var _state: RefCounted
var _menu: VBoxContainer


func setup(content: RefCounted, saves: Saves, state: RefCounted) -> void:
	_state = state
	_content = content
	_saves = saves


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Look.fill(self)
	add_child(Look.backdrop(Color(0, 0, 0, 0.65)))
	_show_menu()


func _show_menu() -> void:
	if _menu != null:
		_menu.get_parent().queue_free()
	_menu = Look.column(8)
	Look.centre(self, _menu)
	_menu.add_child(Look.button(_content.term("resume"), resumed.emit))
	_menu.add_child(Look.button(_content.term("restart_segment"), restart.emit))
	for slot: String in Saves.SLOTS:
		var save := _saves.read(slot)
		var row := HBoxContainer.new()
		var keep := Look.button("%s %s" % [_content.term("save"), slot], func() -> void:
			save_game.emit(slot)
			_show_menu())
		keep.custom_minimum_size.x = 110
		var open := Look.button("%s: %s" % [_content.term("load"), save.get("label", _content.term("empty_slot"))], load_game.emit.bind(slot))
		open.custom_minimum_size.x = 226
		open.clip_text = true
		open.disabled = save.is_empty()
		row.add_child(keep)
		row.add_child(open)
		_menu.add_child(row)
	_menu.add_child(Look.difficulty_button(_content, _state.data.difficulty, func(chosen: String) -> void:
		_state.data.difficulty = chosen
		_saves.set_difficulty(chosen)))
	_menu.add_child(Look.button("%s: %d ms" % [_content.term("sound_timing"), roundi(Options.sound_delay * 1000)], _calibrate))
	_menu.add_child(Look.button(_content.term("to_title"), to_title.emit))
	Look.focus_first(_menu)


func _calibrate() -> void:
	var page := Calibrate.new()
	page.setup(_content)
	add_child(page)
	page.done.connect(func(seconds: float) -> void:
		page.queue_free()
		if seconds >= 0.0:
			_saves.set_sound_delay(seconds)
		_show_menu(), CONNECT_ONE_SHOT)
