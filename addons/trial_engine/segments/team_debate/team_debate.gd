extends "../../trial/people_question.gd"
## Two teams argue. Someone on the other side speaks, and the player looks round their own side for
## whoever can answer. The marker shows what each of them has to say.

const LISTEN := 2.2  # seconds to hear each side out; a press moves on
const AFTER_VOICE := 0.6  # seconds a voiced line stays once it has been said

var clash := -1
const TeamStage := preload("team_stage.gd")
var stage: TeamStage

var _data := {}
var _listening := 0.0
## Seconds this line is heard for: LISTEN, or as long as its voice lasts.
var listen_for := LISTEN
var _voice := []  # [who, name] still to be said, once the opening is over
var _answered := false


func start() -> void:
	_data = ctx.find("team_debate", config.team_debate).duplicate(true)
	# Who is on the player's side now, and which clashes belong to this telling of the story. Somebody
	# who is on the player's side today cannot also speak for the other one.
	var ours := []
	for member: Variant in _data.ours:
		if member is String:
			ours.append(member)
		elif ctx.is_open(member):
			ours.append(member.who)
	_data.ours = ours
	_data.clash = _data.clash.filter(func(row: Dictionary) -> bool:
		return ctx.is_open(row) and not ours.any(func(who: String) -> bool: return row.has(who)))
	for row: Dictionary in _data.clash:
		for who: String in row.answer.keys():
			if not who in ours:
				row.answer.erase(who)
	# A clash that nobody here can answer is left out too.
	_data.clash = _data.clash.filter(func(row: Dictionary) -> bool: return not row.answer.is_empty())
	super()
	if court != null and _data.get("scrum", true):
		stage = TeamStage.new()
		add_child(stage)
		stage.setup(self)
		_prompt.get_parent().hide()
		court.hide()
		move_child(gauges, -1)
	_next_clash()
	if stage and prompt() != "":
		_listening += stage.INTRO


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
	_say(who, "default", answers[who], "", _data.clash[clash].get("answer_voice", {}).get(who, ""))


func tick(delta: float) -> void:
	gauges.fast_forward = is_listening() and not _over and Input.is_action_pressed("trial_hurry")
	if not is_listening():
		super(delta)
		run_clock(delta)
		return
	if _selector != null:
		_selector.visible = false
	if _voice.size() > 0 and _listening <= listen_for:
		sounds.voice(_voice[0], _voice[1])
		_voice = []
	_listening -= delta * (Gauges.FAST if gauges.fast_forward else 1.0)
	if _listening <= 0.0 and not _over:
		_heard()


func _heard() -> void:
	_listening = 0.0
	gauges.fast_forward = false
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
		if stage:
			stage.victory()
		finish("won", stage.duration() if stage else 0.4)
		return
	var now: Dictionary = _data.clash[clash]
	for who: String in now:
		if ctx.content.names("character").has(who):
			var speech: Variant = now[who]
			_say(who, speech.keys()[0] if speech is Dictionary else "default", speech.values()[0] if speech is Dictionary else speech,
					now.get("camera", ""), now.get("voice", ""))


func _say(who: String, pose: String, text: String, camera := "", voice := "") -> void:
	# A voiced line is heard for as long as it takes to say.
	var said: float = sounds.voice_length(who, voice) if voice != "" else 0.0
	listen_for = said + AFTER_VOICE if said > 0.0 else LISTEN
	_listening = listen_for
	sounds.hush()
	_voice = [who, voice] if said > 0.0 else []
	time_left = -1.0
	gauges.time_left = -1.0
	gauges.queue_redraw()
	if stage:
		stage.speak(who, pose, text, _answered)
	_prompt.text = "%s: %s" % [ctx.content.get_named("character", who).get("name", who), Markup.parse(text).text]
	if court != null:
		court.speak(who, pose, camera if camera != "" else "steady")


func _mark(who: String) -> void:
	super(who)
	if clash >= 0:
		_selector.title = "%s: %s" % [_selector.title, " / ".join(offers(who)) if offers(who).size() > 0 else "..."]


func _unhandled_input(event: InputEvent) -> void:
	if is_listening():
		if stage and _listening > listen_for and Look.is_advance(event):
			_listening = listen_for
			get_viewport().set_input_as_handled()
		elif Look.is_advance(event) and _listening < listen_for - 0.25:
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
