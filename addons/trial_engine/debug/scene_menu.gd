extends "tool_window.gd"
## Every scene by chapter, and how things stand on coming to it, which can be changed before jumping there.

## `start` is { frames, state }, for Runner.resume.
signal chosen(start: Dictionary)

const SceneList := preload("scene_list.gd")
const Runner := preload("../flow/runner.gd")

const HERE := "(here)"  # someone with no status

static var _keeps := false  # whether to start with how things stand now; it lasts from one jump to the next

var _list: SceneList
var _now: Runner  # the game being played, or null at the title
var _chapter := {}
var _scene := {}
var _shown: Array = []  # the scenes listed now
var _start := {}  # for the chosen scene, before anything is changed
var _fits := {}  # changes that let the scene's condition hold
var _own := {}  # changes made here: "flag.x" or "has.x" -> bool
var _statuses := {}  # character -> status, changed here
var _player := ""  # the protagonist chosen here

var _chapters := ItemList.new()
var _scenes := ItemList.new()
var _find_scene := LineEdit.new()
var _find_name := LineEdit.new()
var _tabs := TabBar.new()
var _names := Tree.new()
var _about: Label
var _jump: Button


func setup(list: SceneList, now: Runner) -> void:
	title = "Jump to a scene"
	cover = Vector2(0.94, 0.9)
	_list = list
	_now = now


func _ready() -> void:
	var page := sheet()
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	page.add_child(row)

	_chapters.custom_minimum_size.x = 260
	row.add_child(_chapters)
	for chapter: Dictionary in _list.chapters:
		_chapters.add_item(chapter.title)
	_chapters.item_selected.connect(func(index: int) -> void:
		_find_scene.text = ""
		_show_chapter(index)
		_scenes.select(0)
		_choose(_shown[0]))

	var middle := _column(row, 1.25)
	_find_scene.placeholder_text = "Find a scene in any chapter"
	_find_scene.clear_button_enabled = true
	_find_scene.text_changed.connect(func(_text: String) -> void: _show_scenes())
	middle.add_child(_find_scene)
	_scenes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scenes.item_selected.connect(func(index: int) -> void: _choose(_shown[index]))
	_scenes.item_activated.connect(func(index: int) -> void:
		_choose(_shown[index])
		go())
	middle.add_child(_scenes)

	var right := _column(row, 1.0)
	for tab: String in ["Flags", "Clues and gifts", "People"]:
		_tabs.add_tab(tab)
	_tabs.tab_changed.connect(func(_tab: int) -> void: _show_names())
	right.add_child(_tabs)
	_find_name.placeholder_text = "Find"
	_find_name.clear_button_enabled = true
	_find_name.text_changed.connect(func(_text: String) -> void: _show_names())
	right.add_child(_find_name)
	_names.columns = 2
	_names.hide_root = true
	_names.set_column_expand_ratio(0, 3)
	_names.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_names.item_edited.connect(_edited)
	right.add_child(_names)

	_about = Look.label("", 14, Look.dim)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size.y = 62
	_about.max_lines_visible = 3
	page.add_child(_about)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	page.add_child(buttons)
	var keep := CheckBox.new()
	keep.text = "Start with my flags, clues and people as they are now"
	keep.disabled = _now == null
	keep.button_pressed = _keeps and _now != null
	keep.toggled.connect(func(on: bool) -> void:
		_keeps = on
		_choose(_scene))
	buttons.add_child(keep)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(gap)
	buttons.add_child(small_button("Undo my changes", func() -> void:
		_forget()
		_choose(_scene), 170))
	buttons.add_child(small_button("Cancel  Esc", func() -> void: closed.emit()))
	_jump = small_button("Jump", go)
	buttons.add_child(_jump)

	for list: Control in [_chapters, _scenes, _names, _find_scene, _find_name, _tabs, keep]:
		list.add_theme_font_size_override("font_size", 16)
	show_boxes(_names)
	show_boxes(keep)
	_open_at_now()
	_scenes.grab_focus.call_deferred()


