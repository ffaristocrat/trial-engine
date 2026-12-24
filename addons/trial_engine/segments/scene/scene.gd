extends Segment
## Plays a dialogue scene: lines one by one, commands in between, and choices.

const Look := preload("../../ui/look.gd")
const Options := preload("../../ui/options.gd")
const TextStyle := preload("../../trial/text_style.gd")
const Markup := preload("../../stage/markup.gd")
const Portraits := preload("../../stage/portraits.gd")
const Sounds := preload("../../stage/sounds.gd")

const Courtroom := preload("../../trial/courtroom.gd")

const LETTERS_PER_SECOND := 45.0
const TEXT_SIZE := 26
const MOST_ON_STAGE := 3
const BOX_HEIGHT := 180.0  # for the usual text size: the bottom quarter of the screen
const TEXT_INSET := 150.0  # pixels between the sides of the screen and the text
const AFTER_VOICE := 0.5  # seconds a voiced line stays once it has been said, when it moves on by itself

## Set before `begin` to play over a room: nothing is drawn behind, and characters `in_view`
## already get no portrait.
var over_room := false
var in_view: Array = []

var _ctx: SegmentContext
var _court: Courtroom  # in a trial, the scene is played there
var _data := {}
var _todo: Array = []  # what is left to play; a branch goes in front
var _letters := 0.0
var _typing := false
var _over := false
var _on_stage: Array[String] = []
var _pictures := {}  # character -> TextureRect
var _portraits: Portraits
var _sounds: Sounds
var _background := TextureRect.new()
var _stage := HBoxContainer.new()
var _box := Control.new()  # a full-width ink band with a paper rule on top
var _name := Look.label("", 22, Look.accent)  # a tab at the slant, in the speaker's own colour
var _text := RichTextLabel.new()
var _caption := Look.label("", 18, Look.dim)
var _advance := Control.new()
var _scroll: ScrollContainer
var _choices := Look.column(10)
var _reads_for := 0.0  # seconds until a line moves on by itself
var _voice_left := 0.0  # seconds of the line still being said


func begin(config: Dictionary, ctx: SegmentContext) -> void:
	_ctx = ctx
	_data = ctx.find("scene", config.scene)
	_todo = _data.get("lines", []).duplicate()
	_portraits = Portraits.new(ctx.content)
	_sounds = Sounds.new(ctx.content)
	add_child(_sounds)
	_build()
	_next()


## What is on screen, for tests.
func choices() -> Array:
	return _choices.get_children().filter(func(child: Node) -> bool: return not child.is_queued_for_deletion())


func advance() -> void:
	if _over or choices().size() > 0:
		return
	if not _typing:
		_caption.visible = false
	if _typing:
		_letters = INF
		_show_letters()
	else:
		_next()


func _unhandled_input(event: InputEvent) -> void:
	if Look.is_advance(event):
		get_viewport().set_input_as_handled()
		advance()


func _process(delta: float) -> void:
	if _court != null:
		_court.advance(delta)
	_voice_left -= delta
	if _advance.visible and _bobs():
		_advance.queue_redraw()
	if _typing:
		_letters += delta * Options.letters_per_second(LETTERS_PER_SECOND)
		_show_letters()
	elif Options.now.auto_read and not _over and _box.visible and choices().is_empty() and _voice_left <= 0.0:
		_reads_for -= delta
		if _reads_for <= 0.0:
			_next()


func _bobs() -> bool:
	return not Options.now.calm and Look.response > 0


func _show_letters() -> void:
	_typing = _letters < _text.get_total_character_count()
	_text.visible_characters = int(_letters) if _typing else -1
	_advance.visible = Look.graphics and not _typing and not Options.now.auto_read
	if _advance.visible:
		Look.reveal(_advance)


