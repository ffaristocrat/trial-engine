extends Control
## Plays a game: title screen, one segment after another, saving, and endings. This is the main scene.
##
## To start part way through, from the command line:
##   godot --path . -- --from=chapters/ch1/trial.toml:ballot --give=wet_umbrella --set=knew_it_was_jammed
## While testing, F2 swaps the current segment for its stand-in, so that any part can be skipped, F3 takes a
## screenshot and asks for a note about it, and F4 jumps to any scene.

const Content := preload("content/content.gd")
const Checks := preload("content/checks.gd")
const Runner := preload("flow/runner.gd")
const RouteBot := preload("flow/route_bot.gd")
const Saves := preload("state/saves.gd")
const Look := preload("ui/look.gd")
const Title := preload("ui/title.gd")
const PauseMenu := preload("ui/pause_menu.gd")
const Handbook := preload("ui/handbook.gd")
const Controls := preload("ui/controls.gd")
const Options := preload("ui/options.gd")
const Music := preload("stage/music.gd")
const Watcher := preload("content/watcher.gd")
const StandIn := preload("segments/stand_in.gd")
const ToolKeys := preload("debug/tool_keys.gd")
const ToolWindow := preload("debug/tool_window.gd")
const FeedbackWindow := preload("debug/feedback_window.gd")
const SceneList := preload("debug/scene_list.gd")
const SceneMenu := preload("debug/scene_menu.gd")

## Seconds that walking every route may take when the game starts, or when its files change during play.
## A longer story starts without it: the check and the editor's story panel walk it instead.
const WALK_SECONDS := 0.5

## The editor writes this file to say where to start.
const REQUEST := "user://trial_engine_play_from.json"

## Set before adding this scene to play another game than the project's own.
var game_file := ""
var content: Content
var runner: Runner
var saves: Saves
var music := Music.new()
## Whatever fills the screen now: the title, a segment, or an ending.
var screen: Control

var _shutter: Control
var _pause: PauseMenu
var _handbook: Handbook
var _stamp := 0  # when the game's files last changed
var _notice: Label
var _languages := {}
var _tool: ToolWindow
var _halted := {}  # what a tool holds still -> its process mode before
var _mouse_before := Input.MOUSE_MODE_VISIBLE
var _scenes: SceneList  # made when first asked for, and again once the files change
var _testing := false  # started part way through, so the player's own saves are left alone


func _ready() -> void:
	Look.fill(self)
	# A panel takes every mouse event by default, so that the game behind it never sees them.
	mouse_filter = MOUSE_FILTER_IGNORE
	Controls.setup()
	content = Content.new()
	content.open(game_file)
	saves = Saves.new(content)
	saves.load_options()
	Look.use(content)
	_languages = content.languages()
	add_child(music)
	music.use(content)
	if OS.is_debug_build():
		var keys := ToolKeys.new()
		add_child(keys)
		keys.pressed.connect(func(action: String) -> void:
			if action == "trial_feedback":
				open_feedback(_screenshot())
			else:
				open_scenes())
	var request := _play_request()
	if OS.is_debug_build() and not content.files.is_empty() and content.files.values()[0].has("lines"):
		var checks := Checks.new(content)
		checks.run(WALK_SECONDS)
		if checks.errors().size() > 0:
			_show_problems(checks.errors(), request)
			return
	if not content.problems.is_empty():
		_show_problems(content.problems, request)
		return
	content.translate(_language())
	_open(request)
	_watch()


## The handbook comes before buttons see the key, because Tab would move between them instead.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("trial_handbook") and not event.is_echo() and screen is Segment and _handbook == null and _pause == null \
			and (not screen.has_method("can_open_handbook") or screen.can_open_handbook()):
		get_viewport().set_input_as_handled()
		open_handbook()


func _unhandled_input(event: InputEvent) -> void:
	if not screen is Segment or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("trial_pause"):
		get_viewport().set_input_as_handled()
		pause()
	elif OS.is_debug_build() and event.is_action_pressed("trial_stand_in") and not screen is StandIn:
		get_viewport().set_input_as_handled()
		runner.retry()
		_show_segment(true)


func new_game() -> void:
	runner = Runner.new(content)
	runner.state.data.difficulty = saves.difficulty()
	runner.start()
	_arrive()


func load_game(slot: String) -> void:
	var save := saves.read(slot)
	if save.is_empty():
		return
	runner = Runner.new(content)
	runner.resume(save)
	_arrive()


