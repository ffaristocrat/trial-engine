extends "tool_window.gd"
## Asks for a note about the screenshot that was just taken. Nothing is written until it is saved.

signal saved(name: String)

const FeedbackLog := preload("feedback_log.gd")
const CATEGORIES := ["Bug", "Story and text", "Art", "Sound", "Controls and feel", "Difficulty", "Idea", "Other"]

static var _last := 0  # several notes in a row are often of one kind

var _log: FeedbackLog
var _picture: Image
var _about := {}
var _kinds := ButtonGroup.new()
var _words := TextEdit.new()
var _keep: Button
var _message: Label


func setup(content: RefCounted, picture: Image, about: Dictionary) -> void:
	title = "Feedback"
	cover = Vector2(0.78, 0.84)
	_log = FeedbackLog.new(content)
	_picture = picture
	_about = about


func _ready() -> void:
	var list := sheet()
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(top)
	var shot := TextureRect.new()
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _picture != null:
		shot.texture = ImageTexture.create_from_image(_picture)
	top.add_child(shot)
	var kinds := Look.column(4)
	top.add_child(kinds)
	for i in CATEGORIES.size():
		var kind := small_button(CATEGORIES[i], func() -> void: _last = i, 210)
		kind.custom_minimum_size.y = 32
		kind.toggle_mode = true
		kind.button_group = _kinds
		kind.button_pressed = i == _last
		kind.focus_mode = Control.FOCUS_NONE  # the words keep the keyboard
		kinds.add_child(kind)
	list.add_child(Look.label(_about.get("place", "Title screen"), 14, Look.dim))
	_words.placeholder_text = "What did you notice?"
	_words.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_words.custom_minimum_size.y = 130
	_words.add_theme_font_size_override("font_size", 18)
	_words.text_changed.connect(func() -> void: _keep.disabled = _words.text.strip_edges() == "")
	list.add_child(_words)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	list.add_child(row)
	_message = Look.label("", 14, Look.health)
	_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message.clip_text = true
	row.add_child(_message)
	row.add_child(small_button("Open folder", _open_folder))
	row.add_child(small_button("Cancel  Esc", func() -> void: closed.emit()))
	_keep = small_button("Save  %s" % ("⌘↩" if OS.has_feature("macos") else "Ctrl+Enter"), save, 190)
	_keep.disabled = true
	row.add_child(_keep)
	_words.grab_focus.call_deferred()


func save() -> void:
	var words := _words.text.strip_edges()
	if words == "":
		return
	var error := _log.add(CATEGORIES[_last], words, _picture, _about)
	if error != OK:
		_message.text = "Could not save: " + error_string(error)
		return
	saved.emit(_log.folder.path_join(FeedbackLog.FILE))


func _open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(_log.folder)
	OS.shell_open(ProjectSettings.globalize_path(_log.folder))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER] \
			and event.is_command_or_control_pressed():
		set_input_as_handled()
		save()
		return
	super(event)
