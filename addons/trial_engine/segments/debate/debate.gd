extends "../../trial/ammo_segment.gd"
## A debate. Statements drift past in a loop, and the player fires clues at marked phrases.
##
## With lanes > 1, statements in lane 1 follow one another. Those in other lanes, and noise, are shouted over the
## lane 1 statement before them. A `loud` one has to be silenced, by hitting it anywhere, before lane 1
## can be hit.

const Crossfire := preload("crossfire.gd")
const GAP := 0.15
const HIT_PAUSE := 0.1
const LANE_HEIGHT := 0.85


var lying := false
## Statements in the air: { data, index, speaker, lane, text, hits }
var flying: Array[Dictionary] = []
var focus := 0.0

var _data := {}
var _beat := -1
var _beats: Array = []  # lists of statement indexes that fly together
var _spoken := false
var _gap := 0.0
var _pause := 0.0
var _done := {}  # "statement/target" that has given its bonus or been absorbed
var _split: Crossfire
var _glass: ShaderMaterial
var _display := preload("display.gd").new()


func _init() -> void:
	gauges.free()
	gauges = _display


func wants_court() -> bool:
	_data = ctx.find("debate", config.debate)
	return not _data.get("crossfire", false)


func wants_backdrop() -> bool:
	return not _data.get("crossfire", false)


func start() -> void:
	gauges.shows_focus = true
	start_aiming()
	if _data.get("crossfire", false):
		_game = "crossfire"
		_split = Crossfire.new()
		_stage.add_child(_split)
		_split.setup(ctx, _display)
		for row: Dictionary in _data.statement:
			_split.prepare(_speaker_of(row))
	start_ammo(_data.get("ammo", []))
	_keys.visible = _data.get("show_controls", false)
	if court and Look.graphics and _data.get("backlight", true):
		_glass = ShaderMaterial.new()
		_glass.shader = preload("window.gdshader")
		court.light_seats(_glass)
	focus = float(ctx.setting("focus_time"))
	if _data.has("time_limit"):
		time_left = _data.time_limit * ctx.setting("time_scale")
	elif ctx.setting("time_limit") > 0:
		time_left = ctx.setting("time_limit")
	_build_beats()
	show_ammo()
	_next_beat()
	if court and _can_transition():
		court.advance(court.MOVE_TIME)  # Frame the first witness before the title lands.


# Fixed panels use screen coordinates. Preserve captured aiming in the moving court.
func hold_mouse(held: bool) -> void:
	if held and uses_mouse and _data.get("crossfire", false):
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	else:
		super(held)


func _unhandled_input(event: InputEvent) -> void:
	if _split and event is InputEventMouseButton and event.pressed and not _over:
		# Button events can arrive without an intervening mouse motion.
		reticle.at = event.position
	super(event)


func notice_height() -> float:
	return -size.y * 0.49 if _split else super()


func hint() -> String:
	return _data.get("hint", "")


## What the reticle is over: { statement, kind, target, at }, or {}. Noise is in front of everything.
func aimed_at() -> Dictionary:
	var ray := aim_ray()
	var order := flying.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.data.has("noise") and not b.data.has("noise"))
	var plain := {}
	for statement: Dictionary in order:
		var hit: Dictionary = statement.text.hit_test(ray[0], ray[1], ctx.setting("hit_margin"), 0.022 if _split and statement.loud else 0.0)
		if _split and hit.kind != "":
			if statement.loud:
				hit.kind = "target"
				hit.target = ""
			elif statement.lane in _split.chains.locked:
				hit.kind = "text"
		if hit.kind == "target":
			return hit.merged({ statement = statement })
		if hit.kind == "text" and plain.is_empty():
			plain = hit.merged({ statement = statement })
			if statement.data.has("noise"):
				return plain
	return plain


func shot_fired(at: Dictionary) -> void:
	if not at.is_empty():
		at.statement.text.claimed = at.kind == "target" or (_split != null and at.statement.loud)


func shot_landed(at: Dictionary) -> void:
	if not at.is_empty() and at.statement in flying:
		land(at.statement, at.get("target", ""))