func _column(row: HBoxContainer, share: float) -> VBoxContainer:
	var out := Look.column(8)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.size_flags_stretch_ratio = share
	row.add_child(out)
	return out


## Opens on the scene being played, or on the first chapter.
func _open_at_now() -> void:
	var at := 0
	var id := 0
	if _now != null:
		for i in _list.chapters.size():
			for j in _list.chapters[i].scenes.size():
				if _list.chapters[i].scenes[j].place == _now.place():
					at = i
					id = j
	if _list.chapters.is_empty():
		_jump.disabled = true
		return
	_show_chapter(at)
	_scenes.select(id)
	_scenes.ensure_current_is_visible.call_deferred()
	_choose(_shown[id])


func _show_chapter(index: int) -> void:
	_chapters.select(index)
	_chapter = _list.chapters[index]
	_show_scenes()


func _show_scenes() -> void:
	_scenes.clear()
	_shown = []
	var wanted := _find_scene.text.strip_edges().to_lower()
	for chapter: Dictionary in [_chapter] if wanted == "" else _list.chapters:
		for scene: Dictionary in chapter.scenes:
			if wanted != "" and not wanted in ("%s %s %s" % [scene.id, scene.type, scene.hint]).to_lower():
				continue
			var line := "%s  ·  %s" % [scene.id, scene.type]
			if scene.hint != "":
				line += "  ·  " + scene.hint
			var at := _scenes.add_item(line)
			_scenes.set_item_tooltip(at, "%s\n%s" % [chapter.title, line])
			if scene.when != "" and not _list.is_reached(scene.place):
				_scenes.set_item_custom_fg_color(at, Look.dim)
			_shown.append(scene)


## Works out how things stand at a scene. What was changed by hand stays changed.
func _choose(scene: Dictionary) -> void:
	if scene.is_empty():
		return
	_scene = scene
	_start = _list.start_of(scene.place)
	if _keeps and _now != null:
		_start.state = _now.state.data.duplicate(true)
	var fits: Variant = _list.changes_for(scene, _start.state)
	_fits = fits if fits != null else {}
	var words: String = scene.place.trim_prefix(_list.content.root + "/")
	if scene.when != "":
		words += "\nOnly when: " + scene.when
	if fits == null:
		words += "\nThis does not hold, and has to be seen to by hand, or the scene is skipped."
	elif not _fits.is_empty():
		words += "\nChanged so that it holds: " + ", ".join(_fits.keys().map(func(name: String) -> String: return "%s = %s" % [name, _fits[name]]))
	elif not _list.is_reached(scene.place) and not _keeps:
		words += "\nNo route was found to it, so it starts like the scene before it."
	_about.text = words
	_show_names()


## The state to start in: how a player comes there, what the condition needs, then what was changed here.
func start() -> Dictionary:
	var out := _start.duplicate(true)
	if _player != "":
		out.state.protagonist = _player
	_list.change(out.state, _fits, _scene.graph)
	_list.change(out.state, _own, _scene.graph)
	for who: String in _statuses:
		if _statuses[who] == "":
			out.state.status.erase(who)
		else:
			out.state.status[who] = _statuses[who]
	return out


func go() -> void:
	if not _scene.is_empty():
		chosen.emit(start())


## Turns a flag, clue or gift on or off, by its name in conditions, such as "flag.lied".
func put(name: String, on: bool) -> void:
	_own[name] = on
	_show_names()


func _forget() -> void:
	_own.clear()
	_statuses.clear()
	_player = ""


