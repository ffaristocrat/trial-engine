extends Segment
## What `explore` and `free_time` share: walking through rooms, examining things, talking to people,
## and coming back to the same spot after a save or another graph.

const Look := preload("../ui/look.gd")
const Controls := preload("../ui/controls.gd")
const Walker := preload("walker.gd")
const RoomView := preload("room_view.gd")
const WorldRules := preload("../segments/world_rules.gd")
const SceneSegment := preload("../segments/scene/scene.gd")

const FADE := 0.18
const EXAMINE_DISTANCE := 0.9
const TALK_DISTANCE := 1.4

var walker := Walker.new()
var room: RoomView
var room_name := ""
var ctx: SegmentContext  # finds names from the world file
var config := {}
var world := {}
## Whatever is open over the room: a conversation, a question, or nothing.
var overlay: Control

var _segment_ctx: SegmentContext  # finds names from the segment's own file
var _rooms: Array = []
var _focused := {}
var _busy := false  # between rooms
var _over := false
var _using_pad := false
var _requested := {}  # room scenes loading in the background
var _prompt := Look.label("", 22)
var _dot := Look.label("·", 30)
var _title := Look.label("", 22, Look.accent)
var _status := Look.label("", 18)
var _toast := Look.label("", 22)
var _toast_for := 0.0
var _cover := ColorRect.new()


func begin(of_config: Dictionary, of_ctx: SegmentContext) -> void:
	Controls.setup()
	config = of_config
	_segment_ctx = of_ctx
	var path: String = of_ctx.content.find("world", config[of_ctx.content.segment_type(config)], of_ctx.graph)
	world = of_ctx.content.data(path)
	ctx = of_ctx.beside(path)
	_rooms = WorldRules.rooms(config, world)
	_build_screen()
	add_child(walker)
	walker.camera.make_current()
	var inside := of_ctx.inside()
	_carry_on(inside)
	if inside.has("room") and inside.room in _rooms:
		_open_room(inside.room, "")
		walker.place(Transform3D(Basis(Vector3.UP, inside.yaw), inside.at))
	else:
		_open_room(_rooms[0], "")
	_hold_mouse(true)
	_enter_room.call_deferred()
	if not inside.is_empty():
		# A save may have been made just before the last question was answered.
		(func() -> void:
			if overlay == null:
				after_use()).call_deferred()


## For subclasses: what the corner of the screen says.
func status_text() -> String:
	return ""


## For subclasses: takes back what `progress` gave.
func _carry_on(_inside: Dictionary) -> void:
	pass


## For subclasses: anything that a save must keep, besides the room and position.
func progress() -> Dictionary:
	return {}


## For subclasses: called after every conversation or find. May finish the segment.
func after_use() -> void:
	pass


## For subclasses: what talking to someone does. The default plays their `talk` scene.
func use_person(thing: Dictionary) -> void:
	play_thing(thing, "talk")


## The rooms the player can go to straight from the map: those already seen in this story.
func open_rooms() -> Array:
	return _rooms.filter(func(name: String) -> bool: return ctx.state().data.visited.has("room/" + name))


func travel(to: String) -> void:
	if to in _rooms and to != room_name and not _busy:
		_go(to, "")


func can_open_handbook() -> bool:
	return overlay == null and not _busy and not _over


## Everything that can be used in this room now, for tests and automatic play.
func options() -> Array:
	if overlay != null or _busy or _over:
		return []
	return room.things.filter(_is_open).map(func(thing: Dictionary) -> String: return thing.name)


func use_named(title: String) -> void:
	for thing in room.things:
		if thing.name == title and _is_open(thing):
			use(thing)
			return


func use(thing: Dictionary) -> void:
	var data: Dictionary = thing.data
	if thing.kind == "exit":
		if not data.to in _rooms or not ctx.is_open(data):
			toast(ctx.content.term("locked"))
		else:
			_go(data.to, data.get("at", ""))
	elif thing.kind == "cast":
		use_person(thing)
	elif data.has("knock"):
		_mark(thing)
		ctx.apply(data.knock)
		toast(ctx.content.term("found_coins") % data.knock.coins if data.knock.has("coins") else ctx.content.term("found_something"))
		keep()
	elif data.has("collect"):
		_mark(thing)
		ctx.apply({ unlock = "%s/%s" % [room_name, thing.name] })
		toast(ctx.content.term("found_token"))
		keep()
	elif data.has("play"):
		_over = true
		_segment_ctx.play_graph(data.play, _inside())
	else:
		play_thing(thing, "scene")


## Plays the scene of a thing or person, close up.
func play_thing(thing: Dictionary, key: String) -> void:
	_mark(thing)
	if not thing.data.has(key):
		_finish_thing(thing)
		return
	play_scene(thing.data[key], thing, func() -> void: _finish_thing(thing))