## What a shot does when it lands. `target` is "" for plain words.
func land(statement: Dictionary, target: String) -> void:
	var data: Dictionary = statement.data
	if statement.text.broken:
		return
	if data.has("noise") or (target == "" and statement.loud):
		statement.text.claimed = false
		statement.hits -= 1
		sounds.effect("block" if statement.hits > 0 else "hit")
		if statement.hits > 0:
			statement.text.jolt()
			if _split:
				_split.impact(statement.lane)
		else:
			statement.text.shatter()
			if _split:
				sounds.hush_lane(statement.channel)
				_split.silence(statement.lane)
		return
	if target == "":
		statement.text.jolt()
		sounds.effect("block")
		return
	if (_split or statement.lane == 1) and flying.any(func(other: Dictionary) -> bool: return other.loud and not other.text.broken):
		statement.text.claimed = false
		statement.text.jolt()
		sounds.effect("block")
		return
	var done := "%d/%s" % [statement.index, target]
	if data.get("bonus", {}).has(target):
		_done[done] = true
		ctx.apply({ coins = data.bonus[target] })
		notice(ctx.content.term("bonus_hit") % data.bonus[target])
		sounds.effect("hit")
		statement.text.claimed = false
		statement.text.spend(target, TextStyle.color(_styles.look([]).color))
		return
	if data.get("absorb", {}).has(target):
		statement.text.claimed = false
		if _keys.visible:
			notice(ctx.content.term("absorb_instead") % Controls.name_of(ctx.content, "trial_absorb", _using_pad))
		return
	_answer(statement, target)


## Takes a marked phrase into the ammo, for one shot.
func absorb() -> void:
	var aimed := aimed_at()
	if _over or aimed.is_empty() or aimed.kind != "target" or not aimed.statement.data.get("absorb", {}).has(aimed.target):
		return
	if _split and flying.any(func(s: Dictionary) -> bool: return s.loud and not s.text.broken):
		sounds.effect("block")
		return
	absorb_phrase(aimed.statement, aimed.target)


func absorb_phrase(statement: Dictionary, target: String) -> void:
	var name: String = statement.data.absorb[target]
	_done["%d/%s" % [statement.index, target]] = true
	ammo = ammo.filter(func(shell: Dictionary) -> bool: return shell.clue != name)
	ammo.append({ clue = name, name = "\"%s\"" % statement.text.phrases.get(target, name), absorbed = true })
	loaded = ammo.size() - 1
	lying = false
	statement.text.spend(target, Look.dim)
	sounds.effect("absorb")
	show_ammo()


func choose(step: int) -> void:
	lying = false
	super(step)


## Switches between telling the truth with a clue and lying with it.
func toggle_lie() -> void:
	if can_lie():
		lying = not lying
		sounds.effect("pick")
		show_ammo()


func can_lie() -> bool:
	return ammo.size() > 0 and _data.get("lies", {}).has(ammo[loaded].clue)


func _answer(statement: Dictionary, target: String) -> void:
	if ammo.is_empty():
		statement.text.claimed = false
		return
	var kind := "weak" if statement.data.get("weak", {}).has(target) else "support"
	var answers: Dictionary = statement.data[kind][target]
	var shell := ammo[loaded]
	var outcome: String = answers.get("lie", {}).get(shell.clue, "") if lying else str(answers.get(shell.clue, ""))
	var lied := lying
	if shell.absorbed:
		ammo.remove_at(loaded)
		loaded = 0
		# Used up, so the phrase can be absorbed again.
		for key: String in _done.keys():
			var index := key.get_slice("/", 0).to_int()
			if _data.statement[index].get("absorb", {}).get(key.get_slice("/", 1), "") == shell.clue:
				_done.erase(key)
	lying = false
	show_ammo()
	if outcome == "":
		statement.text.claimed = false
		statement.text.jolt()
		mistake(ctx.content.term("wrong_clue"))
		return
	statement.text.shatter()
	if _split:
		_split.impact(statement.lane, true)
	_pause = HIT_PAUSE
	if court != null:
		court.shake()
	sounds.effect("win")
	solution_caption = ctx.content.term("call_lie" if lied else "call_" + kind)
	solution_meaning = "lie" if lied else kind
	if not _can_transition():
		banner(solution_caption)
	finish(outcome, 0.36 if _can_transition() else 1.3)


