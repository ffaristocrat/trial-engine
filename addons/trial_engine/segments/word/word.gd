extends "../../trial/aim_segment.gd"
## Search the moving field with a lens and shoot letters in spelling order.
const Field := preload("field.gd")
const ROWS := 4
const COLUMNS := 4
const WIDTH := 1380.0

var typed := ""
var flying: Array[Dictionary] = []
var shown: Array[String] = []
var field := Field.new()
var _answers := {}
var _given: Array = []
var _elapsed := 0.0
var _focus_left := 0.0
var _exhausted := false


func wants_court() -> bool:
	return false


# The reticle follows absolute pointer coordinates, including after resuming.
func hold_mouse(held: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if held else Input.MOUSE_MODE_VISIBLE


func start() -> void:
	for word: String in config.answers:
		var to: Variant = config.answers[word]
		if to is String or ctx.is_open(to):
			_answers[word.to_upper()] = to if to is String else to.outcome
	if _answers.size() == 1:
		_give_letters(_answers.keys()[0])
	if ctx.setting("time_limit") > 0:
		time_left = ctx.setting("time_limit")
	_focus_left = ctx.setting("focus_time")
	gauges.shows_focus = _focus_left > 0
	# The next slot is actionable as soon as the previous shot lands.
	reload_duration = SHOT_TIME
	start_aiming()
	reticle.hide()
	_keys.hide()
	add_child(field)
	field.setup(self)
	move_child(gauges,-1)
	resized.connect(_resize_field)
	_resize_field()
	_fill()
	# Start with a full field, including a reachable first letter.
	var order := range(ROWS*COLUMNS)
	order.shuffle()
	for index: int in order:
		flying.append({letter = _pick_letter(), index = index, center = Vector2.ZERO, flash = 0.0, glow = 0.0})
	_move(0)
	_ensure_target()


func _resize_field() -> void:
	field.scale = Vector2.ONE * minf(size.x/1280,size.y/720)
	field.position = (size - field.scale*field.size)/2


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Field.INK)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		reticle.at = event.position
	super._unhandled_input(event)


func _mouse_focus() -> bool:
	for event in InputMap.action_get_events("trial_fire"):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			return false
	return true


func keys_text() -> String:
	var labels := {}
	if not _using_pad and _mouse_focus():
		var key := Controls.name_of(ctx.content,"trial_slow",false)
		var mouse: String = ctx.content.term("mouse_right")
		if key != mouse:
			labels["slow"] = mouse + " / " + key
	return Controls.hint(ctx.content, "keys_word", _using_pad, labels)


## Answers that still fit what has been spelled.
func possible() -> Array:
	return _answers.keys().filter(func(word: String) -> bool: return word.begins_with(typed))


## Letters that would be right now.
func wanted() -> Array:
	var out := []
	for word: String in possible():
		if word.length() > typed.length() and not word[typed.length()] in out:
			out.append(word[typed.length()])
	return out


## Spells one more letter, or counts a mistake.
func spell(letter: String) -> bool:
	if _over:
		return false
	if not letter in wanted():
		mistake(ctx.content.term("wrong_letter"))
		return false
	typed += letter
	sounds.effect("hit")
	_fill()
	if _answers.has(typed) and wanted().is_empty():
		sounds.effect("win")
		field.solved = true
		finish(_answers[typed], 0.45 if _can_transition() else 1.55)
	return true


func pointer() -> Vector2:
	return (reticle.at-field.position)/field.scale.max(Vector2(0.001,0.001))


func aimed_at() -> Dictionary:
	var point := pointer()
	for orb in flying:
		if orb.flash >= -0.08 and point.distance_to(orb.center) <= Field.RADIUS+5:
			return {kind = "target", orb = orb}
	return {}


func shot_fired(at: Dictionary) -> void:
	if at.has("orb"):
		at.orb.flash = SHOT_TIME
	else:
		field.miss_at = pointer()
		field.miss_left = 0.26


