extends "question.gd"
## Picks a person by looking around the courtroom: whoever is in front is marked, and can be chosen.
## Outside a trial there is no courtroom, so their portraits are shown instead.

const Portraits := preload("../stage/portraits.gd")
const Selector := preload("selector.gd")

const MOUSE_TURN := 0.0026  # radians per pixel
const STICK_TURN := 2.6  # radians per second
const EASE := 12.0
const SETTLE_AFTER := 0.18  # seconds without moving before the camera settles on someone

var selected := ""

var _selector: Selector
var _angle := 0.0
var _goal := 0.0
var _still_for := 0.0
var _keys := Look.label("", 15)


func build(into: Control) -> void:
	if court == null:
		_build_portraits(into)
		return
	_selector = Selector.new()
	add_child(Look.fill(_selector))
	add_child(_keys)
	_keys.text = ctx.content.term("keys_person")
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keys.add_theme_color_override("font_outline_color", Color.BLACK)
	_keys.add_theme_constant_override("outline_size", 8)
	_keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_keys.offset_top = -40
	var seated := people()
	select(ctx.player() if ctx.player() in seated else seated[0])
	_angle = _goal
	_hold_mouse(true)


## Everyone with a seat in the trial, the dead included: a question may well be about them.
func people() -> Array:
	var out: Array = ctx.content.names("character").filter(func(name: String) -> bool:
		return court.has_seat(name) if court != null else ctx.content.get_named("character", name).has("seat"))
	if court == null:
		for answer: String in config.get("answers", {}):
			if not answer in out:
				out.append(answer)
	out.sort_custom(func(a: String, b: String) -> bool:
		return ctx.content.get_named("character", a).get("seat", 99) < ctx.content.get_named("character", b).get("seat", 99))
	return out


func choose(who: String) -> void:
	submit(who)


## Turns to someone.
func select(who: String) -> void:
	_mark(who)
	_goal = _angle + wrapf(court.angle_of(who) - _angle, -PI, PI)
	_still_for = SETTLE_AFTER


## Turns to the next person on the right (1) or the left (-1).
func step(way: int) -> void:
	var order := people()
	# Angles grow to the left, seen from the middle of the room.
	order.sort_custom(func(a: String, b: String) -> bool: return court.angle_of(a) > court.angle_of(b))
	select(order[posmod(order.find(selected) + way, order.size())])
	sounds.effect("pick")


func tick(delta: float) -> void:
	if court == null:
		return
	_selector.visible = not _over
	if _over:
		return
	var push := Controls.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) + Controls.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if absf(push.x) > 0.01:
		turn(-push.x * STICK_TURN * delta)
	_still_for += delta
	if _still_for > SETTLE_AFTER:
		_goal = _angle + wrapf(court.angle_of(selected) - _angle, -PI, PI)
	_angle = lerpf(_angle, _goal, 1.0 - exp(-delta * EASE))
	court.face(_angle, selected)
	_selector.at = court.above(selected)


## Looks around freely. Whoever is nearest to the middle of the view is marked.
func turn(by: float) -> void:
	_goal += by
	_still_for = 0.0
	var nearest := selected
	var least := INF
	for who: String in people():
		var off := absf(wrapf(court.angle_of(who) - _goal, -PI, PI))
		if off < least:
			least = off
			nearest = who
	if nearest != selected:
		_mark(nearest)
		sounds.effect("pick")


func _mark(who: String) -> void:
	selected = who
	_selector.title = ctx.content.get_named("character", who).get("name", who)


func finish(outcome: String, wait := 0.0) -> void:
	_hold_mouse(false)
	super(outcome, wait)


func _unhandled_input(event: InputEvent) -> void:
	if court == null or _over:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			turn(-event.relative.x * MOUSE_TURN)
		return
	if event.is_echo() or event is InputEventJoypadMotion and not event.is_action("trial_fire"):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# A browser lets go of the mouse by itself, so a click takes it back.
		_hold_mouse(true)
	elif event.is_action_pressed("trial_right") or event.is_action_pressed("ui_right") or event.is_action_pressed("trial_next"):
		step(1)
	elif event.is_action_pressed("trial_left") or event.is_action_pressed("ui_left") or event.is_action_pressed("trial_previous"):
		step(-1)
	elif event.is_action_pressed("ui_accept") or (event.is_action_pressed("trial_fire") and Input.is_action_just_pressed("trial_fire")):
		choose(selected)
	else:
		return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if court == null:
		return
	if what == NOTIFICATION_DISABLED or what == NOTIFICATION_EXIT_TREE:
		_hold_mouse(false)
	elif what == NOTIFICATION_ENABLED and not _over:
		_hold_mouse(true)


func _hold_mouse(held: bool) -> void:
	if court != null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if held else Input.MOUSE_MODE_VISIBLE


func _build_portraits(into: Control) -> void:
	var portraits := Portraits.new(ctx.content)
	var grid := HFlowContainer.new()
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	into.add_child(grid)
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.offset_left = 80
	grid.offset_right = -80
	for who: String in people():
		var button := Look.button("", choose.bind(who))
		button.custom_minimum_size = Vector2(170, 230)
		var face := TextureRect.new()
		face.texture = portraits.picture(who, "default", ctx.state().data.status.get(who, "")) if ctx.state().absence(who) == "" \
				else portraits.marked(who, ctx.state().absence(who))
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(Look.fill(face))
		face.offset_top = 8
		face.offset_bottom = -38
		var name := Look.label(ctx.content.get_named("character", who).get("name", who), 16)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_child(name)
		name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name.offset_top = -32
		grid.add_child(button)
