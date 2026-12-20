extends "../../trial/trial_segment.gd"
## A battle in time to music. Beats close in on four buttons; some are held, some are mashed. Each one
## hit wears the opponent down. Every stage is faster, and repeats until its share of their health is gone.
## Enough hits in a row fill a meter for fever, when any button will do. At the end, four pieces of a clue
## are put together in order. If that fails, the opponent recovers and has to be worn down again.

const Pads := preload("pads.gd")

const LEAD_IN := 4  # beats before a stage begins
const PERFECT := 0.4  # of the window
const BUTTONS := ["l", "d", "u", "r"]
const ACTIONS := [["trial_beat_left", "l"], ["trial_beat_down", "d"], ["trial_beat_up", "u"], ["trial_beat_right", "r"]]
const WEIGHT := { tap = 1.0, hold = 2.0, mash = 2.0 }  # what each kind does to the opponent
const FOR_GOOD := 0.7  # how much of that a hit that is only good does

## { time, end, kind, started, done, presses, need }. `kind` is a button, or "*" for mashing.
var notes: Array[Dictionary] = []
var time := 0.0  # seconds into the stage's song; below the offset while counting in
var stage := -1
var misses := 0
var combo := 0
var opponent_health := 1.0
var fever := 0.0  # from 0 to 1
var fever_left := 0.0  # seconds
## The last part: pieces placed so far, and which button holds which piece.
var assembling := false
var placed := 0
var order := {}  # button -> place in the right order

var _arena := preload("arena.gd").new()
var _data := {}
var _beat := 0.5
var _length := 0.0  # seconds that a stage's bars last
var _offset := 0.0
var _song: AudioStreamPlayer
var _song_from := 0.0  # when the song last began
var _song_at := 0.0  # how far into it we were
var _passes := 0  # times the bars of this stage have been laid out
var _total := 1.0  # what one pass would do to the opponent
var _last_beat := 0
var _bar := -1
var _hold := 0.0  # a pause between parts
var _then: Callable
var _pads := Pads.new()
var _phrase := Look.label("", 32)
var _verdict := Look.label("", 26)
var _slots := Look.label("", 34, Look.accent)
var _keys := Look.label("", 17)


func wants_court() -> bool:
	return false


func start() -> void:
	_data = ctx.find("rhythm", config.rhythm)
	_arena.setup(ctx, _data)
	add_child(Look.fill(_arena))
	move_child(_arena, 0)
	_song = AudioStreamPlayer.new()
	_song.bus = "Music"
	add_child(_song)
	ctx.hush()
	gauges.hide()
	_pads.gauges = gauges
	_pads.player_name = ctx.content.get_named("character",ctx.player()).get("name",ctx.player())
	var bust: String = ctx.content.asset(_data.get("rebuttal", ""),ctx.graph)
	if bust != "":
		_pads.portrait = load(bust)
	_pads.stages = _data.stage.size()
	_pads.opponent = ctx.content.get_named("character", _data.opponent).get("name", "")
	add_child(Look.fill(_pads))
	for label: Label in [_phrase, _verdict, _slots]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Look.outline(label, 12)
		add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_phrase.anchor_top = 0.40
	_phrase.offset_top = 0
	_phrase.add_theme_color_override("font_color", Color("ffd4de"))
	if Look.title_font != null:
		_phrase.add_theme_font_override("font",Look.title_font)
	_phrase.offset_left = 340
	_phrase.offset_right = -340
	_phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_verdict.anchor_left = 0.72
	_verdict.anchor_top = 0.06
	_verdict.anchor_bottom = 0.06
	_slots.anchor_top = 0.59
	_slots.offset_top = 0
	Look.chip(_keys)
	_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_keys)
	_keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_keys.offset_left = 24
	_keys.offset_bottom = -12
	_keys.offset_top = -12
	_show_keys()
	_begin_stage(0)


func hint() -> String:
	return _data.get("hint", "")


func notice_height() -> float:
	return -90.0


## The top button of a gamepad opens the handbook elsewhere, but here it keeps time.
func can_open_handbook() -> bool:
	return false


func in_fever() -> bool:
	return fever_left > 0.0