func show_title(in_options := false) -> void:
	runner = null
	_testing = false
	var path: String = content.asset(content.game.get("screens", {}).get("title", ""))
	var title: Control = load(path).instantiate() if path != "" else Title.new()
	title.setup(content, saves)
	if title.has_signal("language_chosen"):
		title.languages = _languages
		title.opens_options = in_options
		title.language_chosen.connect(_choose_language)
	title.new_game.connect(new_game)
	title.load_game.connect(load_game)
	if title.has_signal("music_wanted"):
		title.music_wanted.connect(music.play)
	else:
		music.play("")
	_show(title)


## Starts at a segment, in the state that the shortest route there would leave. `changes` are effects.
func play_from(place: String, changes := {}) -> bool:
	var found := RouteBot.new(content).find(place)
	if found.is_empty():
		return false
	_testing = true
	var items := content.names("clue") + content.names("gift")
	for name: String in changes.get("give", []) + changes.get("take", []):
		if not name in items:
			printerr("There is no clue or gift called '%s'%s" % [name, Checks.Schema.suggest(name, items)])
	runner = Runner.new(content)
	runner.frames = found.snapshot.frames
	runner.state.data = found.snapshot.state.duplicate(true)
	runner.state.apply(changes)
	runner.resume({ frames = found.snapshot.frames, state = runner.state.data })
	_arrive()
	return true


func pause() -> void:
	if _pause != null:
		return
	_pause = PauseMenu.new()
	_pause.setup(content, saves, runner.state)
	_pause.resumed.connect(_unpause)
	_pause.restart.connect(func() -> void:
		_unpause()
		runner.retry()
		_arrive())
	_pause.can_skip = content.types[runner.type()].definition.get("can_fail", false)
	_pause.skip.connect(func() -> void:
		_unpause()
		_skip())
	_pause.to_title.connect(func() -> void:
		_unpause()
		show_title())
	_pause.save_game.connect(func(slot: String) -> void: _save(slot))
	_pause.load_game.connect(func(slot: String) -> void:
		_unpause()
		load_game(slot))
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_pause)


func open_handbook() -> void:
	if _handbook != null or _pause != null or (screen.has_method("can_open_handbook") and not screen.can_open_handbook()):
		return
	_handbook = Handbook.new()
	_handbook.setup(content, runner, screen)
	_handbook.closed.connect(_close_handbook)
	_handbook.travel.connect(func(room: String) -> void:
		_close_handbook()
		screen.travel(room))
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_handbook)


func _close_handbook() -> void:
	if _handbook == null:
		return
	_handbook.queue_free()
	_handbook = null
	screen.process_mode = Node.PROCESS_MODE_INHERIT


## What is on the screen now, or null where nothing is drawn.
func _screenshot() -> Image:
	return get_viewport().get_texture().get_image() if DisplayServer.get_name() != "headless" else null


## Asks for a note about a screenshot. Both are kept in user://feedback/<game>.
func open_feedback(picture: Image) -> void:
	if _tool != null or screen == null:
		return
	var window := FeedbackWindow.new()
	window.setup(content, picture, _whereabouts())
	window.saved.connect(func(file: String) -> void:
		_close_tool()
		notice("Feedback saved in " + file))
	_open_tool(window)


## Everything about this moment that helps to find it again.
func _whereabouts() -> Dictionary:
	var out := { version = str(ProjectSettings.get_setting("application/config/version", "")) }
	if runner == null or runner.is_over():
		return out
	var data: Dictionary = runner.state.data
	var graph := runner.graph()
	out.merge({ place = "%s:%s" % [graph.trim_prefix(content.root + "/"), runner.segment_id()], segment = runner.segment_id(),
			type = runner.type(), title = content.data(graph).get("title", ""), chapter = data.chapter, protagonist = runner.state.player(),
			difficulty = data.difficulty, flags = data.flags.keys(), clues = runner.state.belongings("clues").keys(), counts = data.counts,
			inside = runner.snapshot.get("inside", {}) }, true)
	return out


## Lists every scene of the story, to jump to.
func open_scenes() -> void:
	if _tool != null or screen == null or content.game.is_empty():
		return
	if _scenes == null or _scenes.content != content:
		_scenes = SceneList.new(content)
	var window := SceneMenu.new()
	window.setup(_scenes, runner if runner != null and not runner.is_over() else null)
	window.chosen.connect(jump)
	_open_tool(window)


## Goes straight to a scene. `start` is { frames, state }, as SceneList gives it.
func jump(start: Dictionary) -> void:
	_close_tool()
	if _pause != null:
		_pause.queue_free()
		_pause = null
	var to: Dictionary = start.frames[-1]
	_testing = true
	runner = Runner.new(content)
	runner.resume(start)
	_arrive()
	if not runner.is_over() and runner.place() != to.graph + "/" + to.segment:
		notice("'%s' is skipped as things stand, so this is what comes next" % to.segment)


