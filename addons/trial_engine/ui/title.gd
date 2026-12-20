extends Control
## The engine's title screen. A game can use its own scene with the same signals and `setup`.

signal new_game
signal load_game(slot: String)
signal language_chosen(to: String)
signal music_wanted(name: String)

const Look := preload("look.gd")
const Saves := preload("../state/saves.gd")
const OptionsPage := preload("options_page.gd")
const Credits := preload("credits.gd")

## Set by the player screen after a language was chosen, to come straight back to the options.
var opens_options := false
var languages := {}

var _content: RefCounted
var _saves: Saves
var _menu := Look.column()
var _front := Control.new()
var _page: Control
var _waiting := true


func setup(content: RefCounted, saves: Saves) -> void:
	_content = content
	_saves = saves


func _ready() -> void:
	Look.fill(self)
	var theme: Dictionary = _content.theme().get("title", {})
	add_child(Look.backdrop())
	var picture: String = _content.asset(theme.get("picture", ""))
	if picture != "":
		var behind := TextureRect.new()
		behind.texture = load(picture)
		behind.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		behind.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		behind.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(Look.fill(behind))
	var side: String = theme.get("side", "left" if Look.graphics and picture == "" else "centre")
	Look.plate(self, side, picture != "")
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.fill(_front))
	match side:
		"left":
			_front.anchor_right = 0.45
		"right":
			_front.anchor_left = 0.55
	_menu.custom_minimum_size.x = 460
	_menu.add_theme_constant_override("separation", 9)
	Look.centre(_front, _menu)
	var logo: String = _content.asset(theme.get("logo", ""))
	if logo != "":
		var mark := TextureRect.new()
		mark.texture = load(logo)
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.custom_minimum_size = Vector2(460, 180)
		_menu.add_child(mark)
	else:
		var name := Look.title(_content.game.get("title", ""), Look.title_size)
		name.uppercase = Look.graphics
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Look.outline(name, 6)
		_menu.add_child(name)
	# Browsers allow sound, mouse capture and gamepads only after the player presses something.
	var press := Look.label(_content.term("press_start"), 22)
	press.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Look.chip(press, true)
	press.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_menu.add_child(press)
	Look.reveal(_menu)
	if not Look.Options.now.calm and Look.response > 0:
		var pulse := press.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		pulse.tween_property(press, "modulate:a", 0.62, 0.85)
		pulse.tween_property(press, "modulate:a", 1.0, 0.85)
	if opens_options:
		_waiting = false
		_show_menu()
		open_options()


func _input(event: InputEvent) -> void:
	if not _waiting or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch:
		_waiting = false
		get_viewport().set_input_as_handled()
		_show_menu()


func open_options() -> void:
	var page := OptionsPage.new()
	page.setup(_content, _saves)
	page.languages = languages
	page.language_chosen.connect(language_chosen.emit)
	_open(page)


func open_credits() -> void:
	var page := Credits.new()
	page.setup(_content)
	_open(page)


func _open(page: Control) -> void:
	_page = page
	_front.visible = false
	add_child(page)
	page.closed.connect(func() -> void:
		page.queue_free()
		_front.visible = true
		Look.focus_first(_menu))


func _show_menu() -> void:
	_menu.get_child(1).queue_free()
	music_wanted.emit(_content.theme().get("title", {}).get("music", ""))
	if _saves.has_any():
		_menu.add_child(Look.button(_content.term("continue"), func() -> void: load_game.emit(Saves.AUTO)))
	_menu.add_child(Look.button(_content.term("new_game"), new_game.emit))
	_menu.add_child(Look.difficulty_button(_content, _saves.difficulty(), _saves.set_difficulty))
	for slot: String in Saves.SLOTS:
		var save := _saves.read(slot)
		if not save.is_empty():
			_menu.add_child(Look.button("%s %s: %s" % [_content.term("load"), slot, save.label], load_game.emit.bind(slot)))
	_menu.add_child(Look.button(_content.term("options"), open_options))
	_menu.add_child(Look.button(_content.term("credits"), open_credits))
	if not OS.has_feature("web"):
		_menu.add_child(Look.button(_content.term("quit"), func() -> void: get_tree().quit()))
	var endings := _saves.endings()
	if endings.size() > 0:
		var found := Look.label("%s: %s" % [_content.term("endings_found"), ", ".join(endings.map(func(name: String) -> String: return _content.term(name)))], 16)
		found.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		found.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Look.outline(found, 6)
		_menu.add_child(found)
	for item in _menu.get_children():
		if item is Button:
			if Look.graphics:
				item.alignment = HORIZONTAL_ALIGNMENT_LEFT
			item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			Look.reveal(item, minf(0.16, item.get_index() * 0.025))
	Look.focus_first(_menu)
