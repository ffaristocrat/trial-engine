@tool
extends HSplitContainer
## The Story screen: the game's files, a text editor that knows the story, and a map of the graph that
## is open. Mistakes are marked on their line while typing.

const Content := preload("../content/content.gd")
const Checks := preload("../content/checks.gd")
const Watcher := preload("../content/watcher.gd")
const Highlighter := preload("toml_highlighter.gd")
const GraphView := preload("graph_view.gd")
const Suggest := preload("suggest.gd")

const CHECK_AFTER := 0.5  # seconds without typing
const WALK_SECONDS := 1.0  # that walking every route may take then; a longer story is left to the check
const ERROR_BACK := Color(0.8, 0.2, 0.2, 0.25)
const WARNING_BACK := Color(0.8, 0.65, 0.2, 0.18)

var path := ""
var content: Content
var code := CodeEdit.new()
var graph := GraphView.new()

var _files := Tree.new()
var _title := Label.new()
var _message := Label.new()
var _save_button := Button.new()
var _suggest: Suggest
var _messages := {}  # line -> what is wrong there
var _marked := []
var _typing := Timer.new()
var _watch := Timer.new()
var _on_disk := ""  # the file's text when it was last read or saved
var _stamp := 0


func _ready() -> void:
	name = "StoryWorkspace"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scale_now := EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
	_files.custom_minimum_size.x = 220 * scale_now
	_files.hide_root = true
	_files.item_selected.connect(func() -> void:
		var item := _files.get_selected()
		if item.has_meta("path") and item.get_meta("path") != path:
			open_file(item.get_meta("path")))
	add_child(_files)

	var halves := VSplitContainer.new()
	halves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(halves)
	var writing := VBoxContainer.new()
	writing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_child(writing)
	var bar := HBoxContainer.new()
	writing.add_child(bar)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_title)
	_save_button.text = "Save"
	_save_button.tooltip_text = "Command+S or Ctrl+S also saves."
	_save_button.pressed.connect(save)
	bar.add_child(_save_button)

	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code.syntax_highlighter = Highlighter.new()
	code.gutters_draw_line_numbers = true
	code.indent_use_spaces = false
	code.auto_brace_completion_enabled = true
	code.auto_brace_completion_pairs = { "\"": "\"", "{": "}", "[": "]" }
	code.code_completion_enabled = true
	code.code_completion_prefixes = ["\"", ".", "{", "[", " "]
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.highlight_current_line = true
	code.add_comment_delimiter("#", "", true)
	if Engine.is_editor_hint():
		code.add_theme_font_override("font", get_theme_font("source", "EditorFonts"))
	code.text_changed.connect(_on_typed)
	code.code_completion_requested.connect(_complete)
	code.caret_changed.connect(_on_caret_moved)
	code.gui_input.connect(_on_key)
	writing.add_child(code)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size.y = 26
	writing.add_child(_message)

	graph.custom_minimum_size.y = 200 * scale_now
	graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph.segment_chosen.connect(_go_to_segment)
	graph.graph_opened.connect(func(title: String) -> void:
		var to: String = content.find("graph", title, path)
		if to != "":
			open_file(to))
	halves.add_child(graph)

	_typing.one_shot = true
	_typing.wait_time = CHECK_AFTER
	_typing.timeout.connect(check)
	add_child(_typing)
	_watch.wait_time = 1.0
	_watch.autostart = true
	_watch.timeout.connect(_look_for_changes)
	add_child(_watch)
	refresh.call_deferred()


func refresh() -> void:
	_stamp = Watcher.stamp(Content.game_file().get_base_dir())
	content = Content.new()
	content.open()
	_suggest = Suggest.new(content)
	_list_files()
	if path != "" and FileAccess.file_exists(path):
		var now := FileAccess.get_file_as_string(path)
		if now != _on_disk and not is_changed():
			# Changed by another editor, with nothing here to lose.
			var line := code.get_caret_line()
			code.text = now
			_on_disk = now
			code.set_caret_line(mini(line, code.get_line_count() - 1))
		check()


func is_changed() -> bool:
	return path != "" and code.text != _on_disk


## Opens a file, at a line counted from 1. Unsaved changes to the file before it are saved first.
func open_file(to: String, line := 0) -> void:
	if to != path:
		if is_changed():
			save()
		path = to
		_on_disk = FileAccess.get_file_as_string(to)
		code.text = _on_disk
		code.clear_undo_history()
	if line > 0:
		code.set_caret_line(line - 1)
		code.set_caret_column(0)
		code.center_viewport_to_caret.call_deferred()
		code.grab_focus.call_deferred()
	_show_title()
	check()


