extends SceneTree
## Tests phase 2 without a display: rooms, walking, investigation, free time, gifts, the handbook and reloading.
## Run: godot --headless --path . --fixed-fps 60 -s tests/school_check.gd

const GAME := "res://sample_game/"
const CHAPTER := GAME + "chapters/ch1/chapter.toml"
const Handbook := preload("res://addons/trial_engine/ui/handbook.gd")
const Options := preload("res://addons/trial_engine/ui/options.gd")

var failures := 0
var passed := 0
var player: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(3)
	player = load("res://addons/trial_engine/player.tscn").instantiate()
	player.game_file = GAME + "game.toml"
	root.add_child(player)
	Options.reset()  # not whatever this computer's player has chosen
	player.saves.folder = "user://saves/school_check"
	await _frames(3)
	await _check_walking()
	await _check_investigation()
	await _check_free_time()
	await _check_protagonist()
	await _check_gift_machine()
	await _check_stand_in_room()
	await _check_reload()
	await _check_stick_and_mouse()
	player.queue_free()
	await _frames(2)
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "nothing is left behind")
	for name in (DirAccess.get_files_at("user://saves/school_check") if DirAccess.dir_exists_absolute("user://saves/school_check") else PackedStringArray()):
		DirAccess.remove_absolute("user://saves/school_check/" + name)
	DirAccess.remove_absolute("user://saves/school_check")
	print("%d passed, %d failed" % [passed, failures])
	quit(1 if failures else 0)


func check(good: bool, what: String) -> void:
	if good:
		passed += 1
	else:
		failures += 1
		print("FAILED: ", what)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _until(done: Callable, frames := 300) -> bool:
	for i in frames:
		if done.call():
			return true
		await process_frame
	return false


