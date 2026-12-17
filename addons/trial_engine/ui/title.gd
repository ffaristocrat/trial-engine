extends Control
## The engine's title screen. A game can use its own scene with the same signals and `setup`.

signal new_game
signal load_game(slot: String)

const Look := preload("look.gd")
const Saves := preload("../state/saves.gd")

var _content: RefCounted
var _saves: Saves
var _menu := Look.column()
var _waiting := true


func setup(content: RefCounted, saves: Saves) -> void:
	_content = content
	_saves = saves


func _ready() -> void:
	Look.fill(self)
	add_child(Look.backdrop())
	Look.centre(self, _menu)
	var name := Look.label(_content.game.get("title", ""), 52, Look.ACCENT)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(name)
	# Browsers allow sound, mouse capture and gamepads only after the player presses something.
	var press := Look.label(_content.term("press_start"), 22)
	press.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(press)


func _input(event: InputEvent) -> void:
	if not _waiting or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch:
		_waiting = false
		get_viewport().set_input_as_handled()
		_show_menu()


func _show_menu() -> void:
	_menu.get_child(1).queue_free()
	if _saves.has_any():
		_menu.add_child(Look.button(_content.term("continue"), func() -> void: load_game.emit(Saves.AUTO)))
	_menu.add_child(Look.button(_content.term("new_game"), new_game.emit))
	_menu.add_child(Look.difficulty_button(_content, _saves.difficulty(), _saves.set_difficulty))
	for slot: String in Saves.SLOTS:
		var save := _saves.read(slot)
		if not save.is_empty():
			_menu.add_child(Look.button("%s %s: %s" % [_content.term("load"), slot, save.label], load_game.emit.bind(slot)))
	if not OS.has_feature("web"):
		_menu.add_child(Look.button(_content.term("quit"), func() -> void: get_tree().quit()))
	var endings := _saves.endings()
	if endings.size() > 0:
		var found := Look.label("%s: %s" % [_content.term("endings_found"), ", ".join(endings.map(func(name: String) -> String: return _content.term(name)))], 16)
		found.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_menu.add_child(found)
	Look.focus_first(_menu)
