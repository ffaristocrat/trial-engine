extends "aim_segment.gd"
## An aiming segment in which clues are the ammo. It can also end an argument: one last phrase hangs in
## the air until the right clue is fired at it.

const Statement := preload("statement.gd")
const TextStyle := preload("text_style.gd")

const LAST_PHRASE_TIME := 8.0

## What can be fired: { clue, name, absorbed }. `clue` is also the name of an absorbed phrase.
var ammo: Array[Dictionary] = []
var loaded := 0
var last_phrase: Statement

var _styles: TextStyle
var _last := {}  # { text, answers }
var _last_speaker := ""
var _loaded_name := Look.label("", 24)


func start_ammo(clues: Array) -> void:
	_styles = TextStyle.new(ctx.content)
	for clue: String in clues:
		if ctx.has_item(clue):
			ammo.append({ clue = clue, name = ctx.content.get_named("clue", clue).get("name", clue), absorbed = false })
	corner_label(_loaded_name, -84)


func choose(step: int) -> void:
	if ammo.size() > 0:
		loaded = posmod(loaded + step, ammo.size())
		sounds.effect("pick")
		show_ammo()


func show_ammo() -> void:
	_loaded_name.text = "" if ammo.is_empty() else "%s: %s   (%d / %d)" % [ctx.content.term("loaded"), ammo[loaded].name, loaded + 1, ammo.size()]


func other_press(event: InputEvent) -> void:
	if event.is_action_pressed("trial_next"):
		choose(1)
	elif event.is_action_pressed("trial_previous"):
		choose(-1)


## Begins the last phrase. `last` has `text` with a marked phrase, and `answers` from clue to outcome.
func start_last_phrase(last: Dictionary, who: String) -> void:
	_last = last
	_last_speaker = who
	show_ammo()
	_throw_last_phrase()


func _throw_last_phrase() -> void:
	if last_phrase != null:
		last_phrase.queue_free()
	last_phrase = Statement.new()
	_stage.add_child(last_phrase)
	last_phrase.motion = _styles.motion([ctx.content.get_named("character", _last_speaker).get("motion"), "spring"], "left")
	last_phrase.lifetime = LAST_PHRASE_TIME
	last_phrase.home = text_place(0.0)
	last_phrase.build(_last.text, _styles.look([ctx.content.get_named("character", _last_speaker).get("style"), { size = 1.3 }]), _styles, [])


func advance_last_phrase(delta: float) -> void:
	if last_phrase == null:
		return
	last_phrase.advance(delta)
	if last_phrase.is_finished() and not _over:
		_throw_last_phrase()


func aimed_at() -> Dictionary:
	if last_phrase == null:
		return {}
	var ray := aim_ray()
	var hit := last_phrase.hit_test(ray[0], ray[1])
	return hit if hit.kind != "" else {}


func shot_fired(at: Dictionary) -> void:
	if at.get("kind", "") == "target" and last_phrase != null:
		last_phrase.claimed = true


func shot_landed(at: Dictionary) -> void:
	if at.is_empty() or last_phrase == null:
		return
	if at.kind == "target":
		answer_last_phrase()
	else:
		last_phrase.jolt()
		sounds.effect("block")


## Fires the loaded clue at the last phrase.
func answer_last_phrase() -> void:
	last_phrase.claimed = false
	var to: Variant = _last.answers.get(ammo[loaded].clue) if ammo.size() > 0 else null
	if to is Dictionary:
		to = to.outcome if ctx.is_open(to) else null
	if to == null:
		last_phrase.jolt()
		mistake(ctx.content.term("wrong_clue"))
		return
	last_phrase.shatter()
	if court != null:
		court.shake()
	sounds.effect("win")
	banner(ctx.content.term("call_weak"))
	finish(to, 1.3)