func _open_tool(window: ToolWindow) -> void:
	_tool = window
	window.closed.connect(_close_tool)
	_mouse_before = Input.mouse_mode  # first, because a screen that is held still lets go of the mouse
	for part: Node in [screen, _pause, _handbook]:
		if part != null:
			_halted[part] = part.process_mode
			part.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	window.open_over(self)


func _close_tool() -> void:
	if _tool == null:
		return
	_tool.hide()
	_tool.queue_free()
	_tool = null
	for part: Variant in _halted:
		if is_instance_valid(part):
			part.process_mode = _halted[part]
	_halted.clear()
	Input.mouse_mode = _mouse_before


## While testing, saving a file restarts the current segment with the change.
func _watch() -> void:
	if not OS.is_debug_build() or not FileAccess.file_exists(game_file if game_file != "" else Content.game_file()):
		return
	_stamp = Watcher.stamp(content.root)
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		if Watcher.stamp(content.root) != _stamp:
			reload())
	add_child(timer)


func reload() -> void:
	_stamp = Watcher.stamp(content.root)
	var fresh := Content.new()
	fresh.open(game_file)
	var checks := Checks.new(fresh)
	checks.run(WALK_SECONDS)
	if checks.errors().size() > 0:
		# Keep playing the old version until the mistake is mended.
		notice(Checks.describe(checks.errors()[0]))
		return
	fresh.translate(_language())
	content = fresh
	Look.use(content)
	_languages = content.languages()
	music.use(content)
	notice("Reloaded")
	if runner == null or runner.is_over():
		return
	_close_handbook()
	if _pause != null:
		_unpause()
	runner.content = fresh
	runner.state = Runner.State.new(fresh)
	runner.resume(runner.snapshot)
	_arrive()


## The language to play in: the player's choice, or else the computer's own if the game has it.
func _language() -> String:
	if Options.now.language != "":
		return Options.now.language
	for code: String in [OS.get_locale(), OS.get_locale_language()]:
		if _languages.has(code):
			return code
	return ""


func _choose_language(to: String) -> void:
	# The original may have no name of its own, but "" would mean that nothing was chosen.
	Options.now.language = to if to != "" else "original"
	saves.save_options()
	var fresh := Content.new()
	fresh.open(game_file)
	fresh.translate(_language())
	content = fresh
	music.use(content)
	show_title(true)


func _skip() -> void:
	runner.skip()
	_arrive()


## A line at the bottom of the screen, for whoever is testing.
func notice(text: String) -> void:
	if _notice != null:
		_notice.queue_free()
	_notice = Look.label(text, 16, Look.accent)
	Look.outline(_notice, 6)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 6)
	_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notice.z_index = 100
	add_child(_notice)
	var fade := _notice.create_tween()
	fade.tween_interval(4.0)
	fade.tween_property(_notice, "modulate:a", 0.0, 0.5)


func _unpause() -> void:
	_pause.queue_free()
	_pause = null
	screen.process_mode = Node.PROCESS_MODE_INHERIT
	if screen.has_method("show_keys"):
		screen.show_keys()  # the player may have changed them
	Look.focus_first(screen)


func _open(request: Dictionary) -> void:
	if request.is_empty() or not play_from(request.place, request.changes):
		if not request.is_empty():
			var place: String = request.place
			var ids: Array = content.data(place.get_base_dir()).get("segment", {}).keys()
			var why := "No route leads to '%s' in %s" % [place.get_file(), place.get_base_dir()]
			if not place.get_file() in ids:
				why = "There is no segment called '%s' in %s%s" % [place.get_file(), place.get_base_dir(), Checks.Schema.suggest(place.get_file(), ids)]
			printerr(why)
			notice.call_deferred(why)
		show_title()


## Shows wherever the runner is now.
func _arrive() -> void:
	if runner.error != "":
		_show_message(runner.error, show_title)
	elif runner.ending != "":
		if not _testing:
			saves.add_ending(runner.ending)
		_show_message(content.term("the_end"), show_title)
	else:
		if not _testing:
			_save(Saves.AUTO)
		_show_segment(false)


