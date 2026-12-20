extends "../../trial/ammo_segment.gd"
## Rotate around the screen center, then strike along the indicated bearing.

const Blade := preload("../../trial/blade.gd")

const BETWEEN := 0.9  # seconds between rounds
const CLOSING := 0.8  # seconds before the last phrase
const EVERY := 0.65  # of a phrase's time, until the next one comes
const RECOVERY := 0.24
const LONG_PHRASE := 26  # letters; longer ones take two cuts
const PLACES := [Vector2(-0.62, -0.47), Vector2(0.63, 0.51), Vector2(-0.21, 0.66), Vector2(0.81, -0.37), Vector2(-0.43, -0.60)]
const VIEWS := ["close", "tilt_left", "low", "tilt_right", "steady"]

## Phrases on their way: { text, hits }
var flying: Array[Dictionary] = []
var round_now := -1

var _data := {}
var _waiting: Array = []  # phrases of this round still to come
var _wait := 0.0
var _count := 0
var _closing := 0.0
var direction := Vector2.UP
var tolerance := 0.0
var pointer := Vector2.ZERO
var mouse_aim := false
var _blade := Blade.new()
var _split := preload("split.gd").new()


func start() -> void:
	_data = ctx.find("duel", config.duel)
	start_aiming()
	start_ammo(_data.get("ammo", []))
	_split.install(self,_data)
	_blade.setup(self,_data)
	add_child(Look.fill(_blade))
	reticle.hide()
	_loaded_name.hide()
	time_left = ctx.setting("time_limit")
	tolerance = deg_to_rad(18.0 if ctx.setting("free_aim") else float(ctx.setting("angle_window")))
	_next_round()


func hint() -> String:
	return _data.get("hint", "")


func in_rounds() -> bool:
	return last_phrase == null


func keys_text() -> String:
	var kind := "keys_duel" if in_rounds() else "keys_duel_final"
	return Controls.hint(ctx.content, kind + "_pad" if _using_pad else kind, _using_pad)


## Unlike the free reticle, the sword always points from center to a screen position.
## Keep the OS pointer absolute so reversing the mouse never builds up drift.
func hold_mouse(held: bool) -> void:
	if uses_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if held else Input.MOUSE_MODE_VISIBLE


func _point_at(at: Vector2) -> void:
	pointer = at
	mouse_aim = true
	var offset := at - size / 2
	# Preserve the last bearing as the mouse crosses the hilt.
	if offset.length() > size.y * 0.025:
		direction = offset.normalized()


func _unhandled_input(event: InputEvent) -> void:
	if _over or not _aiming:
		return
	if event is InputEventMouseMotion:
		_point_at(event.position)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.is_action("trial_fire"):
		return
	if event is InputEventMouseButton and event.is_action_pressed("trial_fire"):
		# Clicks can reach the game before the corresponding motion event.
		_point_at(event.position)
		fire()
		return
	super(event)


func _rotate_blade(delta: float) -> void:
	_reload = maxf(0, _reload - delta)
	var turn := Input.get_axis("trial_left", "trial_right")
	var stick := Controls.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, 1.0)
	if stick.length() < 0.2:
		stick = Controls.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, 1.0)
	if stick.length() >= 0.2:
		direction = stick.normalized()
	elif turn != 0:
		direction = direction.rotated(turn * delta * 3.6 * Look.Options.now.look_speed)
	else:
		return
	mouse_aim = false


## Pin the strike point to a printed letter, never to the gap between two lines.
## Only highlighted letters are eligible for the evidence cut.
func _mark(text: Statement, final: bool) -> Vector2:
	var nearest := INF
	var mark := Vector2.ZERO
	for area: Dictionary in text.areas:
		if final and area.target == "":
			continue
		var center: Vector2 = area.rect.get_center()
		if center.length_squared() < nearest:
			mark = center
			nearest = center.length_squared()
	return mark


func target_point(text: Statement) -> Vector2:
	var mark: Vector2 = text.get_meta("blade_mark")
	return _camera.unproject_position(text.to_global(Vector3(mark.x, mark.y, 0)))


func aligned(point: Vector2) -> bool:
	var offset := point - size / 2
	return absf(direction.angle_to(offset)) <= tolerance


func fire() -> void:
	if _over or not _aiming or _reload > 0 or _closing > 0 or _blade.intro > 0:
		return
	if not in_rounds() and loaded < 0:
		sounds.effect("block")
		return
	_reload = RECOVERY
	if not in_rounds():
		var connected := aligned(target_point(last_phrase))
		_blade.strike(direction, connected)
		if connected:
			answer_last_phrase()
		else:
			sounds.effect("block")
		return
	var hit := false
	for phrase: Dictionary in flying:
		if phrase.text.broken:
			continue
		var point := target_point(phrase.text)
		if not aligned(point):
			continue
		hit = true
		phrase.hits -= 1
		_blade.impact(point, direction, Look.accent if phrase.hits > 0 else Look.focus)
		if phrase.hits > 0:
			phrase.text.jolt()
			sounds.effect("block")
		else:
			_split.clash(-0.06)
			_blade.cleared += 1
			phrase.text.shatter()
			sounds.effect("hit")
	_blade.strike(direction, hit)
	if not hit:
		sounds.effect("block")