func shot_landed(at: Dictionary) -> void:
	if at.is_empty():
		return
	var orb: Dictionary = at.orb
	var slot := typed.length()
	var correct := spell(orb.letter)
	field.impact(orb.center,orb.letter,slot,correct)
	if correct and not _over:
		orb.glow = 0.0
		orb.letter = _pick_letter()
		orb.flash = -0.3
		_ensure_target()


func notice(text: String) -> void:
	field.message = text
	field.message_time = 2.2


func tick(delta: float) -> void:
	advance_aim(delta)
	run_clock(delta)
	var calm: bool = Options.now.calm or not Look.graphics or Look.response <= 0
	var held := Input.is_action_pressed("trial_slow") or (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and _mouse_focus())
	if not held:
		_exhausted = false
	var focusing := held and not _exhausted and _focus_left > 0 and not _over
	if not _over:
		var capacity: float = ctx.setting("focus_time")
		if focusing:
			_focus_left = maxf(0,_focus_left-delta)
			_exhausted = _focus_left == 0
		else:
			_focus_left = minf(capacity,_focus_left+delta*ctx.setting("focus_refill"))
		gauges.focus = _focus_left/maxf(0.01,capacity)
		if not calm:
			var speed: float = ctx.setting("letter_speed")
			_elapsed += delta * speed * (ctx.setting("focus_speed") if focusing else 1.0)
		_move(delta)
		if calm:
			_ensure_target()
	field.advance(delta,focusing,calm)


func _move(delta: float) -> void:
	for orb in flying:
		var row: int = orb.index % ROWS
		var column: int = orb.index / ROWS
		var drift := _elapsed * (100 + row*9) * (1 if row%2 else -1)
		var x := fposmod(170 + column*WIDTH/COLUMNS + row*127 + drift,WIDTH) - 50
		orb.center = Vector2(x,156 + row*118 + 11*sin(_elapsed*1.6 + orb.index*4.1))
		orb.flash = move_toward(orb.flash,0,delta)


func _ensure_target() -> void:
	var needed := wanted()
	for orb in flying:
		if orb.letter in needed and orb.center.x > 60 and orb.center.x < 1220:
			return
	if not needed.is_empty():
		for orb in flying:
			if orb.center.x > 140 and orb.center.x < 1140:
				orb.glow = 0.0
				orb.letter = needed.pick_random()
				return


## A letter that is needed, if none is in the air, or else any.
func _pick_letter() -> String:
	var needed := wanted()
	var in_air := flying.map(func(letter: Dictionary) -> String: return letter.letter)
	if needed.size() > 0 and not needed.any(func(letter: String) -> bool: return letter in in_air):
		return needed.pick_random()
	var others: String = config.get("decoys", "").to_upper()
	for word: String in _answers:
		others += word
	if not config.has("decoys") and others.is_valid_ascii_identifier():
		others += "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	var letters := Array(others.split("")).filter(func(letter: String) -> bool: return _is_letter(letter) and not letter in in_air)
	if letters.is_empty():
		letters = Array(others.split("")).filter(_is_letter)
	return letters.pick_random() if not letters.is_empty() else "?"


## Moves past anything that does not have to be shot: spaces, hyphens, and letters that are given.
func _fill() -> void:
	while true:
		var next := wanted()
		if next.size() != 1 or (_is_letter(next[0]) and not typed.length() in _given):
			break
		typed += next[0]
	var word: String = possible()[0]
	shown.clear()
	for i in word.length():
		shown.append(word[i] if i < typed.length() or i in _given or not _is_letter(word[i]) else "_")


## Gives some letters away, spread through the word but never the first.
func _give_letters(word: String) -> void:
	var count := floori(word.length() * float(ctx.setting("shown")))
	for i in count:
		_given.append(1 + floori((i + 0.5) * (word.length() - 1) / count))


static func _is_letter(letter: String) -> bool:
	return not letter in [" ", "-", "'", "’", ".", ",", "!", "?", "_", ""]
