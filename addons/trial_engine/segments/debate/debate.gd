extends "../../trial/trial_segment.gd"
## A debate. Statements drift past in a loop, and the player fires clues at marked phrases.
##
## Statements in lane 1 follow one another. Those in other lanes, and noise, are shouted over the
## lane 1 statement before them. A `loud` one has to be silenced, by hitting it anywhere, before lane 1
## can be hit.

const Statement := preload("../../trial/statement.gd")
const Reticle := preload("../../trial/reticle.gd")
const TextStyle := preload("../../trial/text_style.gd")

const GAP := 0.15
const SHOT_TIME := 0.16
const RELOAD := 0.35
const HIT_PAUSE := 0.1
const LANE_HEIGHT := 0.85
const FAST := 3.0

## What can be fired: { clue, name, absorbed }. `clue` is also the name of an absorbed phrase.
var ammo: Array[Dictionary] = []
var loaded := 0
var lying := false
## Statements in the air: { data, index, speaker, lane, text, hits }
var flying: Array[Dictionary] = []
var time_left := -1.0
var focus := 0.0
var reticle := Reticle.new()

var _data := {}
var _styles: TextStyle
var _beat := -1
var _beats: Array = []  # lists of statement indexes that fly together
var _spoken := false
var _gap := 0.0
var _pause := 0.0
var _reload := 0.0
var _shot := {}  # the shot on its way
var _shot_for := -1.0
var _shot_from := Vector3.ZERO
var _bullet := MeshInstance3D.new()
var _stage: Node3D
var _camera: Camera3D
var _speaker := Look.label("", 22, Look.ACCENT)
var _loaded_name := Look.label("", 24)
var _keys := Look.label("", 15)
var _using_pad := false
var _done := {}  # "statement/target" that has given its bonus or been absorbed


func start() -> void:
	_data = ctx.find("debate", config.debate)
	_styles = TextStyle.new(ctx.content)
	for clue: String in _data.get("ammo", []):
		if ctx.has_item(clue):
			ammo.append({ clue = clue, name = ctx.content.get_named("clue", clue).get("name", clue), absorbed = false })
	focus = float(ctx.setting("focus_time"))
	if _data.has("time_limit"):
		time_left = _data.time_limit * ctx.setting("time_scale")
	elif ctx.setting("time_limit") > 0:
		time_left = ctx.setting("time_limit")
	_build_beats()
	_build_stage()
	_build_screen()
	_hold_mouse(true)
	_show_ammo()
	_next_beat()


func hint() -> String:
	return _data.get("hint", "")


## Fires whatever is loaded at whatever is under the reticle.
func fire() -> void:
	if _over or _reload > 0.0 or _shot_for >= 0.0:
		return
	# The shot is judged when fired, so what the player sees under the reticle is what they hit.
	_shot = aimed_at()
	if not _shot.is_empty():
		_shot.statement.text.claimed = _shot.kind == "target"
	_shot_from = _camera.global_transform * Vector3(0.35, -0.35, -0.6)
	_shot_for = 0.0
	_reload = RELOAD
	reticle.recoil = 1.0
	sounds.effect("fire")


## What the reticle is over: { statement, kind, target, at }, or {}. Noise is in front of everything.
func aimed_at() -> Dictionary:
	var from := _camera.project_ray_origin(reticle.at)
	var way := _camera.project_ray_normal(reticle.at)
	var order := flying.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.data.has("noise") and not b.data.has("noise"))
	var plain := {}
	for statement: Dictionary in order:
		var hit: Dictionary = statement.text.hit_test(from, way, ctx.setting("hit_margin"))
		if hit.kind == "target":
			return hit.merged({ statement = statement })
		if hit.kind == "text" and plain.is_empty():
			plain = hit.merged({ statement = statement })
			if statement.data.has("noise"):
				return plain
	return plain


## What a shot does when it lands. `target` is "" for plain words.
func land(statement: Dictionary, target: String) -> void:
	var data: Dictionary = statement.data
	if data.has("noise") or (target == "" and data.get("loud", false)):
		statement.hits -= 1
		sounds.effect("block" if statement.hits > 0 else "hit")
		if statement.hits > 0:
			statement.text.jolt()
		else:
			statement.text.shatter()
		return
	if target == "":
		statement.text.jolt()
		sounds.effect("block")
		return
	if statement.lane == 1 and flying.any(func(other: Dictionary) -> bool: return other.data.get("loud", false) and not other.text.broken):
		statement.text.claimed = false
		statement.text.jolt()
		sounds.effect("block")
		notice(ctx.content.term("too_loud"))
		return
	var done := "%d/%s" % [statement.index, target]
	if data.get("bonus", {}).has(target):
		_done[done] = true
		ctx.apply({ coins = data.bonus[target] })
		notice(ctx.content.term("bonus_hit") % data.bonus[target])
		sounds.effect("hit")
		statement.text.claimed = false
		statement.text.spend(target, Color.WHITE)
		return
	if data.get("absorb", {}).has(target):
		statement.text.claimed = false
		notice(ctx.content.term("absorb_instead") % ("B" if _using_pad else ctx.content.term("right_button")))
		return
	_answer(statement, target)


