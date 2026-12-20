extends SceneTree
## Saves 1280 x 720 captures of the built-in look, from the sample case, for review: the title screen,
## dialogue, a debate, a minigame title card, the four cut-ins and the handbook, then a few other screens.
## Run with a window, from the repository root:
##   godot --path . --resolution 1280x720 -s tools/capture_ui.gd
## Pictures go to docs/ui-review/print-look/, or to the folder given after `--`, as in `-- /tmp/shots`.

const GAME := "res://sample_game/"
const CHAPTER := GAME + "chapters/ch1/chapter.toml/"
const TRIAL := GAME + "chapters/ch1/trial.toml/"
const SIZE := Vector2i(1280, 720)
const Options := preload("res://addons/trial_engine/ui/options.gd")

var player: Control
var folder := "res://docs/ui-review/print-look/"
var saved: Array[String] = []


func _initialize() -> void:
	var asked := OS.get_cmdline_user_args()
	if asked.size() > 0:
		folder = asked[0].trim_suffix("/") + "/"
	_run.call_deferred()


func _run() -> void:
	seed(3)
	root.size = SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	player = load("res://addons/trial_engine/player.tscn").instantiate()
	player.game_file = GAME + "game.toml"
	root.add_child(player)
	Options.reset()  # not whatever this computer's player has chosen
	player.saves.folder = "user://saves/capture_ui"
	await _seconds(1.5)
	await _title()
	player.Look.transitions = false
	await _dialogue()
	await _debate()
	player.Look.transitions = true
	await _cut_ins()
	player.Look.transitions = false
	await _handbook()
	await _others()
	print("saved %d captures: %s" % [saved.size(), ", ".join(saved)])
	player.queue_free()
	await _frames(3)
	quit()


func _title() -> void:
	await _shot("title-press")
	await _key(KEY_ENTER)
	await _seconds(1.2)
	await _shot("title")


func _dialogue() -> void:
	_open(TRIAL + "opening")
	var scene: Control = player.screen
	await _seconds(0.5)
	# Past the narration, to the first speaker.
	while not scene._name.visible:
		scene.advance()
		await _seconds(0.2)
	await _until(func() -> bool: return not scene._typing, 600)
	await _seconds(1.5)  # the camera settles on the speaker
	await _shot("dialogue")


func _debate() -> void:
	_open(TRIAL + "time_of_death")
	var debate: Control = player.screen
	# The fourth beat has a target, a phrase to agree with and noise, all at once.
	await _until(func() -> bool: return _flying(debate, 3) and debate.flying.size() >= 3 \
			and _statement(debate, 3).text.age > _statement(debate, 3).text.lifetime * 0.42, 3000)
	debate.reticle.at = _point_at(debate, _statement(debate, 3), "a")
	debate.reticle.over_target = true
	await _frames(2)
	await _shot("debate")


func _cut_ins() -> void:
	# The title card, part way in.
	_open(TRIAL + "time_of_death")
	var debate: Control = player.screen
	await _frames(1)
	var title: Control = debate.get_child(-1)
	await _until(func() -> bool: return not is_instance_valid(title) or title.elapsed > 0.62, 400)
	await _shot("title-card-debate")
	await _until(func() -> bool: return not debate.introducing, 200)
	# Rebut: the right clue at a weak point.
	await _until(func() -> bool: return _flying(debate, 0), 600)
	_load(debate, "stopped_clock")
	debate.land(_statement(debate, 0), "a")
	await _card(debate, "cut-in-rebut")
	# Lie: the third statement, answered with a lie.
	_open(TRIAL + "time_of_death")
	debate = player.screen
	await _until(func() -> bool: return not debate.introducing and _flying(debate, 2), 3000)
	_load(debate, "chime_log")
	debate.lying = true
	debate.land(_statement(debate, 2), "a")
	await _card(debate, "cut-in-lie")
	# Agree: take a phrase from the fourth statement and fire it at the fifth.
	_open(TRIAL + "time_of_death")
	debate = player.screen
	await _until(func() -> bool: return not debate.introducing and _flying(debate, 3) and _flying(debate, 4), 4000)
	debate.absorb_phrase(_statement(debate, 3), "a")
	debate.land(_statement(debate, 4), "a")
	await _card(debate, "cut-in-agree")
	# Solved: a minigame without a caption of its own.
	_open(TRIAL + "what_jammed_it")
	var word: Control = player.screen
	await _until(func() -> bool: return not word.introducing, 300)
	while not word.wanted().is_empty():
		word.spell(word.wanted()[0])
	await _card(word, "cut-in-solved")