func choose(step: int) -> void:
	if loaded < 0 and step < 0:
		loaded = 0
	super(step)


func other_press(event: InputEvent) -> void:
	if not in_rounds():
		super(event)


func tick(delta: float) -> void:
	for phrase: Dictionary in flying.duplicate():
		phrase.text.advance(delta)
		if phrase.text.is_finished():
			flying.erase(phrase)
			if not phrase.text.broken and not _over:
				_split.clash(0.09)
				_blade.impact(bounds(phrase.text).get_center(),Vector2.RIGHT,Look.health)
				mistake(ctx.content.term("got_through"))
			phrase.text.queue_free()
	_split.active = flying.any(func(p: Dictionary) -> bool: return not p.text.broken)
	if court != null:
		_stage.position = court.zoomed
	_rotate_blade(delta)
	if in_rounds():
		_run_round(delta)
	else:
		advance_last_phrase(delta)
	run_clock(delta)


## The part of the screen a phrase covers.
func bounds(text: Statement) -> Rect2:
	var out := Rect2()
	for area: Dictionary in text.areas:
		for corner: Vector2 in [area.rect.position, area.rect.end]:
			var at := _camera.unproject_position(text.to_global(Vector3(corner.x, corner.y, 0)))
			out = Rect2(at, Vector2.ZERO) if out == Rect2() else out.expand(at)
	return out


func _run_round(delta: float) -> void:
	if _over:
		return
	if _closing > 0.0:
		_closing -= delta
		if _closing <= 0.0:
			loaded = -1
			start_last_phrase(_data.final, _data.opponent)
			show_keys()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if _waiting.size() > 0:
		_throw(_waiting.pop_front())
	elif flying.is_empty():
		_next_round()


func _next_round() -> void:
	round_now += 1
	if court != null:
		court.speak(_data.opponent, "default", VIEWS[round_now % VIEWS.size()])
	if round_now >= _data.rounds.size():
		_split.opening = true
		_blade.intro = CLOSING
		if court != null:
			court.drift_enabled = false
			court.speak(_data.opponent, "default", "steady")
		_closing = CLOSING + 0.3
		return
	_waiting = _data.rounds[round_now].duplicate()
	_wait = BETWEEN
	_blade.intro = 0.0 if round_now == 0 and _can_transition() else BETWEEN


func _throw(phrase: Variant) -> void:
	var data: Dictionary = phrase if phrase is Dictionary else { text = phrase }
	var character: Dictionary = ctx.content.get_named("character", _data.opponent)
	var plain: String = Markup.parse(data.text, _styles.named()).text
	var text := Statement.new()
	_stage.add_child(text)
	text.motion = _styles.motion([{ use = "rush", angle = 0.0 }, data.get("motion")], "left" if _count % 2 == 0 else "right")
	# A voiced phrase takes as long to arrive as it takes to say, and the next waits until it is said.
	var said: float = sounds.voice(_data.opponent, data.voice) if data.has("voice") else 0.0
	var length := said / EVERY if said > 0.0 else _styles.time_for(plain) * 0.6
	text.lifetime = maxf(length, 1.8) * ctx.setting("phrase_time")
	var place: Vector2 = PLACES[_count % PLACES.size()]
	_count += 1
	text.home = text_place(place.y + 0.35)
	text.home.origin += text.home.basis.x * place.x
	text.build(data.text, _styles.look([character.get("style"), data.get("style")]), _styles, [])
	text.set_meta("blade_mark", _mark(text, false))
	flying.append({ text = text, hits = data.get("hits", 2 if plain.length() > LONG_PHRASE else 1) })
	_wait = maxf(text.lifetime * EVERY, said)


func show_ammo() -> void:
	# The blade draws the selected clue inside its guard.
	_loaded_name.hide()


func _throw_last_phrase() -> void:
	super()
	last_phrase.set_meta("blade_mark", _mark(last_phrase, true))
	# Hold the evidence target through any number of clue changes.
	last_phrase.lifetime = INF
	last_phrase.home.origin -= last_phrase.home.basis.y * 0.17
	last_phrase.motion.travel = "none"
	last_phrase.home.basis = last_phrase.home.basis.scaled(Vector3.ONE * 0.76)


func answer_last_phrase() -> void:
	if _over or in_rounds() or loaded < 0 or not aligned(target_point(last_phrase)):
		return
	super()
	if last_phrase.broken:
		_banner.hide()
		_keys.hide()
		reticle.hide()
		_blade.intro = 0.9
		_split.won = true
		_split.opening = false
		_split.clash(-0.25)
		_blade.impact(target_point(last_phrase), direction, Look.accent)