## Takes a marked phrase into the ammo, for one shot.
func absorb() -> void:
	var aimed := aimed_at()
	if _over or aimed.is_empty() or aimed.kind != "target" or not aimed.statement.data.get("absorb", {}).has(aimed.target):
		return
	absorb_phrase(aimed.statement, aimed.target)


func absorb_phrase(statement: Dictionary, target: String) -> void:
	var name: String = statement.data.absorb[target]
	_done["%d/%s" % [statement.index, target]] = true
	ammo = ammo.filter(func(shell: Dictionary) -> bool: return shell.clue != name)
	ammo.append({ clue = name, name = "\"%s\"" % statement.text.phrases.get(target, name), absorbed = true })
	loaded = ammo.size() - 1
	lying = false
	statement.text.spend(target, TextStyle.color("#8a8fa3"))
	sounds.effect("absorb")
	_show_ammo()


func choose(step: int) -> void:
	if ammo.size() > 0:
		loaded = posmod(loaded + step, ammo.size())
		lying = false
		sounds.effect("pick")
		_show_ammo()


## Switches between telling the truth with a clue and lying with it.
func toggle_lie() -> void:
	if can_lie():
		lying = not lying
		sounds.effect("pick")
		_show_ammo()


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
	_show_ammo()
	if outcome == "":
		statement.text.claimed = false
		statement.text.jolt()
		mistake(ctx.content.term("wrong_clue"))
		return
	statement.text.shatter()
	_pause = HIT_PAUSE
	court_shake()
	sounds.effect("win")
	banner(ctx.content.term("call_lie" if lied else "call_" + kind))
	_hold_mouse(false)
	finish(outcome, 1.3)


func court_shake() -> void:
	if court != null:
		court.shake()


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
		if not _over and Input.is_action_pressed("trial_hurry"):
			flow *= FAST
	gauges.focus = focus / maxf(ctx.setting("focus_time"), 0.01)
	_run(delta * flow)
	if time_left >= 0.0 and not _over:
		time_left = maxf(time_left - delta * flow, 0.0)
		if time_left == 0.0:
			notice(ctx.content.term("out_of_time"))
			lose()
	gauges.time_left = time_left
	gauges.queue_redraw()

	var aimed := aimed_at()
	reticle.over_target = aimed.get("kind", "") == "target"
	reticle.lying = lying
	var sway := float(ctx.setting("aim_sway"))
	if sway > 0.0:
		var now := Time.get_ticks_msec() / 1000.0
		reticle.at += Vector2(sin(now * 1.7), cos(now * 2.3)) * sway * delta * 10.0
	reticle.advance(delta, size)
	if court != null:
		court.lean = (reticle.at / size.max(Vector2.ONE) - Vector2(0.5, 0.5)) * 2.0
	_reload = maxf(_reload - delta, 0.0)
	reticle.reload = _reload / RELOAD
	_fly_shot(delta)


func _fly_shot(delta: float) -> void:
	if _shot_for < 0.0:
		return
	_shot_for += delta
	var done := minf(_shot_for / SHOT_TIME, 1.0)
	var to: Vector3 = _shot.get("at", _camera.project_ray_origin(reticle.at) + _camera.project_ray_normal(reticle.at) * 12.0)
	_bullet.visible = done < 1.0
	_bullet.global_position = _shot_from.lerp(to, done)
	if done < 1.0:
		return
	_shot_for = -1.0
	if not _shot.is_empty() and _shot.statement in flying and not _over:
		land(_shot.statement, _shot.get("target", ""))


func _run(delta: float) -> void:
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
		if _gap >= GAP:
			_next_beat()


func _build_beats() -> void:
	for i: int in _data.statement.size():
		var data: Dictionary = _data.statement[i]
		var alone: bool = data.get("lane", 1) == 1 and not data.has("noise")
		if alone or _beats.is_empty():
			_beats.append([i])
		else:
			_beats[-1].append(i)


func _next_beat() -> void:
	_gap = 0.0
	_spoken = false
	for i in _beats.size():
		_beat = (_beat + 1) % _beats.size()
		if _open_in(_beats[_beat]).size() > 0:
			break
	var first: Dictionary = _data.statement[_beats[_beat][0]]
	var who := _speaker_of(first)
	_speaker.text = ctx.content.get_named("character", who).get("name", "")
	if court != null:
		court.speak(who, _pose_of(first, who), first.get("camera", ""))
	if first.has("voice") and who != "":
		sounds.voice(who, first.voice)


func _open_in(beat: Array) -> Array:
	return beat.filter(func(index: int) -> bool: return ctx.is_open(_data.statement[index]))


func _speak() -> void:
	_spoken = true
	var lanes := 0
	for index: int in _open_in(_beats[_beat]):
		_launch(index, lanes)
		lanes += 1


