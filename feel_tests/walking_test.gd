extends Node3D
## Feel test: two rooms joined by a door, flat characters that turn to the camera, and a clock to examine.

const Tuning := preload("tuning.gd")
const Controls := preload("controls.gd")
const Placeholder := preload("placeholder.gd")
const Shell := preload("shell.gd")

const ROOM := Vector3(8, 3, 6)  # room A is centred on x = 0, room B on x = 8
const WALL := 0.2
const DOORWAY := Vector2(1.1, 2.2)

var player := CharacterBody3D.new()
var camera := Camera3D.new()
var shell: Shell
var yaw := 0.0
var pitch := 0.0
var things: Array[Dictionary] = []  # what can be used: node, aim (local point), prompt, lines or door
var focused := {}
var talking := {}
var door_open := false

var _was_at := Vector3.ZERO
var _now_at := Vector3.ZERO
var _walked := 0.0
var _bob := 0.0
var _look := Vector2.ZERO
var _line := 0
var _letters := 0.0
var _close_up := Transform3D.IDENTITY
var _close := 0.0  # 0 = the player's own view, 1 = close up on what they are using
var _door: Node3D
var _door_shape: CollisionShape3D
var _door_swing := 0.0
var _door_way := 1.0
var _people: Array[Sprite3D] = []
var _prompt := Label.new()
var _dot := Label.new()
var _box := PanelContainer.new()
var _box_name := Label.new()
var _box_text := Label.new()
var _sound_use: AudioStreamPlayer
var _sound_door: AudioStreamPlayer
var _sound_step: AudioStreamPlayer


func _ready() -> void:
	_build_rooms()
	_build_player()
	_build_hud()
	_sound_use = Placeholder.sound(self, 500, 700, 0.08)
	_sound_door = Placeholder.sound(self, 120, 70, 0.3, 0.4)
	_sound_step = Placeholder.sound(self, 90, 50, 0.07, 0.5)
	_sound_step.volume_db = -20.0
	shell = Shell.new("walking", "WASD: move   Mouse: look   E: use   Shift: run",
			"Left stick: move   Right stick: look   Bottom face button: use   Left bumper: run")
	add_child(shell)
	_place_camera(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and talking.is_empty():
		_turn(event.screen_relative * Tuning.value("walking/mouse_look") / 100.0)
	elif event.is_action_pressed("interact"):
		use()


func _physics_process(delta: float) -> void:
	var wanted := Vector2.ZERO
	if talking.is_empty():
		wanted = (Input.get_vector("left", "right", "forward", "back")
				+ Controls.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, Tuning.value("walking/pad_deadzone"), 1.0)).limit_length()
	var speed := Tuning.value("walking/run_speed" if Input.is_action_pressed("run") else "walking/walk_speed")
	var target := Basis(Vector3.UP, yaw) * Vector3(wanted.x, 0, wanted.y) * speed
	var flat := Vector3(player.velocity.x, 0, player.velocity.z)
	var rate := Tuning.value("walking/acceleration" if wanted != Vector2.ZERO else "walking/deceleration")
	flat = flat.move_toward(target, rate * delta)
	player.velocity = Vector3(flat.x, player.velocity.y - 9.8 * delta, flat.z)
	player.move_and_slide()
	_was_at = _now_at
	_now_at = player.position
	var stride := Tuning.value("walking/bob_stride")
	var before := floori(_walked / stride)
	_walked += Vector2(_now_at.x - _was_at.x, _now_at.z - _was_at.z).length()
	if floori(_walked / stride) != before:
		_sound_step.play()


func _process(delta: float) -> void:
	var stick := Controls.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
			Tuning.value("walking/pad_deadzone"), Tuning.value("walking/pad_curve"))
	var smoothing := Tuning.value("walking/pad_smoothing")
	_look = stick if smoothing <= 0.0 else _look.lerp(stick, 1.0 - exp(-delta / smoothing))
	if talking.is_empty():
		_turn(_look * Vector2(1.0, Tuning.value("walking/pad_look_vertical")) * Tuning.value("walking/pad_look") * delta)
	_place_camera(delta)
	_turn_people(delta)
	_swing_door(delta)
	focused = _find_focus() if talking.is_empty() else {}
	_prompt.visible = not focused.is_empty()
	if _prompt.visible:
		var key := "A" if shell.using_pad else "E"
		_prompt.text = "[%s] %s" % [key, _prompt_for(focused)]
	_dot.visible = talking.is_empty()
	_box.visible = not talking.is_empty()
	if _box.visible:
		_letters += delta * Tuning.value("walking/text_rate")
		_box_text.visible_characters = int(_letters)


