@tool
extends VBoxContainer
## The Story panel: mistakes in the game's files, found again after every save, and a list of every
## segment to play from.

signal file_opened(file: String, line: int)

const Content := preload("../content/content.gd")
const Checks := preload("../content/checks.gd")
const Player := preload("../player.gd")
const Watcher := preload("../content/watcher.gd")

const PLAYER_SCENE := "res://addons/trial_engine/player.tscn"
## Seconds that walking every route may take each time the files change.
const WALK_SECONDS := 3.0

var content: Content
var checks: Checks

var _status := Label.new()
var _problems := Tree.new()
var _missing := Tree.new()
var _segments := Tree.new()
var _give := LineEdit.new()
var _set := LineEdit.new()
var _play := Button.new()
var _saved := 0  # when the game's files last changed, as of the last check


func _ready() -> void:
	name = "StoryChecks"
	custom_minimum_size.y = 240
	var bar := HBoxContainer.new()
	add_child(bar)
	var again := Button.new()
	again.text = "Check now"
	again.pressed.connect(refresh)
	bar.add_child(again)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_status)
	_give.placeholder_text = "Extra clues: wet_umbrella, ..."
	_set.placeholder_text = "Extra flags: ..."
	for box: LineEdit in [_give, _set]:
		box.custom_minimum_size.x = 210
		bar.add_child(box)
	_play.text = "Play from here"
	_play.tooltip_text = "Starts at the selected segment, as if you had taken the shortest route there."
	_play.disabled = true
	_play.pressed.connect(play_selected)
	bar.add_child(_play)

	var halves := HSplitContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(halves)
	var lists := TabContainer.new()
	lists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lists.size_flags_stretch_ratio = 1.6
	halves.add_child(lists)
	_problems.name = "Mistakes"
	_missing.name = "Missing files"
	for tree: Tree in [_problems, _missing]:
		tree.hide_root = true
		tree.columns = 2
		tree.set_column_expand(0, false)
		tree.set_column_custom_minimum_width(0, 300)
		tree.item_activated.connect(_open_file.bind(tree))
		lists.add_child(tree)
	_segments.hide_root = true
	_segments.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(_segments)
	_segments.item_selected.connect(func() -> void: _play.disabled = not _segments.get_selected().has_meta("place"))
	_segments.item_activated.connect(play_selected)

	# Watching the files, instead of Godot's own saves, also covers other text editors.
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(_look_for_changes)
	add_child(timer)
	refresh.call_deferred()


func refresh() -> void:
	_saved = Watcher.stamp(Content.game_file().get_base_dir())
	content = Content.new()
	content.open()
	checks = Checks.new(content)
	checks.run(WALK_SECONDS)
	_list_problems()
	_list_segments()


func play_selected() -> void:
	var item := _segments.get_selected()
	if item == null or not item.has_meta("place"):
		return
	var file := FileAccess.open(Player.REQUEST, FileAccess.WRITE)
	file.store_string(JSON.stringify({ from = item.get_meta("place"), give = _give.text, set = _set.text }))
	file.close()
	EditorInterface.play_custom_scene(PLAYER_SCENE)


func _look_for_changes() -> void:
	if Watcher.stamp(Content.game_file().get_base_dir()) != _saved:
		refresh()


func _list_problems() -> void:
	_problems.clear()
	var root := _problems.create_item()
	for problem: Dictionary in checks.problems:
		var item := _problems.create_item(root)
		item.set_text(0, "%s:%d" % [problem.file.trim_prefix(content.root + "/"), problem.line])
		item.set_tooltip_text(0, problem.file)
		item.set_text(1, problem.message)
		item.set_tooltip_text(1, problem.message)
		item.set_custom_color(1, get_theme_color("warning_color" if problem.get("warning", false) else "error_color", "Editor"))
		item.set_meta("file", problem.file)
		item.set_meta("line", problem.line)
	_missing.clear()
	root = _missing.create_item()
	for path: String in checks.missing:
		var need: Dictionary = checks.missing[path]
		var item := _missing.create_item(root)
		item.set_text(0, path)
		item.set_text(1, "%s:%d%s" % [need.file.trim_prefix(content.root + "/"), need.line, " and %d more" % (need.uses - 1) if need.uses > 1 else ""])
		item.set_meta("file", need.file)
		item.set_meta("line", need.line)
	var errors := checks.errors().size()
	_status.text = "%d files, %s, %d missing pictures, sounds or scenes" % [content.files.size(),
			"no mistakes" if errors == 0 else "1 mistake" if errors == 1 else "%d mistakes" % errors, checks.missing.size()]
	if checks.bot != null and checks.bot.ran_out:
		_status.text += ". The story is too long to walk every route here: cli/check.gd does"


func _list_segments() -> void:
	_segments.clear()
	var root := _segments.create_item()
	for path: String in content.files:
		if content.files[path].kind != "graph":
			continue
		var data := content.data(path)
		var graph := _segments.create_item(root)
		graph.set_text(0, path.trim_prefix(content.root + "/"))
		graph.set_selectable(0, false)
		for id: String in data.get("segment", {}):
			var type := content.segment_type(data.segment[id])
			if type in ["end", "graph", ""]:
				continue
			var item := _segments.create_item(graph)
			item.set_text(0, "%s  (%s)" % [id, type])
			item.set_meta("place", "%s:%s" % [path.trim_prefix(content.root + "/"), id])
	_play.disabled = true


func _open_file(tree: Tree) -> void:
	file_opened.emit(tree.get_selected().get_meta("file"), tree.get_selected().get_meta("line"))