func _next() -> void:
	_sounds.hush()
	_voice_left = 0.0
	while _todo.size() > 0:
		var line: Dictionary = _todo.pop_front()
		if not _ctx.is_open(line):
			continue
		_ctx.apply(line)
		if line.has("caption"):
			_caption.text = "[ %s ]" % Markup.parse(line.caption).text
			_caption.visible = Options.now.captions
		if line.has("sound"):
			_sounds.play(line.sound)
		if line.has("music"):
			_ctx.music(line.music)
		if line.has("background"):
			_show_background(line.background)
		if line.has("outcome"):
			_finish(line.outcome)
			return
		if line.has("text"):
			_say("", "", line.text)
			return
		for key: String in line:
			if _ctx.content.find("character", key, _ctx.from) != "":
				var speech: Variant = line[key]
				var pose: String = speech.keys()[0] if speech is Dictionary else "default"
				_say(key, pose, speech[pose] if speech is Dictionary else speech)
				if _court != null:
					_court.speak(key, pose, line.get("camera", ""))
				if line.has("voice"):
					# A voiced line is on screen as long as it is being said.
					_voice_left = _sounds.voice(key, line.voice)
					if _voice_left > 0.0:
						_reads_for = AFTER_VOICE
				return
		if line.has("camera") and _court != null:
			_court.look(line.get("target", _court.speaker), line.camera)
		if line.has("choice") and _offer(line.choice):
			return
		for name: String in _ctx.content.line_settings():
			if line.has(name):
				_box.visible = false
				_over = true
				await _command(name, line[name])
				_over = false
		if line.has("wait"):
			_box.visible = false
			_over = true
			await get_tree().create_timer(line.wait).timeout
			_over = false
	_finish("done")


## Acts on a setting that the game's own kind of scene adds to a line: one listed under [line] in its
## segment.toml. The scene waits, with its text box hidden, until this returns.
func _command(_name: String, _value: Variant) -> void:
	pass


## A picture behind everyone. "" goes back to none.
func _show_background(name: String) -> void:
	var path: String = _ctx.content.asset(name, _ctx.from)
	_background.texture = load(path) if path != "" else null


func _finish(outcome: String) -> void:
	_over = true
	finished.emit(outcome, {})


func _say(character: String, pose: String, source: String) -> void:
	_box.visible = true
	_box.offset_top = -BOX_HEIGHT * Options.now.text_size
	_advance.hide()
	_name.text = _ctx.content.get_named("character", character, _ctx.from).get("name", "") if character != "" else ""
	_name.visible = character != ""
	if character != "":
		Look.tab(_name, Look.speaker_ink(_ctx.content, character, _ctx.from))
	var styles: Dictionary = _ctx.content.styles()
	_reads_for = TextStyle.new(_ctx.content).time_for(Markup.parse(source, styles.get("style", {})).text) * 0.6 + 1.0
	var spoken := Markup.to_bbcode(source, styles.get("style", {}), Look.scaled(TEXT_SIZE), _fonts(styles))
	_text.text = spoken if character != "" else "[i]%s[/i]" % spoken
	_letters = 0.0
	_typing = true
	_text.visible_characters = 0
	if character != "":
		_ctx.meet(character)
		if _court == null and not character in in_view:
			_put_on_stage(character, pose)
	for other: String in _pictures:
		_pictures[other].modulate = Color.WHITE if other == character else Color(0.45, 0.45, 0.55)


func _fonts(styles: Dictionary) -> Dictionary:
	var out := {}
	for name: String in styles.get("font", {}):
		var path: String = _ctx.content.asset(styles.font[name])
		if path != "":
			out[name] = path
	return out


## Whoever spoke longest ago makes room for someone new.
func _put_on_stage(character: String, pose: String) -> void:
	if not _pictures.has(character):
		if _pictures.size() >= MOST_ON_STAGE:
			var leaving: String = _on_stage.pop_front()
			_pictures[leaving].queue_free()
			_pictures.erase(leaving)
		var rect := TextureRect.new()
		rect.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_stage.add_child(rect)
		_pictures[character] = rect
	_on_stage.erase(character)
	_on_stage.append(character)
	_pictures[character].texture = _portraits.picture(character, pose, _ctx.state().data.status.get(character, ""))