func _action(name: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = name
	event.pressed = pressed
	Input.parse_input_event(event)


func _press(name: String) -> void:
	_action(name, true)
	await _frames(2)
	_action(name, false)
	await _frames(2)


## Reads to the end of whatever conversation is open, picking the first choice.
func _read_through(walk: Control) -> void:
	for i in 200:
		if not is_instance_valid(walk) or walk.overlay == null or not walk.overlay.has_method("advance"):
			return
		if walk.overlay.choices().size() > 0:
			walk.overlay.choices()[0].pressed.emit()
		else:
			walk.overlay.advance()
		await process_frame


## Looks at a point from where the player stands.
func _look_at(walk: Control, point: Vector3) -> void:
	var to: Vector3 = point - walk.walker.camera.global_position
	walk.walker.yaw = atan2(-to.x, -to.z)
	walk.walker.pitch = atan2(to.y, Vector2(to.x, to.z).length())


func _thing(walk: Control, name: String) -> Dictionary:
	for thing: Dictionary in walk.room.things:
		if thing.name == name:
			return thing
	return {}


func _press_answer(walk: Control, text: String) -> void:
	for button: Button in walk.overlay.find_children("*", "Button", true, false):
		if button.text.begins_with(text):
			button.pressed.emit()
			return
	check(false, "there is an answer '%s'" % text)


func _go(walk: Control, exit: String, to: String) -> void:
	walk.use_named(exit)
	check(await _until(func() -> bool: return walk.room_name == to and walk.options().size() > 0), "%s leads to %s" % [exit, to])


func _check_walking() -> void:
	check(player.play_from(CHAPTER + "/investigation"), "the investigation opens")
	var walk: Control = player.screen
	await _frames(20)
	check(walk.room_name == "hall_2f", "it begins in the first room")
	check(walk.room.scene.get_child_count() > 10, "the room is the real scene, not a stand-in")
	# Walk to the library door with real input, then through it.
	var door := _thing(walk, "library")
	var target: Vector3 = (door.node as Node3D).global_position
	_look_at(walk, target + Vector3.UP * 1.5)
	var start: Vector3 = walk.walker.position
	_action("trial_forward", true)
	await _until(func() -> bool: return Vector2(walk.walker.position.x - target.x, walk.walker.position.z - target.z).length() < 0.6, 400)
	_action("trial_forward", false)
	await _frames(20)
	check(walk.walker.position.distance_to(start) > 2.0, "the player walks")
	_look_at(walk, walk.room.point_of(door))
	await _frames(3)
	check(walk._focused.get("name", "") == "library", "the door is in focus: %s" % [walk._focused.get("name")])
	var middle: Vector2 = walk._prompt.get_global_rect().get_center()
	check(walk._prompt.visible and absf(middle.x - walk.size.x / 2) < 5 and middle.y > walk.size.y / 2, "the prompt is below the middle of the screen: %s" % middle)
	await _press("trial_use")
	check(await _until(func() -> bool: return walk.room_name == "library" and not walk._busy), "using it opens the library")
	check(walk.walker.position.distance_to(walk.room.marker("hall_door").global_position) < 0.3, "the player arrives at the right door")
	await _frames(30)
	check(walk.walker.position.y > -0.1, "the player stands on the floor")
	# Walls hold.
	walk.walker.yaw = 0.0
	_action("trial_run", true)
	_action("trial_left", true)
	await _frames(240)
	_action("trial_left", false)
	_action("trial_run", false)
	check(absf(walk.walker.position.x) < 5.0 and absf(walk.walker.position.z) < 4.0, "walls keep the player in")


func _check_investigation() -> void:
	var walk: Control = player.screen
	check(walk.room.scene.find_child("tape").visible and not walk.room.scene.find_child("rug").visible, "the variant changes the room")
	check(not "odell" in walk.options(), "the dead are gone")
	# Mira is flat and turns to the player.
	var mira := _thing(walk, "mira")
	check(not mira.is_empty(), "Mira is in the library")
	var away: Vector3 = walk.walker.camera.global_position - mira.node.global_position
	await _frames(60)
	check((mira.node as Node3D).global_basis.z.dot(Vector3(away.x, 0, away.z).normalized()) > 0.9, "Mira faces the player")
	walk.use_named("clock")
	await _frames(3)
	check(walk.overlay != null and not walk.walker.active, "examining opens a conversation and holds the player")
	var before: Vector3 = walk.walker.camera.global_position
	await _frames(40)
	check(walk.walker.camera.global_position.distance_to(before) > 0.5, "the camera moves in close")
	await _read_through(walk)
	check(player.runner.state.has_item("stopped_clock"), "the clock gives its clue")
	check(walk.status_text().ends_with("1 / 3"), "progress is shown: " + walk.status_text())
	# Saved part way through: same room, same clues.
	var held: Dictionary = player.runner.snapshot.duplicate(true)
	check(held.has("inside") and held.inside.room == "library", "the save knows the room")
	player.runner.resume(held)
	player._arrive()
	await _frames(5)
	walk = player.screen
	check(walk.room_name == "library" and player.runner.state.has_item("stopped_clock"), "loading returns to the same room with the clue")
	check(player.runner.state.data.status.get("odell") == "dead", "effects of entering are kept, and not lost")
	# Hidden things are found once.
	walk.use_named("loose_book")
	check(player.runner.state.belongings("coins").get("amount", 0) >= 1 and not "loose_book" in walk.options(), "a loose book gives its coin once")
	walk.use_named("token_3")
	check(player.runner.state.data.unlocked.has("library/token_3"), "a token is collected")
	# The rest of the clues.
	await _go(walk, "door", "hall_2f")
	walk.use_named("jonas")
	await _read_through(walk)
	check(walk.overlay == null, "two of three clues is not enough")
	await _go(walk, "stairs", "greenhouse")
	check(not "umbrella" in walk.options(), "the umbrella needs the key first")
	await _go(walk, "door", "hall_2f")
	walk.use_named("key_hook")
	await _read_through(walk)
	check(walk.overlay != null and player.runner.segment_id() == "investigation", "with everything found, the player is asked")
	_press_answer(walk, player.content.term("keep_looking"))
	await _frames(2)
	await _go(walk, "stairs", "greenhouse")
	check("umbrella" in walk.options(), "the umbrella can be found now")
	walk.use_named("umbrella")
	await _read_through(walk)
	check(player.runner.state.has_item("wet_umbrella") and walk.overlay == null, "an optional clue is found, and nobody asks twice")
	# The handbook: map, travel and finishing.
	player.open_handbook()
	var book: Handbook = player._handbook
	await _frames(2)
	check(book.page == "map" and walk.open_rooms().size() == 3, "the map shows the rooms")
	book.show_page("clues")
	check(book._list.get_child_count() == 4, "four clues are listed")
	var stamped := func() -> int: return book._list.get_children().filter(func(entry: Node) -> bool: return entry.has_node("New")).size()
	check(stamped.call() == 4 and player.runner.state.data.read.size() == 1, "clues not looked at are stamped new, and showing the first reads it")
	book.show_page("clues")
	check(stamped.call() == 3, "a clue that has been looked at is new no longer")
	await _check_long_card(book)
	book.show_page("people")
	check(book._list.get_child_count() >= 1, "people are listed once met")
	book.travel.emit("library")
	check(player._handbook == null and await _until(func() -> bool: return walk.room_name == "library" and not walk._busy), "the map takes the player there")
	walk.extra_action()[1].call()
	await _frames(4)
	check(player.runner.segment_id() == "prepare", "finishing moves the story on")


## A card too long for its panel is read with the keys that move along the list, or with the right stick.
func _check_long_card(book: Handbook) -> void:
	var first: Button = book._list.get_child(0)
	var focused := func() -> Control: return root.gui_get_focus_owner()
	await _frames(2)
	await _tap(KEY_DOWN)
	check(focused.call() == book._list.get_child(1), "Down moves to the next clue when the card fits")
	await _tap(KEY_UP)
	check(focused.call() == first, "and Up moves back")
	book._show_detail("Long", ["Words to read. ".repeat(130)], null)
	await _frames(3)
	var bar := book._card.get_v_scroll_bar()
	var end := bar.max_value - bar.page
	await _tap(KEY_DOWN)
	check(end > Handbook.SCROLL_STEP and book._card.scroll_vertical == int(Handbook.SCROLL_STEP) and focused.call() == first, "Down scrolls a long card and stays on its clue")
	await _tap(KEY_UP)
	check(book._card.scroll_vertical == 0 and focused.call() == first, "Up scrolls it back")
	for tap in ceili(end / Handbook.SCROLL_STEP):
		await _tap(KEY_DOWN)
	check(book._card.scroll_vertical == roundi(end) and focused.call() == first, "Down reaches the end of a long card")
	await _tap(KEY_DOWN)
	check(focused.call() == book._list.get_child(1) and book._card.scroll_vertical == 0, "then moves on, and the next card starts at its top")
	book._show_detail("Long", ["Words to read. ".repeat(130)], null)
	await _frames(3)
	await _push_stick(1.0)
	check(book._card.scroll_vertical == roundi(end) and focused.call() == book._list.get_child(1), "the right stick scrolls a long card and stays on its clue")
	await _push_stick(-1.0)
	check(book._card.scroll_vertical == 0, "and scrolls it back")


func _tap(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		Input.parse_input_event(key)
		await _frames(2)


func _push_stick(way: float) -> void:
	for amount: float in [way, 0.0]:
		var push := InputEventJoypadMotion.new()
		push.axis = JOY_AXIS_RIGHT_Y
		push.axis_value = amount
		Input.parse_input_event(push)
		await _frames(120 if amount != 0.0 else 2)


func _check_free_time() -> void:
	player.play_from(CHAPTER + "/first_day", { give = ["ships_log", "tin_whistle"] })
	var walk: Control = player.screen
	await _frames(5)
	check(walk.slots_left() == 2, "two slots to spend")
	await _go(walk, "library", "library")
	var state: RefCounted = player.runner.state
	# Talking is free.
	walk.use_named("mira")
	await _frames(1)
	_press_answer(walk, player.content.term("talk"))
	await _frames(1)
	await _read_through(walk)
	check(walk.slots_left() == 2 and state.belongings("bonds").get("mira", 0) == 1, "talking is free, and kindness counts")
	# Gifts: one each day, and tastes matter.
	check(walk.taste_of("mira", "ships_log") == "loves" and walk.taste_of("mira", "green_tea") == "likes" and walk.taste_of("mira", "tin_whistle") == "dislikes" and walk.taste_of("cass", "tin_whistle") == "neutral", "tastes come from names and tags")
	walk.use_named("mira")
	await _frames(1)
	_press_answer(walk, player.content.term("give_gift"))
	await _frames(1)
	_press_answer(walk, "Ship's Log")
	await _frames(1)
	check(state.belongings("bonds").mira == 4 and not state.has_item("ships_log"), "a loved gift strengthens the bond")
	walk.use_named("mira")
	await _frames(1)
	check(not walk.overlay.find_children("*", "Button", true, false).any(func(button: Button) -> bool: return button.text == player.content.term("give_gift")), "one gift a day")
	# Spending time plays the next event.
	_press_answer(walk, player.content.term("spend_time"))
	await _frames(1)
	check(walk.overlay != null and walk.overlay.has_method("advance"), "a bond event plays")
	await _read_through(walk)
	check(walk.slots_left() == 1 and state.bond_events("mira").has("quiet_please"), "the event is done and a slot is gone")
	# The second event waits for chapter 2, so this is only a quiet hour.
	walk.spend_time(_thing(walk, "mira"))
	await _frames(2)
	check(not state.bond_events("mira").has("lost_page"), "a later event waits for its condition")
	check(walk.slots_left() == 0 and walk.overlay != null, "with no time left, the day ends")
	# A save made now still ends the day.
	player.runner.resume(player.runner.snapshot.duplicate(true))
	player._arrive()
	await _frames(5)
	walk = player.screen
	check(walk.slots_left() == 0 and walk.overlay != null, "loading does not give the time back")
	_press_answer(walk, player.content.term("next"))
	await _frames(3)
	check(player.runner.segment_id() == "discovery" and player.screen._playing, "the discovery follows, and plays")
	check(await _until(func() -> bool: return player.runner.segment_id() == "investigation", 700), "the film ends by itself")
	# The reward comes with the last event.
	var ready: RefCounted = player.runner.state
	for id: String in ["quiet_please", "lost_page", "night_shift", "what_she_saw"]:
		ready.bond_events("mira")[id] = true
	player.play_from(CHAPTER + "/first_day")
	await _frames(3)
	for id: String in ["quiet_please", "lost_page", "night_shift", "what_she_saw"]:
		player.runner.state.bond_events("mira")[id] = true
	player.screen._reward("mira")
	check(player.runner.state.has_item("pressed_flower") and player.runner.state.belongings("skills").has("steady_hands"), "the last event brings a reward")


func _check_protagonist() -> void:
	check(player.play_from(GAME + "chapters/ch2/chapter.toml/evening"), "the evening opens")
	var walk: Control = player.screen
	await _frames(5)
	check(player.runner.state.player() == "jonas" and "wren" in walk.options(), "Jonas is played, and Wren is one of the others")
	check(player.runner.state.look("time.night", ""), "it is night")
	await _go(walk, "library", "library")
	check(not "jonas" in walk.options() and "mira" in walk.options(), "nobody meets themselves")


func _check_gift_machine() -> void:
	player.play_from(CHAPTER + "/first_day")
	var walk: Control = player.screen
	await _frames(5)
	var at: Vector3 = walk.walker.position
	walk.use_named("gift_machine")
	await _frames(4)
	var machine: Control = player.screen
	check(machine.has_method("try_once") and player.runner.frames.size() == 3, "the machine opens as its own graph")
	check(machine.prizes().size() == 2, "only gifts marked for the machine come out")
	machine.try_once()
	var state: RefCounted = player.runner.state
	check(state.belongings("coins").amount == 2 and state.belongings("gifts").size() == 1, "a coin becomes a gift")
	# A save made inside the machine comes back to the machine, and then to the hall.
	player.runner.resume(player.runner.snapshot.duplicate(true))
	player._arrive()
	await _frames(3)
	check(player.runner.segment_id() == "machine" and player.runner.state.belongings("coins").amount == 2, "a save inside the machine works")
	player.screen.finished.emit("done", {})
	await _frames(5)
	walk = player.screen
	check(player.runner.segment_id() == "first_day" and walk.walker.position.distance_to(at) < 0.2, "leaving returns to the same spot")
	check(player.runner.state.belongings("gifts").size() == 1, "the gift is kept")
	player.runner.retry()
	player._arrive()
	await _frames(3)
	check(player.runner.state.belongings("gifts").is_empty() and player.runner.state.belongings("coins").amount == 3, "starting the day again takes it all back")


func _check_stand_in_room() -> void:
	# A room without a scene still works: everything in the data has its place.
	var text := FileAccess.get_file_as_string(GAME + "rooms/library.toml").replace("library.tscn", "not_built_yet.tscn")
	var whole: RefCounted = player.content
	var content: RefCounted = whole.get_script().new()
	content.open(GAME + "game.toml", { GAME + "rooms/library.toml": text })
	player.content = content
	player.play_from(CHAPTER + "/investigation")
	var walk: Control = player.screen
	await _frames(5)
	await _go(walk, "library", "library")
	for name: String in ["door", "clock", "mira", "loose_book"]:
		check(name in walk.options(), "the stand-in room has " + name)
	check(_thing(walk, "clock").node.global_position.distance_to(_thing(walk, "loose_book").node.global_position) > 1.0, "things are spread out")
	walk.use_named("clock")
	await _read_through(walk)
	check(player.runner.state.has_item("stopped_clock"), "and can be used")
	player.content = whole


func _check_reload() -> void:
	player.play_from(CHAPTER + "/investigation")
	await _frames(5)
	var walk: Control = player.screen
	await _go(walk, "library", "library")
	walk.use_named("clock")
	await _read_through(walk)
	player.reload()
	await _frames(5)
	check(player.screen != walk and player.screen.room_name == "library" and player.runner.state.has_item("stopped_clock"), "a reload carries on in the same place")


func _check_stick_and_mouse() -> void:
	var walk: Control = player.screen
	var yaw: float = walk.walker.yaw
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_RIGHT_X
	event.axis_value = 1.0
	Input.parse_input_event(event)
	await _frames(30)
	event = event.duplicate()
	event.axis_value = 0.0
	Input.parse_input_event(event)
	check(walk.walker.yaw < yaw - 0.8, "the stick looks around")
	var at: Vector3 = walk.walker.position
	event = InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_Y
	event.axis_value = 1.0
	Input.parse_input_event(event)
	await _frames(20)
	event = event.duplicate()
	event.axis_value = 0.0
	Input.parse_input_event(event)
	check(walk.walker.position.distance_to(at) > 0.2, "the stick walks")
	player.pause()
	await _frames(2)
	at = walk.walker.position
	_action("trial_forward", true)
	await _frames(20)
	_action("trial_forward", false)
	check(walk.walker.position.distance_to(at) < 0.01, "nothing moves while paused")
	player._unpause()
	# Tab opens the handbook even where there are buttons for it to move between.
	player.play_from(GAME + "chapters/ch1/trial.toml/ballot")
	for times in 2:
		await _frames(3)
		for pressed: bool in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_TAB
			key.physical_keycode = KEY_TAB
			key.pressed = pressed
			Input.parse_input_event(key)
			await _frames(2)
		check((player._handbook != null) == (times == 0), "Tab opens the handbook, and closes it again")
