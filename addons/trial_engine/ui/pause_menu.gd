extends Control
## Saving, loading and leaving, over a paused segment.

signal resumed
signal restart
signal skip
signal to_title
signal save_game(slot: String)
signal load_game(slot: String)

const Look := preload("look.gd")
const Saves := preload("../state/saves.gd")
const Options := preload("options.gd")
const OptionsPage := preload("options_page.gd")

var _content: RefCounted
var _saves: Saves
var _state: RefCounted
var _menu: VBoxContainer
var _scroll: ScrollContainer
## Whether the part being played is one that can be lost, and so skipped.
var can_skip := false


func setup(content: RefCounted, saves: Saves, state: RefCounted) -> void:
	_state = state
	_content = content
	_saves = saves


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Look.fill(self)
	add_child(Look.backdrop(Color(Look.back, 0.85)))
	Look.plate(self)
	_show_menu()


func _show_menu() -> void:
	if _menu != null:
		_scroll.queue_free()
	_menu = Look.column(8)
	var card := Look.panel(Look.panel_color, 28)
	_scroll = Look.centre(self, card)
	card.add_child(_menu)
	_menu.custom_minimum_size.x = 460
	var heading := Look.title(_content.term("trial_pause"), 32)
	heading.uppercase = true
	_menu.add_child(heading)
	_menu.add_child(Look.button(_content.term("resume"), resumed.emit))
	_menu.add_child(Look.button(_content.term("restart_segment"), restart.emit))
	if can_skip and Options.now.can_skip:
		_menu.add_child(Look.button(_content.term("skip_part"), skip.emit))
	for slot: String in Saves.SLOTS:
		var save := _saves.read(slot)
		var row := HBoxContainer.new()
		var keep := Look.button("%s %s" % [_content.term("save"), slot], func() -> void:
			save_game.emit(slot)
			_show_menu())
		keep.custom_minimum_size.x = 110
		var open := Look.button("%s: %s" % [_content.term("load"), save.get("label", _content.term("empty_slot"))], load_game.emit.bind(slot))
		open.custom_minimum_size.x = 226
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.clip_text = true
		open.disabled = save.is_empty()
		row.add_child(keep)
		row.add_child(open)
		_menu.add_child(row)
	_menu.add_child(Look.difficulty_button(_content, _state.data.difficulty, func(chosen: String) -> void:
		_state.data.difficulty = chosen
		_saves.set_difficulty(chosen)))
	_menu.add_child(Look.button(_content.term("options"), open_options))
	_menu.add_child(Look.button(_content.term("to_title"), to_title.emit))
	Look.focus_first(_menu)


func open_options() -> void:
	var page := OptionsPage.new()
	page.setup(_content, _saves)
	_scroll.visible = false
	add_child(page)
	page.closed.connect(func() -> void:
		page.queue_free()
		_show_menu())