## Shows the branches whose conditions hold. False if there are none.
func _offer(names: Array) -> bool:
	var branches: Dictionary = _data.get("branch", {})
	var open := names.filter(func(name: String) -> bool: return branches.has(name) and _ctx.is_open(branches[name]))
	for name: String in open:
		var item := Look.button(Markup.parse(branches[name].pick).text, _choose.bind(name))
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.custom_minimum_size.x = 520
		_choices.add_child(item)
		Look.reveal(item)
	if open.size() > 0:
		_advance.hide()
		_scroll.offset_bottom = _box.offset_top - 40
		_scroll.show()
		Look.focus_first(_choices)
	return open.size() > 0


func _choose(name: String) -> void:
	_scroll.hide()
	for button in _choices.get_children():
		button.queue_free()
	_todo = _data.branch[name].get("lines", []) + _todo
	_next()


func _build() -> void:
	if not over_room and _ctx.trial_room() != "":
		_court = Courtroom.new()
		add_child(_court)
		_court.dialogue_fov = Look.dialogue_fov
		_court.build(_ctx.trial_room(), _ctx)
	elif not over_room:
		add_child(Look.backdrop())
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.fill(_background))
	_stage.alignment = BoxContainer.ALIGNMENT_CENTER
	_stage.add_theme_constant_override("separation", 60)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.offset_top = 60
	add_child(_stage)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.anchor_left = 0.0
	_box.anchor_right = 1.0
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_top = -BOX_HEIGHT * Options.now.text_size
	_box.offset_bottom = 0
	add_child(_box)
	var band := Panel.new()
	var ink := StyleBoxFlat.new()
	ink.bg_color = Look.panel_color
	ink.border_width_top = Look.RULE
	ink.border_color = Look.text_color
	band.add_theme_stylebox_override("panel", ink)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(Look.fill(band))
	var inside := MarginContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		inside.add_theme_constant_override("margin_" + side, int(TEXT_INSET))
	inside.add_theme_constant_override("margin_top", 30)
	inside.add_theme_constant_override("margin_bottom", 18)
	_box.add_child(Look.fill(inside))
	var lines := Look.column(6)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(lines)
	_text.bbcode_enabled = true
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.set_meta("text_size", TEXT_SIZE)
	Look.resize(_text)
	_caption.visible = false
	lines.add_child(_caption)
	lines.add_child(_text)
	# The name tab sits across the rule, half above the band.
	_name.uppercase = Look.graphics
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Look.tab(_name, Look.accent)
	_box.add_child(_name)
	_name.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_name.position = Vector2(TEXT_INSET - 18, -Look.scaled(22) * 0.95)
	_advance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_advance.hide()
	_advance.draw.connect(_draw_advance)
	_box.add_child(_advance)
	_advance.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_advance.offset_left = -TEXT_INSET + 10
	_advance.offset_top = -54
	_advance.offset_right = -TEXT_INSET + 40
	_advance.offset_bottom = -24
	_scroll = Look.centre(self, _choices)
	_scroll.hide()


## A yellow triangle pointing down, with an ink keyline. It bobs, unless the player asked for less movement.
func _draw_advance() -> void:
	var bob := 0.0
	if _bobs():
		bob = absf(sin(Time.get_ticks_msec() / 260.0)) * -5.0
	var middle := Vector2(_advance.size.x / 2.0, _advance.size.y / 2.0 + bob)
	var point := PackedVector2Array([middle + Vector2(-11, -7), middle + Vector2(11, -7), middle + Vector2(0, 9)])
	_advance.draw_colored_polygon(Geometry2D.offset_polygon(point, Look.RULE, Geometry2D.JOIN_MITER)[0], Look.outline_color)
	_advance.draw_colored_polygon(point, Look.accent)