func save() -> void:
	if path == "" or not is_changed():
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_message.text = "Could not save: %s" % error_string(FileAccess.get_open_error())
		return
	file.store_string(code.text)
	file.close()
	_on_disk = code.text
	_show_title()


## Checks the story as it stands in the editor, saved or not.
func check() -> void:
	if path == "":
		return
	var now := Content.new()
	now.open("", { path: code.text })
	var checks := Checks.new(now)
	checks.run(WALK_SECONDS)
	for line: int in _marked:
		if line < code.get_line_count():
			code.set_line_background_color(line, Color.TRANSPARENT)
	_marked = []
	_messages = {}
	var trouble := []
	for problem: Dictionary in checks.problems:
		if problem.file != path:
			continue
		var line: int = maxi(problem.line - 1, 0)
		_messages[line] = "%s\n%s" % [_messages[line], problem.message] if _messages.has(line) else problem.message
		_marked.append(line)
		if line < code.get_line_count():
			code.set_line_background_color(line, WARNING_BACK if problem.get("warning", false) else ERROR_BACK)
		trouble.append(_segment_at(line))
	if now.files.has(path):
		# Names typed a moment ago can be suggested straight away.
		content = now
		_suggest = Suggest.new(now)
	var is_graph: bool = content.files.has(path) and content.files[path].kind == "graph"
	graph.visible = is_graph
	if is_graph and now.files.has(path):
		graph.show_graph(now, path, trouble)
		graph.choose(_segment_at(code.get_caret_line()))
	_on_caret_moved()


func _on_typed() -> void:
	_show_title()
	_typing.start()
	code.request_code_completion()


func _on_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_S and event.is_command_or_control_pressed():
		save()
		code.accept_event()


func _on_caret_moved() -> void:
	var line := code.get_caret_line()
	if _messages.has(line):
		_message.text = "Line %d: %s" % [line + 1, _messages[line]]
	elif _messages.size() > 0:
		_message.text = "%d to look at, first on line %d" % [_messages.size(), _messages.keys().min() + 1]
	else:
		_message.text = ""
	if graph.visible:
		graph.choose(_segment_at(line))


func _complete() -> void:
	if _suggest == null or path == "":
		return
	var column := code.get_caret_column()
	for word: String in _suggest.at(path, code.text.split("\n"), code.get_caret_line(), column):
		code.add_code_completion_option(CodeEdit.KIND_PLAIN_TEXT, word, word)
	code.update_code_completion_options(false)


func _segment_at(line: int) -> String:
	for i in range(mini(line, code.get_line_count() - 1), -1, -1):
		var text := code.get_line(i)
		if text.begins_with("[segment."):
			return text.get_slice("[segment.", 1).get_slice("]", 0)
	return ""


func _go_to_segment(id: String) -> void:
	for i in code.get_line_count():
		if code.get_line(i).begins_with("[segment.%s]" % id):
			if _segment_at(code.get_caret_line()) != id:
				code.set_caret_line(i)
				code.set_caret_column(0)
				code.center_viewport_to_caret()
			return


func _show_title() -> void:
	_title.text = path.trim_prefix(content.root + "/") + ("  (not saved)" if is_changed() else "")
	_save_button.disabled = not is_changed()


func _look_for_changes() -> void:
	if is_visible_in_tree() and Watcher.stamp(Content.game_file().get_base_dir()) != _stamp:
		refresh()


func _list_files() -> void:
	_files.clear()
	var folders := { "": _files.create_item() }
	var paths := content.files.keys()
	# Files with a mistake that stops them from being read still have to be opened to mend them.
	for problem: Dictionary in content.problems:
		if not problem.file in paths:
			paths.append(problem.file)
	paths.sort()
	for file: String in paths:
		var short := file.trim_prefix(content.root + "/")
		var item := _files.create_item(_folder(short.get_base_dir(), folders))
		item.set_text(0, short.get_file())
		item.set_meta("path", file)
		if file == path:
			item.select(0)


func _folder(of: String, folders: Dictionary) -> TreeItem:
	if not folders.has(of):
		var item := _files.create_item(_folder(of.get_base_dir(), folders))
		item.set_text(0, of.get_file() + "/")
		item.set_selectable(0, false)
		folders[of] = item
	return folders[of]