## Uses whatever is in focus, or moves the open conversation on.
func use() -> void:
	if not talking.is_empty():
		var text: String = talking.lines[_line]
		if _letters < text.length():
			_letters = text.length()
			return
		_line += 1
		_sound_use.play()
		if _line >= talking.lines.size():
			talking = {}
		else:
			_show_line()
		return
	if focused.is_empty():
		return
	if focused.has("door"):
		door_open = not door_open
		if door_open:
			# Swing away from whoever opens it.
			_door_way = 1.0 if player.position.x < _door.position.x else -1.0
		_sound_door.play()
		return
	talking = focused
	_line = 0
	_sound_use.play()
	var point := _point_of(talking)
	var distance := Tuning.value("walking/talk_distance" if talking.has("person") else "walking/examine_distance")
	var away := camera.global_position - point
	away.y *= 0.5
	var from := point + away.normalized() * distance
	_close_up = Transform3D(Basis.IDENTITY, from).looking_at(point - Vector3.UP * 0.12)
	_show_line()


func _show_line() -> void:
	_letters = 0.0
	_box_name.text = (talking.title as String).capitalize()
	_box_text.text = talking.lines[_line]
	_box_text.visible_characters = 0


func _turn(degrees: Vector2) -> void:
	yaw -= deg_to_rad(degrees.x)
	var up := -1.0 if Tuning.value("walking/invert_y") >= 0.5 else 1.0
	pitch = clampf(pitch - deg_to_rad(degrees.y) * up, -1.4, 1.4)


func _place_camera(delta: float) -> void:
	# Movement runs at 60 steps a second; blending between steps keeps faster screens smooth.
	var at := _was_at.lerp(_now_at, Engine.get_physics_interpolation_fraction())
	var moving := clampf(Vector2(player.velocity.x, player.velocity.z).length() / 2.0, 0.0, 1.0)
	_bob = lerpf(_bob, moving, 1.0 - exp(-delta * 10.0))
	var step := _walked / Tuning.value("walking/bob_stride") * PI
	at.y += Tuning.value("walking/eye_height") - absf(sin(step)) * _bob * Tuning.value("walking/bob_height")
	var own := Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), at)
	var time := Tuning.value("walking/examine_time")
	_close = move_toward(_close, 0.0 if talking.is_empty() else 1.0, 1.0 if time <= 0.0 else delta / time)
	camera.global_transform = own.interpolate_with(_close_up, smoothstep(0.0, 1.0, _close)) if _close > 0.0 else own
	camera.fov = Tuning.value("walking/fov")


func _turn_people(delta: float) -> void:
	for person in _people:
		var to := camera.global_position - person.global_position
		person.rotation.y = lerp_angle(person.rotation.y, atan2(to.x, to.z),
				1.0 - exp(-delta * Tuning.value("walking/turn_speed")))


func _swing_door(delta: float) -> void:
	var time := Tuning.value("walking/door_time")
	var in_the_way := absf(player.position.x - _door.position.x) < 0.9 and absf(player.position.z) < 1.2
	# An open door never closes onto the player.
	if door_open or not in_the_way:
		_door_swing = move_toward(_door_swing, 1.0 if door_open else 0.0, 1.0 if time <= 0.0 else delta / time)
	_door.rotation.y = smoothstep(0.0, 1.0, _door_swing) * deg_to_rad(95.0) * _door_way
	_door_shape.disabled = _door_swing > 0.0


## The usable thing nearest to where the camera points, within reach and not behind something.
func _find_focus() -> Dictionary:
	var best := {}
	var best_angle := deg_to_rad(Tuning.value("walking/reach_angle"))
	var ahead := -camera.global_basis.z
	for thing in things:
		var point := _point_of(thing)
		var to := point - camera.global_position
		if to.length() > Tuning.value("walking/reach") or ahead.angle_to(to) > best_angle:
			continue
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, point, 1, [player.get_rid()])
		var struck := get_world_3d().direct_space_state.intersect_ray(ray)
		if not struck.is_empty() and not (thing.node as Node).is_ancestor_of(struck.collider):
			continue
		best = thing
		best_angle = ahead.angle_to(to)
	return best