## `place` is 0 for the first statement of a beat, then 1 above, 2 below, and so on.
func _launch(index: int, place: int) -> void:
	var data: Dictionary = _data.statement[index]
	var who := _speaker_of(data)
	var character: Dictionary = ctx.content.get_named("character", who)
	var source := _text_of(data, who)
	var text := Statement.new()
	_stage.add_child(text)
	var style := _styles.look([_data.get("style"), character.get("style"), data.get("style")])
	if data.has("noise"):
		style.merge({ color = "#c9c9d2", size = style.size * 0.9 }, true)
	elif data.get("loud", false):
		style.size *= 1.15
	text.motion = _styles.motion([_data.get("motion"), character.get("motion"), data.get("motion")], "left" if index % 2 == 0 else "right")
	text.lifetime = data.get("time", _styles.time_for(Markup.parse(source, _styles.named()).text))
	if text.motion.by_word:
		# The last word gets its full time too.
		text.lifetime += source.split(" ").size() * text.motion.word_delay
	# A long line covers the same path as an average one, only slower.
	text.motion.speed *= minf(1.0, _styles.timing.average_line / text.lifetime) * ctx.setting("text_speed")
	var up := 0.0 if place == 0 else LANE_HEIGHT * ceili(place / 2.0) * (1.0 if place % 2 == 1 else -1.0)
	text.home = court.text_place(up) if court != null else Transform3D(Basis.IDENTITY, Vector3(0, up, -3.1))
	text.home.basis *= Basis(Vector3.BACK, deg_to_rad(text.motion.angle))
	text.build(source, style, _styles, data.get("support", {}).keys())
	for target: String in text.phrases:
		if _done.has("%d/%s" % [index, target]):
			text.spend(target, TextStyle.color("#8a8fa3" if data.get("absorb", {}).has(target) else style.color))
	flying.append({ data = data, index = index, speaker = who, lane = data.get("lane", 1), text = text,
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


func _build_stage() -> void:
	_stage = Node3D.new()
	add_child(_stage)
	if court != null:
		_camera = court.camera
	else:
		_camera = Camera3D.new()
		_camera.fov = Courtroom.FOV
		_stage.add_child(_camera)
		_camera.make_current()
	var ball := SphereMesh.new()
	ball.radius = 0.05
	ball.height = 0.1
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.5, 0.95, 1.0)
	glow.no_depth_test = true
	glow.render_priority = 20
	ball.material = glow
	_bullet.mesh = ball
	_bullet.visible = false
	_stage.add_child(_bullet)


func _build_screen() -> void:
	gauges.shows_focus = true
	add_child(Look.fill(reticle))
	reticle.at = get_viewport_rect().size / 2.0
	for label: Label in [_speaker, _loaded_name, _keys]:
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 8)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		label.offset_left = 28
	_speaker.offset_top = -118
	_loaded_name.offset_top = -84
	_keys.offset_top = -40


func _show_ammo() -> void:
	var content := ctx.content
	if ammo.is_empty():
		_loaded_name.text = ""
		return
	var shell := ammo[loaded]
	_loaded_name.text = "%s: %s   (%d / %d)" % [content.term("lie" if lying else "loaded"),
			Markup.parse(_data.lies[shell.clue]).text if lying else shell.name, loaded + 1, ammo.size()]
	_loaded_name.add_theme_color_override("font_color", Color(1.0, 0.5, 0.55) if lying else Color.WHITE)
	_show_keys()


func _show_keys() -> void:
	var content := ctx.content
	var parts := [content.term("keys_debate_pad" if _using_pad else "keys_debate")]
	if can_lie():
		parts.append(content.term("keys_lie_pad" if _using_pad else "keys_lie"))
	if _data.statement.any(func(data: Dictionary) -> bool: return data.has("absorb")):
		parts.append(content.term("keys_absorb_pad" if _using_pad else "keys_absorb"))
	_keys.text = "   ".join(parts)


func _input(event: InputEvent) -> void:
	var pad := _using_pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		pad = true
	elif event is InputEventKey or event is InputEventMouse:
		pad = false
	if pad != _using_pad:
		_using_pad = pad
		_show_keys()


func _unhandled_input(event: InputEvent) -> void:
	if _over:
		return
	if event is InputEventMouseMotion:
		reticle.follow(event)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event.button_index == MOUSE_BUTTON_LEFT:
		# A browser lets go of the mouse by itself, so a click takes it back, and still fires.
		_hold_mouse(true)
		fire()
	elif event is InputEventJoypadMotion:
		# Triggers send many events for one pull, so only the first is a shot.
		if Input.is_action_just_pressed("trial_fire") and event.is_action("trial_fire"):
			fire()
	elif event.is_echo():
		return
	elif event.is_action_pressed("trial_fire"):
		fire()
	elif event.is_action_pressed("trial_next"):
		choose(1)
	elif event.is_action_pressed("trial_previous"):
		choose(-1)
	elif event.is_action_pressed("trial_lie"):
		toggle_lie()
	elif event.is_action_pressed("trial_absorb"):
		absorb()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED or what == NOTIFICATION_EXIT_TREE:
		_hold_mouse(false)
	elif what == NOTIFICATION_ENABLED and not _over:
		_hold_mouse(true)


func _hold_mouse(held: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if held else Input.MOUSE_MODE_VISIBLE
