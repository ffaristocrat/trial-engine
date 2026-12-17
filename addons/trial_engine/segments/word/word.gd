extends "../../trial/aim_segment.gd"
## Spells an answer. Letters drift through the room, and the player shoots the next one each time.

const Statement := preload("../../trial/statement.gd")
const TextStyle := preload("../../trial/text_style.gd")

const MOST_LETTERS := 8
const EVERY := 0.55  # seconds between letters
const ACROSS := 5.6  # metres from one side to the other
const ROWS := [0.1, 0.85, -0.3, 0.47]
const LETTER_SIZE := 2.3

## The word so far, in capitals.
var typed := ""
## Letters in the air: { text, letter }
var flying: Array[Dictionary] = []

var _styles: TextStyle
var _answers := {}  # word in capitals -> outcome
var _given: Array = []  # places in the word that are filled in from the start
var _next_in := 0.0
var _count := 0
var _slots := Look.label("", 46)
var _prompt := Look.label("", 28)


func start() -> void:
	_styles = TextStyle.new(ctx.content)
	for word: String in config.answers:
		var to: Variant = config.answers[word]
		if to is String or ctx.is_open(to):
			_answers[word.to_upper()] = to if to is String else to.outcome
	if _answers.size() == 1:
		_give_letters(_answers.keys()[0])
	if ctx.setting("time_limit") > 0:
		time_left = ctx.setting("time_limit")
	if court != null:
		court.look(ctx.player(), "wide")
	start_aiming()
	var back := Look.panel(Color(0.04, 0.045, 0.08, 0.86), 14)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	back.offset_left = 180
	back.offset_right = -180
	back.offset_top = 56
	_prompt.text = Markup.parse(config.word).text
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.add_child(_prompt)
	_slots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slots.add_theme_color_override("font_outline_color", Color.BLACK)
	_slots.add_theme_constant_override("outline_size", 14)
	_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slots)
	_slots.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_slots.offset_top = -120
	_fill()


func keys_text() -> String:
	return ctx.content.term("keys_word_pad" if _using_pad else "keys_word")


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
		if court != null:
			court.shake()
		finish(_answers[typed], 1.0)
	return true


func aimed_at() -> Dictionary:
	var ray := aim_ray()
	for letter: Dictionary in flying:
		var hit: Dictionary = letter.text.hit_test(ray[0], ray[1], 0.05)
		if hit.kind == "target":
			return hit.merged({ letter = letter })
	return {}


func shot_fired(at: Dictionary) -> void:
	if not at.is_empty():
		at.letter.text.claimed = true


func shot_landed(at: Dictionary) -> void:
	if at.is_empty() or not at.letter in flying:
		return
	at.letter.text.claimed = false
	if spell(at.letter.letter):
		at.letter.text.shatter()
	else:
		at.letter.text.jolt()


func tick(delta: float) -> void:
	for letter: Dictionary in flying.duplicate():
		letter.text.advance(delta)
		if letter.text.is_finished():
			flying.erase(letter)
			letter.text.queue_free()
	advance_aim(delta)
	run_clock(delta)
	_next_in -= delta
	if not _over and _next_in <= 0.0 and flying.size() < MOST_LETTERS and (court == null or court.is_settling()):
		_next_in = EVERY
		_throw(_pick_letter())


## A letter that is needed, if none is in the air, or else any.
func _pick_letter() -> String:
	var needed := wanted()
	var in_air := flying.filter(func(letter: Dictionary) -> bool: return not letter.text.broken).map(func(letter: Dictionary) -> String: return letter.letter)
	if needed.size() > 0 and not needed.any(func(letter: String) -> bool: return letter in in_air):
		return needed.pick_random()
	var others: String = config.get("decoys", "").to_upper()
	for word: String in _answers:
		others += word
	if not config.has("decoys") and others.is_valid_ascii_identifier():
		others += "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	var letters := Array(others.split("")).filter(func(letter: String) -> bool: return _is_letter(letter) and not letter in in_air)
	return letters.pick_random() if letters.size() > 0 else needed.pick_random()


func _throw(letter: String) -> void:
	var text := Statement.new()
	_stage.add_child(text)
	# Everything in a row goes the same way at the same speed, so that letters never cover each other.
	var row := _count % ROWS.size()
	var speed: float = ctx.setting("letter_speed") * (0.85 + 0.12 * row)
	text.motion = _styles.motion([{ use = "slide", angle = 0.0, speed = speed }], "left" if row % 2 == 0 else "right")
	text.lifetime = ACROSS / speed
	text.home = text_place(ROWS[row])
	_count += 1
	text.build("[a]%s[/a]" % letter, _styles.look([{ size = LETTER_SIZE, target_color = "white" }]), _styles, [])
	flying.append({ text = text, letter = letter })


## Moves past anything that does not have to be shot: spaces, hyphens, and letters that are given.
func _fill() -> void:
	while true:
		var next := wanted()
		if next.size() != 1 or (_is_letter(next[0]) and not typed.length() in _given):
			break
		typed += next[0]
	var word: String = possible()[0]
	var shown := []
	for i in word.length():
		shown.append(word[i] if i < typed.length() or i in _given or not _is_letter(word[i]) else "_")
	_slots.text = " ".join(shown)


## Gives some letters away, spread through the word but never the first.
func _give_letters(word: String) -> void:
	var count := floori(word.length() * float(ctx.setting("shown")))
	for i in count:
		_given.append(1 + floori((i + 0.5) * (word.length() - 1) / count))


static func _is_letter(letter: String) -> bool:
	return not letter in [" ", "-", "'", "’", ".", ",", "!", "?", "_", ""]