## Where a thing is looked at. For the door, that is the part of the doorway nearest to the line of sight,
## so it works from any distance and stays put while the door swings.
func _point_of(thing: Dictionary) -> Vector3:
	if not thing.has("door"):
		return (thing.node as Node3D).global_transform * (thing.aim as Vector3)
	var from := camera.global_position
	var ahead := -camera.global_basis.z
	var across: float = thing.door.x - from.x
	var seen := from + ahead * (across / ahead.x if across * ahead.x > 0.0 else 0.0)
	var half := DOORWAY.x / 2 - 0.1
	return Vector3(thing.door.x, clampf(seen.y, 0.2, DOORWAY.y - 0.1), clampf(seen.z, -half, half))


func _prompt_for(thing: Dictionary) -> String:
	if thing.has("door"):
		return "Close" if door_open else "Open"
	return ("Talk to %s" if thing.has("person") else "Examine the %s") % thing.title


func _build_player() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	player.add_child(shape)
	player.position = Vector3(-2.5, 0, 1.5)
	add_child(player)
	_was_at = player.position
	_now_at = player.position
	yaw = deg_to_rad(-65)
	camera.near = 0.03
	add_child(camera)
	camera.make_current()


func _build_rooms() -> void:
	Placeholder.surroundings(self, Color(0.05, 0.05, 0.08), 0.5)
	Placeholder.light(self, Vector3(0, 2.6, 0), Color(1.0, 0.88, 0.7), 1.6, 8.0)
	Placeholder.light(self, Vector3(8, 2.6, 0), Color(0.7, 0.85, 1.0), 1.6, 8.0)
	var width := ROOM.x * 2 + WALL * 2
	var middle := ROOM.x / 2
	var paint := [Color(0.5, 0.42, 0.36), Color(0.36, 0.44, 0.5)]
	var ground := Placeholder.box(self, Vector3(width, WALL, ROOM.z + WALL * 2), Vector3(middle, -WALL / 2, 0), Color.WHITE, true)
	ground.material_override = Placeholder.checker(Color(0.3, 0.24, 0.2), Color(0.36, 0.29, 0.24))
	Placeholder.box(self, Vector3(width, WALL, ROOM.z + WALL * 2), Vector3(middle, ROOM.y + WALL / 2, 0), Color(0.55, 0.53, 0.5), true)
	for i in 2:
		var x := i * ROOM.x
		for side: float in [-1.0, 1.0]:
			Placeholder.box(self, Vector3(ROOM.x, ROOM.y, WALL), Vector3(x, ROOM.y / 2, side * (ROOM.z + WALL) / 2), paint[i], true)
		Placeholder.box(self, Vector3(WALL, ROOM.y, ROOM.z), Vector3(x + (ROOM.x + WALL) / 2 * (i * 2 - 1), ROOM.y / 2, 0), paint[i].darkened(0.15), true)
	# The wall between the rooms, with its doorway.
	var beside := (ROOM.z - DOORWAY.x) / 2
	for side: float in [-1.0, 1.0]:
		Placeholder.box(self, Vector3(WALL, ROOM.y, beside), Vector3(middle, ROOM.y / 2, side * (DOORWAY.x + beside) / 2), Color(0.46, 0.44, 0.42), true)
	Placeholder.box(self, Vector3(WALL, ROOM.y - DOORWAY.y, DOORWAY.x), Vector3(middle, (ROOM.y + DOORWAY.y) / 2, 0), Color(0.46, 0.44, 0.42), true)

	_door = Node3D.new()
	_door.position = Vector3(middle, 0, -DOORWAY.x / 2)
	add_child(_door)
	var leaf := Placeholder.box(_door, Vector3(0.06, DOORWAY.y, DOORWAY.x), Vector3(0, DOORWAY.y / 2, DOORWAY.x / 2), Color(0.5, 0.28, 0.16), true)
	_door_shape = leaf.get_child(0).get_child(0)
	Placeholder.box(_door, Vector3(0.18, 0.05, 0.12), Vector3(0, 1.0, DOORWAY.x - 0.12), Color(0.85, 0.7, 0.3))
	things.append({ node = _door, door = Vector3(middle, 1.15, 0.1) })

	# Furniture to walk around.
	var wood := Color(0.42, 0.27, 0.17)
	Placeholder.box(self, Vector3(1.8, 0.75, 0.9), Vector3(0.2, 0.375, 0.2), wood, true)
	Placeholder.box(self, Vector3(2.6, 2.1, 0.4), Vector3(-1.8, 1.05, -2.8), wood.darkened(0.2), true)
	Placeholder.box(self, Vector3(0.4, 1.2, 2.2), Vector3(5.2, 0.6, 2.0), wood.darkened(0.2), true)
	Placeholder.box(self, Vector3(1.4, 0.8, 0.8), Vector3(10.6, 0.4, -1.6), wood, true)
	_add_clock(Vector3(10.6, 0.8, -1.6))

	_add_person("Mira", Color(0.8, 0.45, 0.5), Vector3(-1.6, 0, -2.0),
			["You're up late. So am I, as usual.", "If you hear ticking, it's coming from next door."])
	_add_person("Jonas", Color(0.45, 0.6, 0.8), Vector3(2.6, 0, 2.1),
			["I only came in for a book. Nobody told me there'd be a crowd."])
	_add_person("Cass", Color(0.5, 0.75, 0.5), Vector3(7.6, 0, -2.2),
			["Go on, look at the clock. Everyone else has.", "Nobody ever asks what I think it means."])