func tick(delta: float) -> void:
	_pause -= delta
	# The room can slow down or freeze; the reticle never does.
	var flow := 0.0 if _pause > 0.0 else 1.0
	var slow := not _over and Input.is_action_pressed("trial_slow") and focus > 0.0
	if slow:
		focus = maxf(focus - delta, 0.0)
		flow *= ctx.setting("focus_speed")
	else:
		focus = minf(focus + delta * ctx.setting("focus_refill"), ctx.setting("focus_time"))
	gauges.fast_forward = not slow and not _over and Input.is_action_pressed("trial_hurry")
	gauges.focus = focus / maxf(ctx.setting("focus_time"), 0.01)
	# Accelerate statements and camera travel without spending extra trial time.
	var speed := Gauges.FAST if gauges.fast_forward else 1.0
	if court != null and speed > 1.0:
		court.advance(delta * (speed - 1.0))
	if _glass and slow != _display.concentrating:
		_glass.set_shader_parameter("focus", slow)
	_display.concentrating = slow
	_run(delta * flow * speed)
	run_clock(delta * flow)

	reticle.lying = lying
	advance_aim(delta)
	if _split:
		_split.advance(delta, reticle.at / size.max(Vector2.ONE), flying, sounds, slow)


func _run(delta: float) -> void:
	# During a shot keep all panels on the same beat, even at its last frame.
	if _split and flying.any(func(s: Dictionary) -> bool: return s.text.claimed and not s.text.broken):
		return
	if _split:
		_split.stage(delta, flying)
	for statement: Dictionary in flying.duplicate():
		statement.text.advance(delta)
		if statement.text.is_finished():
			flying.erase(statement)
			statement.text.queue_free()
	if _over:
		return
	if not _spoken:
		if court == null or court.is_settling():
			_speak()
	elif flying.is_empty():
		_gap += delta
		if _gap >= _data.get("beat_gap", GAP):
			_next_beat()


func _lane(data: Dictionary) -> int:
	var lane: int = data.get("lane", 1)
	if _split:
		return clampi(lane, 1, 3)
	return lane if lane <= _data.get("lanes", 1) else 1


func _build_beats() -> void:
	_beats.clear()
	for i: int in _data.statement.size():
		var data: Dictionary = _data.statement[i]
		var alone: bool = _lane(data) == 1 and not data.has("noise")
		if alone or _beats.is_empty():
			_beats.append([i])
		else:
			_beats[-1].append(i)


func _next_beat() -> void:
	_gap = 0.0
	_spoken = false
	sounds.hush()
	if court:
		court.listen()
	for i in _beats.size():
		_beat = (_beat + 1) % _beats.size()
		var active := _open_in(_beats[_beat])
		if active.is_empty():
			continue
		var first: Dictionary = _data.statement[active[0]]
		var who := _speaker_of(first)
		_display.witness = ctx.content.get_named("character", who).get("name", "")
		_display.turn = _beat
		_display.total = _beats.size()
		if _split:
			_split.begin()
			for index: int in active:
				var row: Dictionary = _data.statement[index]
				var person := _speaker_of(row)
				_split.show_lane(_lane(row), person, _pose_of(row, person), row.get("portrait", _data.get("portrait", "")), row.get("loud", false), row.has("portrait"))
		if court != null:
			var cycle: Array = _data.get("camera_cycle", ["tilt_right", "left", "low", "tilt_left", "right"])
			var move: String = first.get("camera", cycle[_beat % cycle.size()] if cycle else "")
			court.speak(who, _pose_of(first, who), move, first.get("portrait", _data.get("portrait", "")))
		return
	_spoken = true
	_display.witness = ""


func _open_in(beat: Array) -> Array:
	var active := beat.filter(func(index: int) -> bool: return ctx.is_open(_data.statement[index]))
	if not _data.statement[beat[0]].has("noise") and active.all(func(i: int) -> bool: return _data.statement[i].has("noise")):
		return []
	return active


func _speak() -> void:
	_spoken = true
	var lanes := 0
	for index: int in _open_in(_beats[_beat]):
		_launch(index, lanes)
		lanes += 1
	if _split:
		var duration: float = _data.get("round_time", 5.0)
		for s in flying:
			duration = maxf(duration, s.text.lifetime)
		for s in flying:
			s.text.lifetime = duration


