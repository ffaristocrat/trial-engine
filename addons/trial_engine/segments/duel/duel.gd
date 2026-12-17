extends "../../trial/ammo_segment.gd"
## One against one. The opponent throws phrases that grow as they come closer, and the player sweeps
## across each to cut it down before it arrives. Once every round is over, the right clue ends it.

const Blade := preload("../../trial/blade.gd")

const BETWEEN := 0.9  # seconds between rounds
const CLOSING := 0.8  # seconds before the last phrase
const EVERY := 0.65  # of a phrase's time, until the next one comes
const LEAST_SWEEP := 60.0  # pixels that make a cut
const LONGEST_SWEEP := 520.0  # unless the player can move freely
const LONG_PHRASE := 26  # letters; longer ones take two cuts
const PLACES := [Vector2(-0.45, 0.4), Vector2(0.45, 0.15), Vector2(0, 0.65), Vector2(-0.4, 0.0), Vector2(0.4, 0.55)]
const VIEWS := ["close", "tilt_left", "low", "tilt_right", "steady"]

## Phrases on their way: { text, hits, cut_by }
var flying: Array[Dictionary] = []
var round_now := -1

var _data := {}
var _waiting: Array = []  # phrases of this round still to come
var _wait := 0.0
var _count := 0
var _closing := 0.0
var _sweep := 0  # counts sweeps, so that one sweep cuts a phrase only once
var _sweeping := false
var _swept := 0.0
var _last_at := Vector2.ZERO
var _blade := Blade.new()


func start() -> void:
	_data = ctx.find("duel", config.duel)
	start_aiming()
	start_ammo(_data.get("ammo", []))
	add_child(Look.fill(_blade))
	time_left = ctx.setting("time_limit")
	_last_at = reticle.at
	_next_round()


func hint() -> String:
	return _data.get("hint", "")


func in_rounds() -> bool:
	return last_phrase == null


func keys_text() -> String:
	var kind := "keys_duel" if in_rounds() else "keys_last"
	return Controls.hint(ctx.content, kind + "_pad" if _using_pad and kind == "keys_last" else kind, _using_pad)


## In the rounds, the button draws the blade instead of firing.
func fire() -> void:
	if not in_rounds():
		super()


func other_press(event: InputEvent) -> void:
	if not in_rounds():
		super(event)


func tick(delta: float) -> void:
	for phrase: Dictionary in flying.duplicate():
		phrase.text.advance(delta)
		if phrase.text.is_finished():
			flying.erase(phrase)
			if not phrase.text.broken and not _over:
				mistake(ctx.content.term("got_through"))
			phrase.text.queue_free()
	advance_aim(delta)
	if in_rounds():
		_draw_blade()
		_run_round(delta)
	else:
		advance_last_phrase(delta)
	run_clock(delta)


## Cuts whatever lies between two points on the screen.
func sweep(from: Vector2, to: Vector2) -> void:
	for phrase: Dictionary in flying:
		if phrase.cut_by == _sweep or phrase.text.broken or not _crosses(from, to, bounds(phrase.text)):
			continue
		phrase.cut_by = _sweep
		phrase.hits -= 1
		if phrase.hits > 0:
			phrase.text.jolt()
			sounds.effect("block")
		else:
			phrase.text.shatter()
			sounds.effect("hit")


## The part of the screen a phrase covers.
func bounds(text: Statement) -> Rect2:
	var out := Rect2()
	for area: Dictionary in text.areas:
		for corner: Vector2 in [area.rect.position, area.rect.end]:
			var at := _camera.unproject_position(text.to_global(Vector3(corner.x, corner.y, 0)))
			out = Rect2(at, Vector2.ZERO) if out == Rect2() else out.expand(at)
	return out


static func _crosses(from: Vector2, to: Vector2, box: Rect2) -> bool:
	if box.has_point(from) or box.has_point(to):
		return true
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i + 1) % 4]) != null:
			return true
	return false


func _draw_blade() -> void:
	var held := not _over and Input.is_action_pressed("trial_fire")
	if held and not _sweeping:
		_sweep += 1
		_swept = 0.0
	_sweeping = held
	var moved := reticle.at.distance_to(_last_at)
	if held and moved > 1.0:
		_swept += moved
		if ctx.setting("free_aim") or _swept <= LONGEST_SWEEP:
			_blade.add(reticle.at)
			if _swept >= LEAST_SWEEP:
				sweep(_last_at, reticle.at)
	_last_at = reticle.at


func _run_round(delta: float) -> void:
	if _over:
		return
	if _closing > 0.0:
		_closing -= delta
		if _closing <= 0.0:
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
		banner(ctx.content.term("last_word"))
		create_tween().tween_property(_banner, "modulate:a", 0.0, 0.3).set_delay(CLOSING)
		if court != null:
			court.speak(_data.opponent, "default", "push_in")
		_closing = CLOSING + 0.3
		return
	_waiting = _data.rounds[round_now].duplicate()
	_wait = BETWEEN


func _throw(phrase: Variant) -> void:
	var data: Dictionary = phrase if phrase is Dictionary else { text = phrase }
	var character: Dictionary = ctx.content.get_named("character", _data.opponent)
	var plain: String = Markup.parse(data.text, _styles.named()).text
	var text := Statement.new()
	_stage.add_child(text)
	text.motion = _styles.motion([{ use = "rush", angle = 0.0 }, data.get("motion")], "left" if _count % 2 == 0 else "right")
	text.lifetime = maxf(_styles.time_for(plain) * 0.6, 1.8) * ctx.setting("phrase_time")
	var place: Vector2 = PLACES[_count % PLACES.size()]
	_count += 1
	text.home = text_place(place.y)
	text.home.origin += text.home.basis.x * place.x
	text.build(data.text, _styles.look([character.get("style"), data.get("style")]), _styles, [])
	flying.append({ text = text, hits = data.get("hits", 2 if plain.length() > LONG_PHRASE else 1), cut_by = -1 })
	_wait = text.lifetime * EVERY
