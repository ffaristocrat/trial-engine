extends "../../trial/people_question.gd"
## Two teams argue. Someone on the other side speaks, and the player looks round their own side for
## whoever can answer. The marker shows what each of them has to say.

const LISTEN := 2.2  # seconds to hear each side out; a press moves on

var clash := -1

var _data := {}
var _listening := 0.0
var _answered := false


func start() -> void:
	_data = ctx.find("team_debate", config.team_debate)
	super()
	_keys.text = Controls.hint(ctx.content, "keys_team")
	_next_clash()


func prompt() -> String:
	return _data.get("question", "")


func hint() -> String:
	return _data.get("hint", "")


func people() -> Array:
	return _data.ours.filter(func(who: String) -> bool:
		return ctx.state().absence(who) == "" and (court == null or court.has_seat(who)))


func is_listening() -> bool:
	return _listening > 0.0


## What someone on the player's side could still say: the marked words of each line of theirs.
func offers(who: String) -> Array:
	var out := []
	for i in range(maxi(clash, 0), _data.clash.size()):
		if _data.clash[i].answer.has(who):
			out.append(_key_words(_data.clash[i].answer[who]))
	return out


func choose(who: String) -> void:
	if is_listening() or _over:
		return
	var answers: Dictionary = _data.clash[clash].answer
	if not answers.has(who):
		mistake(ctx.content.term("wrong_clue"))
		return
	sounds.effect("win")
	_answered = true
	_say(who, "default", answers[who])


func tick(delta: float) -> void:
	if not is_listening():
		super(delta)
		run_clock(delta)
		return
	if _selector != null:
		_selector.visible = false
	_listening -= delta
	if _listening <= 0.0 and not _over:
		_heard()


func _heard() -> void:
	_listening = 0.0
	if _answered:
		_next_clash()
		return
	time_left = ctx.setting("clash_time")
	if court != null:
		# Look round from wherever the camera was listening.
		_angle = court.angle()
		select(people()[0])


func _next_clash() -> void:
	clash += 1
	_answered = false
	time_left = -1.0
	if clash >= _data.clash.size():
		finish("won", 0.4)
		return
	var now: Dictionary = _data.clash[clash]
	for who: String in now:
		if ctx.content.names("character").has(who):
			var speech: Variant = now[who]
			_say(who, speech.keys()[0] if speech is Dictionary else "default", speech.values()[0] if speech is Dictionary else speech, now.get("camera", ""))


func _say(who: String, pose: String, text: String, camera := "") -> void:
	_listening = LISTEN
	_prompt.text = "%s: %s" % [ctx.content.get_named("character", who).get("name", who), Markup.parse(text).text]
	if court != null:
		court.speak(who, pose, camera if camera != "" else "steady")


func _mark(who: String) -> void:
	super(who)
	if clash >= 0:
		_selector.title = "%s: %s" % [_selector.title, " / ".join(offers(who)) if offers(who).size() > 0 else "..."]


func _unhandled_input(event: InputEvent) -> void:
	if is_listening():
		if Look.is_advance(event) and _listening < LISTEN - 0.25:
			get_viewport().set_input_as_handled()
			_listening = 0.001
		return
	super(event)


static func _key_words(source: String) -> String:
	var parsed := Markup.parse(source)
	for span: Dictionary in parsed.spans:
		if span.has("target"):
			return parsed.text.substr(span.from, span.to - span.from)
	return parsed.text