func _show_names() -> void:
	var at := _names.get_scroll().y
	_names.clear()
	if _scene.is_empty():
		return
	var top := _names.create_item()
	var state := Runner.State.new(_list.content)
	state.data = start().state
	match _tabs.current_tab:
		0:
			var near := _list.flags_near(_chapter_of(_scene).graph)
			var all := _list.flags.merged(state.data.flags).keys()
			all.sort()
			_add_group(top, "In this chapter", "flag.", all.filter(func(name: String) -> bool: return near.has(name)), state)
			_add_group(top, "In the rest of the story", "flag.", all.filter(func(name: String) -> bool: return not near.has(name)), state)
		1:
			_add_group(top, "Clues", "has.", _list.content.names("clue"), state)
			_add_group(top, "Gifts", "has.", _list.content.names("gift"), state)
		2:
			_add_people(top, state)
	_scroll_to.call_deferred(at)


func _scroll_to(at: float) -> void:
	for part in _names.get_children(true):
		if part is VScrollBar:
			part.value = at


func _chapter_of(scene: Dictionary) -> Dictionary:
	for chapter: Dictionary in _list.chapters:
		if scene in chapter.scenes:
			return chapter
	return _chapter


func _add_group(top: TreeItem, heading: String, kind: String, names: Array, state: RefCounted) -> void:
	var wanted := _find_name.text.strip_edges().to_lower()
	names = names.filter(func(name: String) -> bool: return wanted == "" or wanted in name.to_lower() or wanted in _title_of(kind, name).to_lower())
	if names.is_empty():
		return
	var group := _names.create_item(top)
	group.set_text(0, "%s (%d)" % [heading, names.size()])
	group.set_custom_color(0, Look.accent)
	group.set_selectable(1, false)
	for name: String in names:
		var item := _names.create_item(group)
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_editable(0, true)
		item.set_text(0, name)
		item.set_tooltip_text(0, _title_of(kind, name))
		item.set_checked(0, state.peek(kind + name))
		item.set_metadata(0, kind + name)
		item.set_selectable(1, false)
		if _own.has(kind + name):
			item.set_text(1, "changed")
			item.set_custom_color(1, Look.accent)
		elif _fits.has(kind + name):
			item.set_text(1, "needed")
			item.set_custom_color(1, Look.focus)


func _title_of(kind: String, name: String) -> String:
	if kind == "flag.":
		return name
	for list: String in ["clue", "gift"]:
		var entry: Dictionary = _list.content.get_named(list, name)
		if not entry.is_empty():
			return str(entry.get("name", name))
	return name


## The protagonist, and what has become of everyone.
func _add_people(top: TreeItem, state: RefCounted) -> void:
	var players := _list.players.keys().filter(func(name: String) -> bool: return name != "")
	if players.size() > 1:
		_add_choice(top, "Protagonist", players, state.data.protagonist, "")
	var known := [HERE, "dead", "unknown", "injured"]
	for status: String in state.data.status.values():
		if not status in known:
			known.append(status)
	var wanted := _find_name.text.strip_edges().to_lower()
	var people: Array = _list.content.names("character")
	people.sort()
	for who: String in people:
		if wanted == "" or wanted in who.to_lower():
			var status: String = state.data.status.get(who, "")
			_add_choice(top, who, known, status if status != "" else HERE, who)


func _add_choice(top: TreeItem, words: String, choices: Array, now: String, who: String) -> void:
	var item := _names.create_item(top)
	item.set_text(0, words)
	item.set_metadata(0, who)
	item.set_metadata(1, choices)
	item.set_cell_mode(1, TreeItem.CELL_MODE_RANGE)
	item.set_text(1, ",".join(choices))
	item.set_range(1, choices.find(now))
	item.set_editable(1, true)
	if _statuses.has(who) or (who == "" and _player != ""):
		item.set_custom_color(1, Look.accent)


func _edited() -> void:
	var item := _names.get_edited()
	if _names.get_edited_column() == 0:
		put.call_deferred(item.get_metadata(0), item.is_checked(0))
		return
	var choice: String = item.get_metadata(1)[int(item.get_range(1))]
	var who: String = item.get_metadata(0)
	if who == "":
		_player = choice
	else:
		_statuses[who] = "" if choice == HERE else choice
	_show_names.call_deferred()
