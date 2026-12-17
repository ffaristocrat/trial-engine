extends "../../trial/ammo_segment.gd"
## An argument held to a beat. Notes glide towards a ring, and the player presses the right button as each
## one reaches it. Enough misses cost health. Then, if there is a last phrase, a clue answers it.

const Lane := preload("lane.gd")
const Options := preload("../../ui/options.gd")

const LEAD_IN := 4  # beats before the first bar
const PERFECT := 0.4  # of the window

## { time, kind, judged }
var notes: Array[Dictionary] = []
var time := 0.0  # seconds into the song; below 0 while counting in
var misses := 0
var combo := 0

var _data := {}
var _beat := 0.5  # seconds
var _song: AudioStreamPlayer
var _last_beat := -LEAD_IN - 1
var _bar := -1
var _playing := true
var _lane := Lane.new()
var _phrase := Look.label("", 34)
var _verdict := Look.label("", 26)


func start() -> void:
	_data = ctx.find("rhythm", config.rhythm)
	_beat = 60.0 / _data.tempo
	notes = lay_out(_data.bars, _beat, _data.get("offset", 0.0))
	time = _data.get("offset", 0.0) - LEAD_IN * _beat
	var path: String = ctx.content.asset(_data.get("song", ""), ctx.graph)
	if path != "":
		_song = AudioStreamPlayer.new()
		_song.stream = load(path)
		add_child(_song)
	if court != null:
		court.speak(_data.opponent)
	_lane.notes = notes
	add_child(Look.fill(_lane))
	for label: Label in [_phrase, _verdict]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 12)
		add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_phrase.offset_top = 90
	_phrase.offset_left = 120
	_phrase.offset_right = -120
	_phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Below the lane that the notes glide along.
	_verdict.anchor_top = 0.83
	_verdict.anchor_bottom = 0.83
	_keys = corner_label(_keys, -40)
	_keys.text = ctx.content.term("keys_rhythm")


func hint() -> String:
	return _data.get("hint", "")


func notice_height() -> float:
	return 40.0


func keys_text() -> String:
	return ctx.content.term("keys_last_pad" if _using_pad else "keys_last") if _aiming else ctx.content.term("keys_rhythm")


## Turns bars of text into notes. A bar is always four beats, however many places it has.
static func lay_out(bars: Array, beat: float, offset: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in bars.size():
		var places: String = bars[i].replace(" ", "")
		for j in places.length():
			if places[j] in ["x", "o"]:
				out.append({ time = offset + (i + float(j) / places.length()) * 4.0 * beat, kind = places[j], judged = false })
	return out


## Presses a button now. The nearest note within the window is judged.
func press(kind: String) -> void:
	if _over or not _playing:
		return
	var heard := time - Options.sound_delay
	var window: float = ctx.setting("window")
	for note in notes:
		var off: float = absf(note.time - heard)
		if note.judged or off > window:
			continue
		note.judged = true
		if note.kind != kind:
			_miss()
			return
		combo += 1
		_verdict.text = "%s  x%d" % [ctx.content.term("perfect" if off < window * PERFECT else "good"), combo]
		_lane.flash = 1.0
		_lane.flash_color = Lane.COLORS[kind]
		return


func tick(delta: float) -> void:
	if not _playing:
		advance_aim(delta)
		advance_last_phrase(delta)
		return
	_keep_time(delta)
	_lane.time = time - Options.sound_delay
	_lane.flash = maxf(_lane.flash - delta * 5.0, 0.0)
	_lane.queue_redraw()
	if _over:
		return
	for note in notes:
		if not note.judged and time - Options.sound_delay - note.time > ctx.setting("window"):
			note.judged = true
			_miss()
	var bar := floori((time - _data.get("offset", 0.0)) / (_beat * 4.0))
	if bar != _bar and bar >= 0:
		_bar = bar
		var phrases: Array = _data.get("phrases", [])
		_phrase.text = Markup.parse(phrases[bar]).text if bar < phrases.size() else ""
		if court != null and bar > 0 and bar % 2 == 0:
			court.speak(_data.opponent, "default", Courtroom.AUTOMATIC[bar % Courtroom.AUTOMATIC.size()])
	if bar >= _data.bars.size():
		_end()


## The game's own clock, nudged to follow the song, which is what the player hears.
func _keep_time(delta: float) -> void:
	time += delta
	if _song != null:
		if time >= 0.0 and not _song.playing and _last_beat < 0:
			_song.play(time)
		elif _song.playing:
			var really := _song.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
			time = lerpf(time, really, 0.1) if absf(really - time) < 0.2 else really
	var beat := floori((time - _data.get("offset", 0.0)) / _beat)
	if beat > _last_beat:
		_last_beat = beat
		# Without a song, and while counting in, the engine beats time itself.
		if _song == null or beat < 0:
			sounds.effect("bar" if posmod(beat, 4) == 0 else "beat")


func _miss() -> void:
	misses += 1
	combo = 0
	_verdict.text = ctx.content.term("missed")
	if misses % int(ctx.setting("misses_allowed")) == 0:
		mistake(ctx.content.term("missed"))


func _end() -> void:
	_playing = false
	_lane.visible = false
	_phrase.text = ""
	_verdict.text = ""
	if _song != null:
		create_tween().tween_property(_song, "volume_db", -40.0, 1.0)
	if not _data.has("final"):
		sounds.effect("win")
		finish("won", 0.8)
		return
	if court != null:
		court.speak(_data.opponent, "default", "push_in")
	start_aiming()
	start_ammo(_data.get("ammo", []))
	start_last_phrase(_data.final, _data.opponent)


func _notification(what: int) -> void:
	super(what)
	if _song != null and what in [NOTIFICATION_DISABLED, NOTIFICATION_ENABLED]:
		_song.stream_paused = what == NOTIFICATION_DISABLED


func _unhandled_input(event: InputEvent) -> void:
	if not _playing:
		super(event)
		return
	if event.is_echo() or (event is InputEventJoypadMotion and not (event.is_action("trial_fire") and Input.is_action_just_pressed("trial_fire"))):
		return
	if event.is_action_pressed("trial_fire") or event.is_action_pressed("ui_left"):
		press("x")
	elif event.is_action_pressed("trial_absorb") or event.is_action_pressed("ui_right"):
		press("o")