func _show_segment(stand_in: bool) -> void:
	var type := runner.type()
	var kind: Dictionary = content.types[type]
	# A game can replace the screen of any segment type.
	var path: String = content.asset(content.game.get("screens", {}).get(type, ""))
	if path == "" and kind.definition.has("scene"):
		path = kind.folder.path_join(kind.definition.scene)
	var segment: Segment = StandIn.new() if stand_in or path == "" else load(path).instantiate()
	segment.finished.connect(func(outcome: StringName, _score: Dictionary) -> void:
		# A segment that has already been left has no say any more.
		if screen == segment:
			var again := outcome == &"failed" and not runner.can_fail_forward()
			runner.finish(outcome)
			if again:
				_show_message.call_deferred(content.term("you_lost"), _arrive, "try_again", true)
			else:
				_arrive.call_deferred(), CONNECT_ONE_SHOT)
	if segment.has_signal("picked"):
		segment.picked.connect(func(index: int) -> void:
			runner.pick(index)
			_arrive.call_deferred(), CONNECT_ONE_SHOT)
	var ctx := SegmentContext.new(runner)
	ctx.checkpointed.connect(func() -> void:
		if screen == segment and not _testing:
			_save(Saves.AUTO))
	ctx.music_changed.connect(music.play)
	music.play(runner.state.data.music)
	ctx.moved.connect(func() -> void: _arrive.call_deferred())
	_show(segment)
	segment.begin(runner.segment(), ctx)


func _show(next: Control) -> void:
	var switching := screen != null
	if is_instance_valid(_shutter):
		_shutter.hide()
		_shutter.queue_free()
		_shutter = null
	_close_tool()
	_close_handbook()
	if screen != null:
		# Out at once, because a screen lets go of the mouse as it leaves, and the next one may want it.
		remove_child(screen)
		screen.queue_free()
	screen = next
	add_child(next)
	Look.fill(next)
	next.mouse_filter = MOUSE_FILTER_IGNORE
	if switching and Look.graphics and Look.response > 0 and not Options.now.calm:
		_shutter = preload("ui/shutter.gd").new()
		add_child(Look.fill(_shutter))
	else:
		Look.reveal(next)


func _show_message(text: String, after: Callable, button := "to_title", skippable := false) -> void:
	var page := Control.new()
	page.add_child(Look.backdrop())
	var list := Look.column(30)
	var words := Look.title(text, 40)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(words)
	list.add_child(Look.button(content.term(button), after))
	if skippable and Options.now.can_skip:
		list.add_child(Look.button(content.term("skip_part"), _skip))
	Look.centre(page, list)
	_show(page)
	Look.focus_first(list)


func _show_problems(problems: Array, request: Dictionary) -> void:
	var page := Control.new()
	page.add_child(Look.backdrop())
	var list := Look.column()
	list.add_child(Look.label(content.term("problems_found"), 30, Look.accent))
	for problem: Dictionary in problems.slice(0, 14):
		list.add_child(Look.label(Checks.describe(problem), 16))
		print(Checks.describe(problem))
	if problems.size() > 14:
		list.add_child(Look.label("... and %d more" % (problems.size() - 14), 16))
	if not content.game.is_empty():
		list.add_child(Look.button(content.term("play_anyway"), _open.bind(request)))
	Look.centre(page, list)
	_show(page)
	Look.focus_first(list)


func _save(slot: String) -> void:
	var title: String = content.data(runner.graph()).get("title", runner.graph().get_file().get_basename().capitalize())
	var error := saves.write(slot, runner.snapshot, "%s, %s" % [title, runner.segment_id().capitalize()])
	if error != OK:
		push_error("Could not save: " + error_string(error))


## Where to start, from the command line or the editor: { place, changes }, or {} for the title screen.
func _play_request() -> Dictionary:
	var given := {}
	var args := Array(OS.get_cmdline_user_args())
	if OS.has_feature("web") and OS.is_debug_build():
		# A test build takes them from its address: index.html?from=chapters/ch1/trial.toml:ballot
		for part: String in str(JavaScriptBridge.eval("location.search")).trim_prefix("?").split("&", false):
			args.append("--" + part.uri_decode())
	for arg: String in args:
		if arg.begins_with("--") and arg.contains("="):
			given[arg.trim_prefix("--").get_slice("=", 0)] = arg.get_slice("=", 1)
	if OS.has_feature("editor") and not given.has("from") and FileAccess.file_exists(REQUEST):
		# Only once, and only if it was just written.
		if Time.get_unix_time_from_system() - FileAccess.get_modified_time(REQUEST) < 60:
			var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(REQUEST))
			given = written if written is Dictionary else {}
		DirAccess.remove_absolute(REQUEST)
	if not given.has("from"):
		return {}
	var changes := {}
	for effect: String in ["give", "take", "set"]:
		if given.get(effect, "") != "":
			changes[effect] = Array(given[effect].replace(" ", "").split(",", false))
	return { place = content.root.path_join(given.from.replace(":", "/")), changes = changes }