## `place` is 0 for the first statement of a beat, then 1 above, 2 below, and so on.
func _launch(index: int, place: int) -> void:
	var data: Dictionary = _data.statement[index]
	var who := _speaker_of(data)
	var character: Dictionary = ctx.content.get_named("character", who)
	var source := _text_of(data, who)
	var text := Statement.new()
	_stage.add_child(text)
	var style := _styles.look([_data.get("style"), "noise" if data.has("noise") else character.get("style"), data.get("style")])
	var loud: bool = _lane(data) > 1 and data.get("loud", false) and not data.has("noise")
	if loud:
		style.size *= 1.15
		if _split and not data.has("style"):
			style.color = "#ffdc67"
	text.max_height = 0.76 if place == 0 else 0.52
	text.target_scale = _data.get("target_scale", 1.16)
	text.motion = _styles.motion([_data.get("motion"), character.get("motion"), data.get("motion")], "left" if index % 2 == 0 else "right")
	# A voiced statement is on screen as long as it is being said; slower pace can only lengthen that.
	var said: float = sounds.voice(who, data.voice, place) if data.has("voice") and who != "" else 0.0
	if data.has("time") or said <= 0.0:
		text.lifetime = data.get("time", _styles.time_for(Markup.parse(source, _styles.named()).text)) / Options.now.pace
	else:
		text.lifetime = (said + AFTER_VOICE) / minf(Options.now.pace, 1.0)
	if text.motion.by_word:
		# The last word gets its full time too.
		text.lifetime += source.split(" ").size() * text.motion.word_delay
	# A long line covers the same path as an average one, only slower.
	text.motion.speed *= minf(1.0, _styles.timing.average_line / text.lifetime) * ctx.setting("text_speed")
	var up := 0.0 if place == 0 else LANE_HEIGHT * ceili(place / 2.0) * (1.0 if place % 2 == 1 else -1.0)
	text.home = text_place(up + 0.055)
	if _split:
		_split.place(text, _lane(data), loud, size, data.get("motion", _data.get("motion")))
	text.home.basis *= Basis(Vector3.BACK, deg_to_rad(text.motion.angle))
	text.build(source, style, _styles, data.get("support", {}).keys())
	for target: String in text.phrases:
		if _done.has("%d/%s" % [index, target]):
			text.spend(target, Look.dim if data.get("absorb", {}).has(target) else TextStyle.color(style.color))
	flying.append({ channel = place, data = data, index = index, speaker = who, lane = _lane(data), loud = loud, text = text,
			hits = data.get("hits", 1) })


func _speaker_of(data: Dictionary) -> String:
	for key: String in data:
		if ctx.content.names("character").has(key):
			return key
	return ""


func _pose_of(data: Dictionary, who: String) -> String:
	return data[who].keys()[0] if who != "" and data[who] is Dictionary else "default"


func _text_of(data: Dictionary, who: String) -> String:
	if who == "":
		return data.get("noise", "")
	return data[who].values()[0] if data[who] is Dictionary else data[who]


func show_ammo() -> void:
	_loaded_name.hide()
	_display.clues = ammo
	_display.selected = loaded
	_display.caption = ctx.content.term("lie" if lying else "loaded")
	_display.falsehood = Markup.parse(_data.lies[ammo[loaded].clue]).text if lying else ""
	_display.queue_redraw()
	show_keys()


func keys_text() -> String:
	var content := ctx.content
	var parts := [Controls.hint(content, "keys_debate_pad" if _using_pad else "keys_debate", _using_pad)]
	if can_lie():
		parts.append(Controls.hint(content, "keys_lie", _using_pad))
	if _data.statement.any(func(data: Dictionary) -> bool: return data.has("absorb")):
		parts.append(Controls.hint(content, "keys_absorb", _using_pad))
	return "   ".join(parts)


func other_press(event: InputEvent) -> void:
	if event.is_action_pressed("trial_lie"):
		toggle_lie()
	elif event.is_action_pressed("trial_absorb"):
		absorb()
	else:
		super(event)