func _add_person(title: String, color: Color, at: Vector3, lines: Array) -> void:
	var person := Placeholder.figure(color)
	person.position = at
	person.shaded = true
	add_child(person)
	_people.append(person)
	_add_body(person, Vector3(0.5, Placeholder.FIGURE_HEIGHT, 0.5))
	things.append({ node = person, aim = Vector3(0, 1.4, 0), title = title, lines = lines, person = true })


func _add_clock(at: Vector3) -> void:
	var clock := Node3D.new()
	clock.position = at
	clock.rotation.y = deg_to_rad(-25)
	add_child(clock)
	Placeholder.box(clock, Vector3(0.4, 0.5, 0.18), Vector3(0, 0.25, 0), Color(0.35, 0.18, 0.1))
	Placeholder.box(clock, Vector3(0.3, 0.3, 0.02), Vector3(0, 0.29, 0.09), Color(0.95, 0.92, 0.82))
	# Nine o'clock.
	Placeholder.box(clock, Vector3(0.015, 0.12, 0.01), Vector3(0, 0.35, 0.105), Color.BLACK)
	Placeholder.box(clock, Vector3(0.08, 0.02, 0.01), Vector3(-0.04, 0.29, 0.105), Color.BLACK)
	_add_body(clock, Vector3(0.4, 0.5, 0.18))
	things.append({ node = clock, aim = Vector3(0, 0.29, 0.1), title = "clock",
			lines = ["The hands stopped at nine exactly.", "Something is wedged in the gears."] })


func _add_body(to: Node3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	shape.position.y = size.y / 2
	body.add_child(shape)
	to.add_child(body)


func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	for label: Label in [_dot, _prompt]:
		label.set_anchors_preset(Control.PRESET_CENTER)
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		label.grow_vertical = Control.GROW_DIRECTION_BOTH
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 8)
		hud.add_child(label)
	_dot.text = "·"
	_dot.add_theme_font_size_override("font_size", 28)
	_prompt.add_theme_font_size_override("font_size", 22)
	_prompt.offset_top = 60
	_prompt.offset_bottom = 90
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.06, 0.1, 0.88)
	back.set_content_margin_all(18)
	back.set_corner_radius_all(8)
	_box.add_theme_stylebox_override("panel", back)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.anchor_left = 0.15
	_box.anchor_right = 0.85
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_top = -190
	_box.offset_bottom = -50
	_box.visible = false
	hud.add_child(_box)
	var list := VBoxContainer.new()
	_box.add_child(list)
	_box_name.add_theme_color_override("font_color", Color(1.0, 0.8, 0.35))
	_box_name.add_theme_font_size_override("font_size", 20)
	_box_text.add_theme_font_size_override("font_size", 24)
	_box_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(_box_name)
	list.add_child(_box_text)