## Turns bars of text into notes. A bar is always four beats, however many places it has.
static func lay_out(bars: Array, beat: float, offset: float, mash_rate: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in bars.size():
		var places: String = bars[i].replace(" ", "")
		for j in places.length():
			var each := 4.0 * beat / places.length()
			var at := offset + i * 4.0 * beat + j * each
			if places[j] in "ldur*":
				# A mash always lasts at least its own place. A tap has no length until a hold follows it.
				out.append({ bar = i, time = at, end = at + each if places[j] == "*" else at, kind = places[j],
						started = false, done = false, presses = 0, need = 0 })
			elif places[j] == "-" and out.size() > 0:
				out[-1].end = at + each
	for note in out:
		if note.kind == "*":
			note.need = maxi(roundi((note.end - note.time) * mash_rate), 2)
	return out


func press(button: String) -> void:
	_pads.held[button] = true
	if _over or _hold > 0.0:
		return
	if assembling:
		_place(button)
		return
	var now := _heard()
	for note in notes:
		# A mash takes every press for as long as it lasts.
		if note.kind == "*" and not note.done and now >= note.time - ctx.setting("window") and now <= note.end:
			note.presses += 2 if in_fever() else 1
			_light(button)
			if note.presses >= note.need:
				note.done = true
				_hit(WEIGHT.mash, "perfect")
			return
	var window: float = ctx.setting("window")
	for note in notes:
		var off: float = absf(note.time - now)
		if note.done or note.started or note.kind == "*" or off > window:
			continue
		if note.kind != button and not in_fever():
			note.done = true
			_miss()
			return
		_light(note.kind)
		var verdict := "perfect" if in_fever() or off < window * PERFECT else "good"
		if note.end > note.time:
			note.started = true
			note.button = button
			_verdict.text = ctx.content.term("hold_on")
		else:
			note.done = true
			_hit(WEIGHT.tap * (1.0 if verdict == "perfect" else FOR_GOOD), verdict)
		return


func release(button: String) -> void:
	_pads.held.erase(button)
	if _over or assembling:
		return
	for note in notes:
		if note.started and not note.done and note.button == button and not in_fever():
			note.done = true
			# Letting go a little early is as good as letting go in time.
			if note.end - _heard() <= ctx.setting("window") * 1.5:
				_hit(WEIGHT.hold, "good")
			else:
				_miss()


## Starts fever, if enough has been hit in a row.
func start_fever() -> void:
	if fever < 1.0 or in_fever() or assembling or _over:
		return
	fever = 0.0
	fever_left = ctx.setting("fever_time")
	sounds.effect("win")
	_verdict.text = ctx.content.term("fever")


func tick(delta: float) -> void:
	_arena.advance(delta, (_heard() - _offset) / _beat, _hold, in_fever(), opponent_health)
	_pads.time = _heard()
	_pads.fever = fever
	_pads.fever_left = fever_left / ctx.setting("fever_time")
	_pads.combo = combo
	_pads.health = opponent_health
	_pads.advance(delta)
	if _over:
		return
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0:
			_then.call()
		return
	if assembling:
		run_clock(delta)
		return
	_keep_time(delta)
	fever_left = maxf(fever_left - delta, 0.0)
	_judge_passed()
	if _over or _hold > 0.0:
		return
	var bar := floori((time - _offset) / (_beat * 4.0))
	if bar != _bar and bar >= 0:
		_bar = bar
		var phrases: Array = _data.stage[stage].get("phrases", [])
		var line: int = bar % _data.stage[stage].bars.size()
		# Bars without targets still need to carry their dialogue.
		var silent := RegEx.create_from_string("[lrdu*]").search(_data.stage[stage].bars[line]) == null
		_phrase.text = Markup.parse(phrases[line]).text if silent and line < phrases.size() else ""
	if time > _offset + _passes * _length - Pads.AHEAD - 0.5:
		_add_pass()


## The song as the player hears it, which may be a little late.
func _heard() -> float:
	return time - Options.sound_delay


## The game's own clock, nudged to follow the song.
func _keep_time(delta: float) -> void:
	time += delta
	if _song.stream != null:
		if time >= 0.0 and not _song.playing:
			# At the start, and again if the song runs out before the stage is won.
			if _song_at > 0.0:
				# It ended a frame ago at most, so go by its length and not by when that was noticed.
				var ended := _song_from + _song.stream.get_length()
				_song_from = ended if absf(time - ended) < 0.2 else time
			else:
				_song_from = 0.0
			_song_at = 0.0
			_song.play(maxf(time - _song_from, 0.0))
		elif _song.playing:
			var at := _song.get_playback_position()
			if at < _song_at - 1.0:
				_song_from += _song_at  # it has looped
			_song_at = at
			var really := _song_from + at + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
			if absf(really - time) < 0.2:
				time = lerpf(time, really, 0.1)
	var beat := floori((time - _offset) / _beat)
	if beat != _last_beat:
		_last_beat = beat
		# Without a song, and while counting in, the engine beats time itself.
		if _song.stream == null or beat < 0:
			sounds.effect("bar" if posmod(beat, 4) == 0 else "beat")


func _judge_passed() -> void:
	var now := _heard()
	for note in notes:
		if _hold > 0.0 or _over:
			return
		if note.kind == "*" and not note.done and Options.now.hold_to_mash and now >= note.time and _pads.held.size() > 0:
			# Holding any button down is as good as mashing it.
			note.presses += 1
			if now >= note.time + (note.end - note.time) * 0.6:
				note.done = true
				_hit(WEIGHT.mash, "perfect")
			continue
		if note.done:
			continue
		if note.started:
			if now >= note.end:
				note.done = true
				_light(note.kind)
				_hit(WEIGHT.hold, "perfect")
		elif now > (note.end if note.kind == "*" else note.time + ctx.setting("window")):
			note.done = true
			_miss()


func _hit(weight: float, verdict: String) -> void:
	_arena.impact = 1.0
	combo += 1
	if not in_fever():
		fever = minf(fever + 1.0 / ctx.setting("fever_hits"), 1.0)
	_verdict.text = "%s  x%d" % [ctx.content.term(verdict), combo]
	sounds.effect("pick")
	var count: int = _data.stage.size()
	opponent_health -= weight / (_total * ctx.setting("needed") * count)
	var enough := 1.0 - float(stage + 1) / count
	if opponent_health <= enough + 0.0001:
		opponent_health = maxf(enough, 0.0)
		_end_stage()


func _miss() -> void:
	misses += 1
	combo = 0
	if not in_fever():
		fever = maxf(fever - 0.25, 0.0)
	_verdict.text = ctx.content.term("missed")
	if misses % int(ctx.setting("misses_allowed")) == 0:
		mistake(ctx.content.term("keep_time"))


func _light(button: String) -> void:
	if button in BUTTONS:
		_pads.strike(button)


func _begin_stage(to: int) -> void:
	stage = to
	assembling = false
	_pads.pieces = {}
	_slots.text = ""
	time_left = -1.0
	gauges.time_left = -1.0
	var data: Dictionary = _data.stage[stage]
	_beat = 60.0 / data.tempo
	_offset = data.get("offset", 0.0)
	_length = data.bars.size() * 4.0 * _beat
	var path: String = ctx.content.asset(data.get("song", _data.get("song", "")), ctx.graph)
	_song.stop()
	_song.stream = load(path) if path != "" else null
	_verdict.text = ""
	_arena.enter(stage)
	banner(ctx.content.term("stage") % (stage + 1))
	create_tween().tween_property(_banner, "modulate:a", 0.0, 0.4).set_delay(0.8)
	time = _offset - LEAD_IN * _beat
	_song_from = 0.0
	_song_at = 0.0
	_bar = -1
	_last_beat = -LEAD_IN - 1
	notes = []
	_passes = 0
	_add_pass()
	_total = 0.0
	for note in notes:
		_total += WEIGHT.mash if note.kind == "*" else WEIGHT.hold if note.end > note.time else WEIGHT.tap
	_show_keys()


## Lays out the stage's bars once more, straight after the last time. The next pass is added before this
## one ends, so that its first beats can be seen coming.
func _add_pass() -> void:
	notes = notes.filter(func(note: Dictionary) -> bool: return not note.done)
	var data: Dictionary = _data.stage[stage]
	var phrases: Array = data.get("phrases", [])
	var chart := lay_out(data.bars, _beat, _offset + _passes * _length, ctx.setting("mash_rate"))
	var cursor := 0
	for i in data.bars.size():
		var first := cursor
		while cursor < chart.size() and chart[cursor].bar == i:
			cursor += 1
		var bar := chart.slice(first,cursor)
		var line: String = Markup.parse(phrases[i]).text if i < phrases.size() else ""
		var words := line.split(" ", false)
		var absolute_bar: int = i + _passes * data.bars.size()
		var side := (stage + floori(absolute_bar / (2.0 if stage == 0 else 1.0))) % 2
		if not _arena.moving():
			side = 1
		for j in bar.size():
			var note: Dictionary = bar[j]
			var start := ceili(float(j)*words.size()/bar.size())
			var stop := ceili(float(j+1)*words.size()/bar.size())
			note.word = " ".join(words.slice(start,stop))
			var row := (first+j+_passes*chart.size())%3
			var x := 0.22 + (0.065 if row%2 else -0.01)
			note.at = Vector2(1-x if side == 0 else x, 0.29 + row*0.195)
		notes.append_array(bar)
	_passes += 1
	_pads.notes = notes


func _end_stage() -> void:
	notes = []
	_pads.notes = notes
	_phrase.text = ""
	fever_left = 0.0
	sounds.effect("hit")
	_arena.impact = 1.0
	_song.stop()
	_hold = 0.7
	_then = _begin_stage.bind(stage + 1) if stage + 1 < _data.stage.size() else _begin_last


## The last part. The pieces are dealt out to the buttons at random.
func _begin_last() -> void:
	assembling = true
	placed = 0
	var places := [0, 1, 2, 3]
	places.shuffle()
	_pads.pieces = {}
	for i in 4:
		order[BUTTONS[i]] = places[i]
		_pads.pieces[BUTTONS[i]] = Markup.parse(_data.final.pieces[places[i]]).text
	time_left = ctx.setting("final_time")
	_phrase.text = Markup.parse(_data.final.text).text
	_verdict.text = ""
	_arena.finale = true
	_show_slots()
	_show_keys()


func _place(button: String) -> void:
	if not _pads.pieces.has(button):
		return
	if order[button] != placed:
		_fail_last(ctx.content.term("wrong_order"))
		return
	placed += 1
	_light(button)
	_pads.pieces.erase(button)
	sounds.effect("hit")
	_show_slots()
	if placed == 4:
		_slots.hide()
		_keys.hide()
		_phrase.text = ""
		_arena.impact = 1.0
		sounds.effect("win")
		var clue: String = _data.final.get("clue", "")
		_banner.text = ctx.content.get_named("clue", clue).get("name", ctx.content.term("call_weak")) if clue != "" else ctx.content.term("call_weak")
		_banner.hide()
		if _can_transition():
			solution_caption = _banner.text
			finish("won", 0.32)
			return
		_pads.finish_text = _banner.text
		if _arena.moving():
			_pads.entrance = 1.0
			create_tween().tween_property(_pads, "entrance", 0.0, 0.18).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		finish("won", 1.4)


## The opponent wins some health back, and has to be worn down again from the last stage.
func _fail_last(why: String) -> void:
	opponent_health = minf(opponent_health + ctx.setting("recover"), 1.0)
	assembling = false
	time_left = -1.0
	gauges.time_left = -1.0
	gauges.queue_redraw()
	_pads.pieces = {}
	_phrase.text = ""
	_slots.text = ""
	mistake(why)
	_hold = 1.1
	_then = _begin_stage.bind(_data.stage.size() - 1)


## Running out of time in the last part is a failed try, not a lost battle.
func run_clock(delta: float) -> void:
	if Options.no_clock():
		return
	time_left = maxf(time_left - delta, 0.0)
	gauges.time_left = time_left
	gauges.queue_redraw()
	if time_left == 0.0:
		_fail_last(ctx.content.term("out_of_time"))


func _show_slots() -> void:
	var words := []
	for i in 4:
		words.append(Markup.parse(_data.final.pieces[i]).text if i < placed else "___")
	_slots.text = "  ".join(words)


func _show_keys() -> void:
	var term := "keys_pieces" if assembling else "keys_rhythm"
	_keys.text = Controls.hint(ctx.content, term, _pads.using_pad).replace("   ", "\n")
	for action: Array in ACTIONS:
		var key := Controls.name_of(ctx.content, action[0], _pads.using_pad)
		if not _pads.using_pad:
			# Prefer the compact physical key when both it and an arrow are bound.
			for event in InputMap.action_get_events(action[0]):
				if event is InputEventKey and event.physical_keycode >= KEY_A and event.physical_keycode <= KEY_Z:
					key = OS.get_keycode_string(event.physical_keycode)
					break
		_pads.letters[action[1]] = key
	_pads.ready_text = Controls.hint(ctx.content, "fever_ready", _pads.using_pad)


func _notification(what: int) -> void:
	super(what)
	if what in [NOTIFICATION_DISABLED, NOTIFICATION_ENABLED] and _song != null:
		_song.stream_paused = what == NOTIFICATION_DISABLED


func _input(event: InputEvent) -> void:
	var pad := event is InputEventJoypadButton
	if (pad or event is InputEventKey or event is InputEventMouseButton) and pad != _pads.using_pad:
		_pads.using_pad = pad
		_show_keys()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	for action: Array in ACTIONS:
		if event.is_action_pressed(action[0]):
			press(action[1])
		elif event.is_action_released(action[0]):
			release(action[1])
	if event.is_action_pressed("trial_fever"):
		start_fever()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# The buttons on the screen can be clicked or touched as well.
		if event.pressed:
			var button := _pads.button_at(event.position)
			if button != "":
				press(button)
		else:
			for button: String in _pads.held.keys():
				release(button)
