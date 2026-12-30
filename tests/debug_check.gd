extends SceneTree
## Tests the tools for whoever is testing a game: notes with a screenshot, and jumping to any scene.
## Run: godot --headless --path . --fixed-fps 60 -s tests/debug_check.gd

const GAME := "res://sample_game/"
const CHAPTER := GAME + "chapters/ch1/chapter.toml"
const Content := preload("res://addons/trial_engine/content/content.gd")
const Runner := preload("res://addons/trial_engine/flow/runner.gd")
const SceneList := preload("res://addons/trial_engine/debug/scene_list.gd")
const SceneMenu := preload("res://addons/trial_engine/debug/scene_menu.gd")
const FeedbackLog := preload("res://addons/trial_engine/debug/feedback_log.gd")
const FeedbackWindow := preload("res://addons/trial_engine/debug/feedback_window.gd")
const FOLDER := "user://debug_check_feedback"

var failures := 0
var passed := 0
var player: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_clean()
	_check_log()
	_check_scenes()
	player = load("res://addons/trial_engine/player.tscn").instantiate()
	player.game_file = GAME + "game.toml"
	root.add_child(player)
	player.saves.folder = "user://saves/debug_check"
	await _frames(3)
	await _check_feedback_window()
	await _check_scene_menu()
	_clean()
	print("%d passed, %d failed" % [passed, failures])
	quit(1 if failures > 0 else 0)


func _check_log() -> void:
	var content := Content.new()
	content.open(GAME + "game.toml")
	var log := FeedbackLog.new(content)
	check(log.folder.begins_with("user://feedback/"), "each game has its own folder for feedback")
	log.folder = FOLDER
	var picture := Image.create(4, 3, false, Image.FORMAT_RGB8)
	check(log.add("Art", "two\nlines, \"quoted\"", picture, { segment = "a/b" }) == OK, "a note is written")
	check(log.add("Bug", "second", picture, { segment = "a/b" }) == OK and log.add("Idea", "no picture", null) == OK, "and more after it")
	var notes := log.read()
	check(notes.size() == 3 and notes[0].feedback == "two\nlines, \"quoted\"" and notes[0].category == "Art", "notes come back as they were written")
	check(notes[0].screenshot != notes[1].screenshot, "two notes in one second keep a screenshot each")
	check(notes.slice(0, 2).all(func(note: Dictionary) -> bool:
		return Image.load_from_file(FOLDER.path_join(note.screenshot)).get_size() == Vector2i(4, 3)), "a note names its screenshot")
	check(notes[2].screenshot == "", "a note without a picture says so")


func _check_scenes() -> void:
	var content := Content.new()
	content.open(GAME + "game.toml")
	var list := SceneList.new(content)
	var titles := list.chapters.map(func(chapter: Dictionary) -> String: return chapter.title)
	check("1. The Stopped Clock" in titles, "scenes are listed by chapter")
	var chapter: Dictionary = list.chapters[titles.find("1. The Stopped Clock")]
	check(chapter.scenes.any(func(scene: Dictionary) -> bool: return scene.part == "Trial"), "a trial belongs to its chapter")
	var lost := []
	for each: Dictionary in list.chapters:
		for scene: Dictionary in each.scenes:
			var start := list.start_of(scene.place)
			var changes: Variant = list.changes_for(scene, start.state)
			if changes != null:
				list.change(start.state, changes, scene.graph)
			var runner := Runner.new(content)
			runner.resume(start)
			if runner.is_over() or runner.place() != scene.place:
				lost.append(scene.id)
	check(lost.is_empty(), "every scene can be jumped to: %s" % [lost])
	var data: Dictionary = Runner.State.new(content).data
	var scene := { when = "flag.a and (not has.wet_umbrella or bond.mira >= 3) and not (flag.b or count.c < 2)", graph = CHAPTER }
	data.flags.b = true
	var changes: Dictionary = list.changes_for(scene, data)
	check(changes == { "flag.a": true, "flag.b": false, "count.c": 2 }, "the fewest changes that a condition needs: %s" % changes)
	list.change(data, changes, CHAPTER)
	check(list.changes_for(scene, data) == {}, "with them it holds")
	check(list.changes_for({ when = "flag.a and not flag.a", graph = CHAPTER }, data) == null, "a condition that cannot hold is given up")


func _check_feedback_window() -> void:
	player.play_from(CHAPTER + "/arrival")
	await _frames(3)
	var screen: Control = player.screen
	_press(KEY_F3)
	await _frames(2)
	check(player._tool is FeedbackWindow and not screen.can_process(), "F3 asks for a note, and the game waits")
	_press(KEY_F4)
	await _frames(2)
	check(player._tool is FeedbackWindow, "one tool at a time")
	var window: FeedbackWindow = player._tool
	window._log.folder = FOLDER
	var before := window._log.read().size()
	window.save()
	check(window._log.read().size() == before and player._tool == window, "a note without words is not saved")
	window._words.text = "The ferry is late"
	window.save()
	await _frames(2)
	var note: Dictionary = window._log.read()[-1] if is_instance_valid(window) else _last_note()
	check(note.feedback == "The ferry is late" and note.place == "chapters/ch1/chapter.toml:arrival" and note.has("flags"), "a note says where it was made")
	check(player._tool == null and player.screen == screen and screen.can_process(), "the game goes on after it")
	_press(KEY_F3)
	await _frames(2)
	player._tool.closed.emit()
	await _frames(2)
	check(player._tool == null and _last_note() == note, "a note that is cancelled leaves nothing")


func _check_scene_menu() -> void:
	_press(KEY_F4)
	await _frames(2)
	var menu: SceneMenu = player._tool
	check(menu != null and menu._scene.place == CHAPTER + "/arrival", "F4 lists the scenes, opened at this one")
	menu._find_scene.text = "ballot"
	menu._show_scenes()
	check(menu._shown.size() > 0 and menu._shown[0].id == "ballot", "a scene is found by name")
	menu._choose(menu._shown[0])
	var flag: String = player._scenes.flags.keys()[0]
	var clue: String = player.content.names("clue")[0]
	menu.put("flag." + flag, true)
	menu.put("has." + clue, false)
	menu._statuses.mira = "dead"
	menu.go()
	await _frames(3)
	var data: Dictionary = player.runner.state.data
	check(player._tool == null and player.runner.segment_id() == "ballot" and player.screen.can_process(), "and jumped to")
	check(data.flags.has(flag) and not player.runner.state.has_item(clue) and data.status.get("mira") == "dead", "with what was changed")
	check(player._testing, "a jump leaves the player's own saves alone")
	player.show_title()
	await _frames(2)
	_press(KEY_F4)
	await _frames(2)
	check(player._tool is SceneMenu, "the scenes can be opened from the title")
	player._tool.closed.emit()
	await _frames(2)


func _last_note() -> Dictionary:
	var lines := FileAccess.get_file_as_string(FOLDER.path_join(FeedbackLog.FILE)).split("\n", false)
	return JSON.parse_string(lines[-1])


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event)


func _clean() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		for name in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER.path_join(name))
		DirAccess.remove_absolute(FOLDER)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func check(good: bool, what: String) -> void:
	if good:
		passed += 1
	else:
		failures += 1
		print("FAILED: ", what)
