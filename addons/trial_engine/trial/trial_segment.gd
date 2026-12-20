extends Segment
## What every part of a trial shares: the courtroom behind it, health, mistakes and hints.

const GameTransition := preload("game_transition.gd")
const Look := preload("../ui/look.gd")
const Controls := preload("../ui/controls.gd")
const Options := preload("../ui/options.gd")
const Markup := preload("../stage/markup.gd")
const Sounds := preload("../stage/sounds.gd")
const Courtroom := preload("courtroom.gd")
const Gauges := preload("gauges.gd")

var ctx: SegmentContext
var config := {}
var court: Courtroom  # null outside a trial
var gauges := Gauges.new()
var sounds: Sounds
var mistakes := 0
var time_left := -1.0  # seconds, or less than 0 for no limit

## Set by segments that steer or aim with the mouse, before they call `hold_mouse`.
var uses_mouse := false

var _game := ""
var introducing := false
var solution_caption := ""
## What the solution meant, for the colour of its cut-in: "weak" rebuts, "support" agrees, "lie" lies, "" solves.
var solution_meaning := ""
var _over := false
var _notice := Look.label("", 26)
var _notice_for := 0.0
var _banner := Look.label("", 64, Look.accent)


func begin(of_config: Dictionary, of_ctx: SegmentContext) -> void:
	Controls.setup()
	config = of_config
	ctx = of_ctx
	_game = ctx.content.segment_type(config)
	sounds = Sounds.new(ctx.content)
	add_child(sounds)
	var room := ctx.trial_room()
	if not wants_court():
		pass
	elif room != "":
		court = Courtroom.new()
		add_child(court)
		court.build(room, ctx)
	elif wants_backdrop():
		add_child(Look.backdrop())
	gauges.most_health = most_health()
	gauges.health = health()
	add_child(Look.fill(gauges))
	start()
	for label: Label in [_notice, _banner]:
		Look.outline(label, 12)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.offset_top = notice_height()
	_banner.offset_top = -60
	_banner.visible = false
	if _can_transition():
		introducing = true
		await _transition(false)
		introducing = false


func _can_transition() -> bool:
	return Look.transitions and Look.graphics and Look.response > 0 and not Options.now.calm and GameTransition.TITLES.has(_game)


func _transition(won: bool) -> void:
	# Disable the whole subtree, including child inputs, tweens and the rhythm track.
	var card := GameTransition.new()
	add_child(Look.fill(card))
	card.setup(ctx, _game, won, solution_caption, solution_meaning)
	process_mode = Node.PROCESS_MODE_DISABLED
	await card.cleared
	process_mode = Node.PROCESS_MODE_INHERIT


## For subclasses: false for those that play somewhere else.
func wants_backdrop() -> bool:
	return true


func wants_court() -> bool:
	return true


## For subclasses: builds the rest of the screen.
func start() -> void:
	pass


func most_health() -> int:
	return int(ctx.setting("health"))


func health() -> int:
	var now: int = ctx.state().data.health
	return most_health() if now < 0 else mini(now, most_health())


## A wrong answer. Losing the last health loses the segment.
func mistake(text: String) -> void:
	if _over:
		return
	mistakes += 1
	ctx.state().data.health = maxi(health() - 1, 1 if Options.now.no_losing else 0)
	gauges.health = health()
	gauges.queue_redraw()
	sounds.effect("mistake")
	if court != null:
		court.shake()
	if ctx.state().data.health <= 0:
		lose()
		return
	var hint_after := int(ctx.setting("hint_after"))
	if hint_after > 0 and mistakes >= hint_after and hint() != "":
		text = "%s\n%s" % [text, Markup.parse(hint()).text]
	notice(text)


## For subclasses: how far below the middle of the screen messages appear.
func notice_height() -> float:
	return 170.0


## For subclasses: what to say after a few mistakes.
func hint() -> String:
	return config.get("hint", "")


func lose() -> void:
	finish("failed", 0.8)


## Ends the segment after `wait` seconds, so that the last thing that happened can be seen.
func finish(outcome: String, wait := 0.0) -> void:
	if _over:
		return
	_over = true
	hold_mouse(false)
	if wait > 0.0:
		await get_tree().create_timer(wait, false).timeout
	# The team has its ensemble finale. The comic celebrates before its narrated replay.
	if outcome != "failed" and _game not in ["team_debate", "reconstruct"] and _can_transition():
		await _transition(true)
	finished.emit(outcome, { mistakes = mistakes })


func hold_mouse(held: bool) -> void:
	if uses_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if held else Input.MOUSE_MODE_VISIBLE


## The pause menu and handbook switch this segment off while they are open.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED or what == NOTIFICATION_EXIT_TREE:
		hold_mouse(false)
	elif what == NOTIFICATION_ENABLED and not _over:
		hold_mouse(true)
	elif what == NOTIFICATION_PREDELETE:
		# Parts made ready for later that never got their turn, such as a reticle for the last phrase.
		for property in get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var part: Variant = get(property.name)
				if is_instance_valid(part) and part is Node and part.get_parent() == null:
					part.free()


func notice(text: String) -> void:
	_notice.text = text
	_notice_for = 3.0


func banner(text: String) -> void:
	_banner.text = text
	_banner.visible = text != ""
	_banner.scale = Vector2.ONE
	_banner.modulate.a = 1.0
	Look.strip(_banner, Look.ink(GameTransition.MEANINGS.get(solution_meaning, "accent")))


func _process(delta: float) -> void:
	_notice_for -= delta
	_notice.visible = _notice_for > 0.0
	if court != null:
		court.advance(delta)
	tick(delta)


## Counts down, and loses the segment at nothing. Call it every frame in which time passes.
func run_clock(delta: float) -> void:
	if Options.no_clock():
		time_left = -1.0
	if time_left >= 0.0 and not _over:
		time_left = maxf(time_left - delta, 0.0)
		if time_left == 0.0:
			notice(ctx.content.term("out_of_time"))
			lose()
	gauges.time_left = time_left
	gauges.queue_redraw()


## For subclasses: every frame.
func tick(_delta: float) -> void:
	pass