func play_scene(title: String, thing: Dictionary, then: Callable) -> void:
	walker.look_close(room.point_of(thing), TALK_DISTANCE if thing.kind == "cast" else EXAMINE_DISTANCE)
	_play(title, [thing.name] if thing.kind == "cast" else [], then)


## Shows something over the room, which waits until `close` is called.
func open(node: Control) -> void:
	overlay = node
	walker.active = false
	_hold_mouse(false)
	add_child(node)
	Look.fill(node)
	if node is Segment:
		# A conversation reads clicks itself.
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE


func close() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null
	walker.active = true
	walker.look_away()
	_hold_mouse(true)
	_show_status()


## Offers a list of [text, callable] with a line of text above. Picking one closes it first.
func ask(text: String, answers: Array) -> void:
	var page := Control.new()
	var box := Look.panel()
	var list := Look.column(10)
	var words := Look.label(text, 24)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(words)
	for answer: Array in answers:
		list.add_child(Look.button(answer[0], func() -> void:
			if overlay == page:
				close()
				answer[1].call()))
	box.add_child(list)
	# To the right of the middle, so that whoever is being spoken to stays in view.
	var side := CenterContainer.new()
	page.add_child(Look.fill(side))
	side.anchor_left = 0.5
	side.add_child(box)
	open(page)
	Look.focus_first(list)


func toast(text: String) -> void:
	_toast.text = text
	_toast_for = 2.5


## Saves the player's place in the room, and everything found so far.
func keep() -> void:
	_show_status()
	if not _over:
		ctx.checkpoint(_inside())


func finish(outcome: String) -> void:
	if not _over:
		_over = true
		_hold_mouse(false)
		finished.emit(outcome, {})


func _inside() -> Dictionary:
	return { room = room_name, at = walker.position, yaw = walker.yaw }.merged(progress())


func _finish_thing(thing: Dictionary) -> void:
	if thing.data.has("outcome"):
		finish(thing.data.outcome)
		return
	_rebuild_if_changed()
	keep()
	after_use()


func _play(title: String, in_view: Array, then: Callable) -> void:
	var scene: SceneSegment = preload("../segments/scene/scene.tscn").instantiate()
	scene.over_room = true
	scene.in_view = in_view + [ctx.player()]
	open(scene)
	scene.finished.connect(func(_outcome: StringName, _score: Dictionary) -> void:
		close()
		then.call(), CONNECT_ONE_SHOT)
	scene.begin({ scene = title }, ctx)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		_using_pad = true
	elif event is InputEventKey or event is InputEventMouse:
		_using_pad = false


