extends Control
## Plays a game: title screen, one segment after another, saving, and endings. This is the main scene.
##
## To start part way through, from the command line:
##   godot --path . -- --from=chapters/ch1/trial.toml:ballot --give=wet_umbrella --set=knew_it_was_jammed
## F2 swaps the current segment for its stand-in, so that any part can be skipped while testing.

const Content := preload("content/content.gd")
const Checks := preload("content/checks.gd")
const Runner := preload("flow/runner.gd")
const RouteBot := preload("flow/route_bot.gd")
const Saves := preload("state/saves.gd")
const Look := preload("ui/look.gd")
const Title := preload("ui/title.gd")
const PauseMenu := preload("ui/pause_menu.gd")
const StandIn := preload("segments/stand_in.gd")

## The editor writes this file to say where to start.
const REQUEST := "user://trial_engine_play_from.json"

## Set before adding this scene to play another game than the project's own.
var game_file := ""
var content: Content
var runner: Runner
var saves: Saves
## Whatever fills the screen now: the title, a segment, or an ending.
var screen: Control

var _pause: PauseMenu
var _testing := false  # started part way through, so the player's own saves are left alone


func _ready() -> void:
	Look.fill(self)
	get_tree().auto_accept_quit = true
	content = Content.new()
	content.open(game_file)
	saves = Saves.new(content)
	var request := _play_request()
	if OS.is_debug_build() and not content.files.is_empty() and content.files.values()[0].has("lines"):
		var checks := Checks.new(content)
		checks.run()
		if checks.errors().size() > 0:
			_show_problems(checks.errors(), request)
			return
	if not content.problems.is_empty():
		_show_problems(content.problems, request)
		return
	_open(request)


func _unhandled_input(event: InputEvent) -> void:
	if not screen is Segment or not event.is_pressed() or event.is_echo():
		return
	if (event is InputEventKey and event.keycode == KEY_ESCAPE) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START):
		get_viewport().set_input_as_handled()
		pause()
	elif OS.is_debug_build() and event is InputEventKey and event.keycode == KEY_F2 and not screen is StandIn:
		get_viewport().set_input_as_handled()
		runner.retry()
		_show_segment(true)


func new_game() -> void:
	runner = Runner.new(content)
	runner.start()
	_arrive()


func load_game(slot: String) -> void:
	var save := saves.read(slot)
	if save.is_empty():
		return
	runner = Runner.new(content)
	runner.resume(save)
	_arrive()


func show_title() -> void:
	runner = null
	_testing = false
	var path: String = content.asset(content.game.get("screens", {}).get("title", ""))
	var title: Control = load(path).instantiate() if path != "" else Title.new()
	title.setup(content, saves)
	title.new_game.connect(new_game)
	title.load_game.connect(load_game)
	_show(title)


## Starts at a segment, in the state that the shortest route there would leave. `changes` are effects.
func play_from(place: String, changes := {}) -> bool:
	var found := RouteBot.new(content).find(place)
	if found.is_empty():
		return false
	_testing = true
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
	_pause.setup(content, saves)
	_pause.resumed.connect(_unpause)
	_pause.restart.connect(func() -> void:
		_unpause()
		runner.retry()
		_arrive())
	_pause.to_title.connect(func() -> void:
		_unpause()
		show_title())
	_pause.save_game.connect(func(slot: String) -> void: _save(slot))
	_pause.load_game.connect(func(slot: String) -> void:
		_unpause()
		load_game(slot))
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_pause)


func _unpause() -> void:
	_pause.queue_free()
	_pause = null
	screen.process_mode = Node.PROCESS_MODE_INHERIT
	Look.focus_first(screen)


func _open(request: Dictionary) -> void:
	if request.is_empty() or not play_from(request.place, request.changes):
		if not request.is_empty():
			push_error("No route leads to %s" % request.place)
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
			runner.finish(outcome)
			_arrive.call_deferred(), CONNECT_ONE_SHOT)
	if segment is StandIn:
		segment.picked.connect(func(index: int) -> void:
			runner.pick(index)
			_arrive.call_deferred(), CONNECT_ONE_SHOT)
	_show(segment)
	segment.begin(runner.segment(), SegmentContext.new(runner))


func _show(next: Control) -> void:
	if screen != null:
		screen.queue_free()
	screen = next
	add_child(next)
	Look.fill(next)
	next.modulate.a = 0.0
	next.create_tween().tween_property(next, "modulate:a", 1.0, 0.2)


func _show_message(text: String, after: Callable) -> void:
	var page := Control.new()
	page.add_child(Look.backdrop())
	var list := Look.column(30)
	var words := Look.label(text, 40, Look.ACCENT)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(words)
	list.add_child(Look.button(content.term("to_title"), after))
	Look.centre(page, list)
	_show(page)
	Look.focus_first(list)


func _show_problems(problems: Array, request: Dictionary) -> void:
	var page := Control.new()
	page.add_child(Look.backdrop())
	var list := Look.column()
	list.add_child(Look.label(content.term("problems_found"), 30, Look.ACCENT))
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
	for arg in OS.get_cmdline_user_args():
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