## Waits for the cut-in to be part way through, then saves it.
func _card(game: Control, name: String) -> void:
	await _until(func() -> bool: return game.get_child_count() > 0 and game.get_child(-1).get("closing") == true, 200)
	var card: Control = game.get_child(-1)
	await _until(func() -> bool: return not is_instance_valid(card) or card.elapsed > 0.62, 400)
	await _shot(name)
	await _seconds(1.5)


func _handbook() -> void:
	_open(CHAPTER + "investigation", { give = ["stopped_clock", "chime_log", "library_key", "wet_umbrella"] })
	await _seconds(1.5)
	# Everyone met, so that the people page has the dead to show.
	for name: String in player.content.names("character"):
		player.runner.state.data.met[name] = true
	player.open_handbook()
	await _frames(2)
	player._handbook.show_page("clues")
	await _seconds(0.8)
	await _shot("handbook")
	player._handbook.show_page("people")
	await _frames(2)
	for button: Node in player._handbook._list.get_children():
		if button is Button and button.text.begins_with("Odell"):
			button.grab_focus()
	await _seconds(0.8)
	await _shot("handbook-people")
	player._close_handbook()


## Screens that share the look, for a broader check: a question, the duel, the vote and the options.
func _others() -> void:
	_open(TRIAL + "reason")
	await _seconds(1.5)
	await _shot("extra-choice")
	_open(TRIAL + "cover_duel")
	await _seconds(2.5)
	await _shot("extra-duel")
	_open(TRIAL + "ballot")
	await _seconds(1.5)
	player.screen.choose("cass")
	await _until(func() -> bool: return player.screen._prompt.text.contains(":"), 400)
	await _seconds(0.5)
	await _shot("extra-vote")
	await _seconds(1.5)
	_open(CHAPTER + "investigation")
	await _seconds(1.5)
	player.pause()
	await _seconds(0.6)
	await _shot("extra-pause")
	player._unpause()
	await _seconds(0.6)
	await _shot("extra-room")


func _open(place: String, changes := {}) -> void:
	if not player.play_from(place, changes):
		printerr("cannot open ", place)


func _flying(debate: Control, index: int) -> bool:
	return not _statement(debate, index).is_empty()


func _statement(debate: Control, index: int) -> Dictionary:
	for statement: Dictionary in debate.flying:
		if statement.index == index and not statement.text.broken:
			return statement
	return {}


## Where a target phrase is on screen.
func _point_at(debate: Control, statement: Dictionary, target: String) -> Vector2:
	for area: Dictionary in statement.text.areas:
		if area.target == target:
			var middle: Vector2 = area.rect.get_center()
			var at: Vector3 = statement.text.to_global(Vector3(middle.x, middle.y, 0))
			return debate._camera.unproject_position(at)
	return root.size / 2.0


func _load(debate: Control, clue: String) -> void:
	for i in debate.ammo.size():
		if debate.ammo[i].clue == clue:
			debate.loaded = i
			debate.show_ammo()


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame


func _seconds(time: float) -> void:
	await create_timer(time).timeout


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _until(done: Callable, frames := 2500) -> bool:
	for i in frames:
		if done.call():
			return true
		await process_frame
	return false


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.get_size() != SIZE:
		image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	image.save_png(ProjectSettings.globalize_path(folder + name + ".png"))
	saved.append(name)