func _unhandled_input(event: InputEvent) -> void:
	if overlay != null or _busy or _over:
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# A browser lets go of the mouse by itself, so a click takes it back.
		_hold_mouse(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("trial_use") and not event.is_echo() and not _focused.is_empty():
		get_viewport().set_input_as_handled()
		use(_focused)


func _process(delta: float) -> void:
	_toast_for -= delta
	_toast.visible = _toast_for > 0.0
	if room == null:
		return
	room.face(walker.camera, delta)
	var free := overlay == null and not _busy and not _over
	_focused = room.focus(walker.camera, walker, _is_open, walker.rooted) if free else {}
	_prompt.visible = not _focused.is_empty()
	_dot.visible = free
	if _prompt.visible:
		_prompt.text = "[%s]  %s" % [Controls.name_of(ctx.content, "trial_use", _using_pad), _prompt_for(_focused)]


func _notification(what: int) -> void:
	# The pause menu and handbook switch this segment off while they are open.
	if what == NOTIFICATION_DISABLED:
		_hold_mouse(false)
	elif what == NOTIFICATION_ENABLED and overlay == null and not _over:
		_hold_mouse(true)
	elif what == NOTIFICATION_EXIT_TREE:
		_hold_mouse(false)


func _hold_mouse(held: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if held else Input.MOUSE_MODE_VISIBLE


func _is_open(thing: Dictionary) -> bool:
	if thing.kind == "exit":
		return thing.data.to in _rooms
	# Coins and tokens are there only once.
	if (thing.data.has("knock") or thing.data.has("collect")) and ctx.state().data.unlocked.has("%s/%s" % [room_name, thing.name]):
		return false
	var does := ["scene", "knock", "collect", "play", "outcome"].any(func(key: String) -> bool: return thing.data.has(key))
	return (thing.kind == "cast" or does) and ctx.is_open(thing.data)


func _mark(thing: Dictionary) -> void:
	_segment_ctx.mark("%s.%s" % [room_name, thing.name])
	if thing.data.has("knock"):
		ctx.apply({ unlock = "%s/%s" % [room_name, thing.name] })


func _prompt_for(thing: Dictionary) -> String:
	var content := ctx.content
	match thing.kind:
		"exit":
			return "%s: %s" % [content.term("go_to"), content.get_named("room", thing.data.to, ctx.from).get("name", thing.data.to)]
		"cast":
			return "%s: %s" % [content.term("talk_to"), content.get_named("character", thing.name).get("name", thing.name)]
	var seen := "" if not _segment_ctx.is_marked("%s.%s" % [room_name, thing.name]) else "  (%s)" % content.term("seen")
	return "%s: %s%s" % [content.term("examine"), thing.data.get("name", thing.name.replace("_", " ")), seen]


func _go(to: String, at: String) -> void:
	_busy = true
	walker.active = false
	var fade := create_tween()
	fade.tween_property(_cover, "color:a", 1.0, FADE)
	await fade.finished
	_open_room(to, at)
	fade = create_tween()
	fade.tween_property(_cover, "color:a", 0.0, FADE)
	_busy = false
	walker.active = true
	_enter_room()


## Who is here now: not dead or missing, not the player, and with a `when` that holds.
func _cast_of(name: String) -> Dictionary:
	var out := {}
	var cast: Dictionary = world.room.get(name, {}).get("cast", {})
	for person: String in cast:
		if person != ctx.player() and ctx.state().absence(person) == "" and ctx.is_open(cast[person]):
			out[person] = cast[person]
	return out


func _open_room(name: String, at: String) -> void:
	if room != null:
		remove_child(room)
		room.queue_free()
	room_name = name
	var path: String = ctx.content.find("room", name, ctx.from)
	var data: Dictionary = ctx.content.data(path)
	_take_requested(path, data)
	var arrivals := []
	for other: String in ctx.content.names("room"):
		for exit: Dictionary in ctx.content.get_named("room", other, ctx.from).get("exits", {}).values():
			if exit.to == name and exit.has("at"):
				arrivals.append(exit.at)
	room = RoomView.new()
	add_child(room)
	room.build(data, path, world.room.get(name, {}), _cast_of(name), arrivals, ctx)
	walker.rooted = data.get("view", "walk") == "fixed"
	var start := at
	if start == "":
		start = "start" if room.scene.find_child("start", true, false) != null else data.get("exits", {}).keys()[0] if data.get("exits", {}).size() > 0 else ""
	walker.place(room.marker(start).global_transform)
	_title.text = data.get("name", name.capitalize())
	_show_status()
	_request_neighbours(data)


## What the room itself starts: the first visit marks it on the map, and `enter` may play a scene.
func _enter_room() -> void:
	if _over:
		return
	ctx.state().data.visited["room/" + room_name] = true
	keep()
	var enter: Dictionary = world.room.get(room_name, {}).get("enter", {})
	if enter.is_empty() or _segment_ctx.is_marked(room_name + ".enter") or not ctx.is_open(enter):
		return
	_segment_ctx.mark(room_name + ".enter")
	var after := func() -> void: _finish_thing({ name = "enter", kind = "enter", data = enter })
	if enter.has("scene"):
		_play(enter.scene, [], after)
	else:
		after.call()


## People come and go as their conditions change.
func _rebuild_if_changed() -> void:
	var here := room.things.filter(func(thing: Dictionary) -> bool: return thing.kind == "cast").map(func(thing: Dictionary) -> String: return thing.name)
	var wanted := _cast_of(room_name).keys()
	here.sort()
	wanted.sort()
	if here != wanted:
		var at := walker.position
		var yaw := walker.yaw
		_open_room(room_name, "")
		walker.place(Transform3D(Basis(Vector3.UP, yaw), at))


## Loads the next rooms in the background. Web games have no threads, so there they load on entry instead.
func _request_neighbours(data: Dictionary) -> void:
	if not OS.has_feature("threads"):
		return
	for exit: Dictionary in data.get("exits", {}).values():
		var path: String = ctx.content.find("room", exit.to, ctx.from)
		var file: String = ctx.content.asset(ctx.content.data(path).get("scene", ""), path)
		if exit.to in _rooms and file != "" and not _requested.has(file) and not ResourceLoader.has_cached(file):
			_requested[file] = ResourceLoader.load_threaded_request(file) == OK


func _take_requested(path: String, data: Dictionary) -> void:
	var file: String = ctx.content.asset(data.get("scene", ""), path)
	if _requested.get(file, false):
		# Kept here so that it stays in memory for as long as this segment lasts.
		_requested[file] = ResourceLoader.load_threaded_get(file)


func _show_status() -> void:
	_status.text = status_text()
	_status.visible = not _status.text.is_empty()


func _build_screen() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.fill(layer))
	for label: Label in [_prompt, _dot, _title, _status, _toast]:
		Look.outline(label, 8)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		layer.add_child(label)
	for label: Label in [_prompt, _dot, _toast]:
		label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_prompt.offset_top = 60
	_prompt.offset_bottom = 90
	_toast.offset_top = -220
	_toast.offset_bottom = -190
	Look.chip(_title, true)
	Look.chip(_status)
	_title.position = Vector2(24, 16)
	var place_status := func() -> void: _status.position = Vector2(24, 19 + _title.size.y)
	_title.resized.connect(place_status)
	place_status.call()
	_cover.color = Color(0, 0, 0, 0)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(Look.fill(_cover))
