extends Node3D
## Feel test: fire at marked phrases drifting through a courtroom while the camera follows whoever speaks.

const Tuning := preload("tuning.gd")
const Controls := preload("controls.gd")
const Placeholder := preload("placeholder.gd")
const Shell := preload("shell.gd")
const Statement := preload("statement.gd")
const Styles := preload("styles.gd")
const Markup := preload("markup.gd")
const Motion := preload("motion.gd")
const Reticle := preload("reticle.gd")

const LOOK_SETTINGS := ["font", "sizes", "size_amount", "colors", "strip", "text_size", "show_areas", "hit_margin"]
const MOTION_SETTINGS := ["own_styles", "motion", "by_word", "word_delay", "enter_time", "exit_time", "slide_angle", "drift", "bounce", "turns"]
const SEATS := 12
const RING := 6.0
const FACE := 1.35  # height the camera looks at
const TEXT_IN_FRONT := 1.1  # metres from the speaker towards the camera

## seat, text, turn away from the camera (deg: x, y), shot (metres to the side, height, roll in deg), overrides
const DEBATE := [
	[0, "I was in the archive all evening. [a]Nobody came in[/a].", Vector2(0, 8), Vector3(0.5, 0.1, 0), {}],
	[4, "That can't be right. [a]The lamp was [big]still warm[/big][/a] when I got there!", Vector2(0, -10), Vector3(-0.6, -0.2, 3), {}],
	[7, "[a]There's only one key[/a], and it never leaves the office.", Vector2(-6, 0), Vector3(0.2, 0.4, 0), { motion = "spring" }],
	[8, "Then how did the window get open?\n[a]It was locked from the inside[/a].", Vector2(0, 14), Vector3(0.7, 0, -4), {}],
	[2, "You're all guessing. [a]I heard [whisper]footsteps[/whisper] at ten[/a].", Vector2.ZERO, Vector3(0, -0.3, 0),
		{ motion = { style = "zoom", by_word = true } }],
	[6, "[shout]Ten?[/shout] The bell rang at ten. [a]You couldn't have heard anything[/a] over that.", Vector2(4, -8), Vector3(-0.5, 0.2, 5),
		{ motion = "dash" }],
	[11, "The floor was dry, so [a]no one came in from the garden[/a].", Vector2.ZERO, Vector3(0.3, 0, 0), { motion = "rush" }],
	[9, "[a]Liar[/a]!", Vector2(0, -6), Vector3(0.4, 0, 4), { motion = { style = "spin", exit = "dash" }, size = 2.0, font = "Poster" }],
	[1, "When I left the library at half past nine the hall was empty, the lights were off, and [a]the garden door was already bolted[/a].",
		Vector2(0, 6), Vector3(0.2, 0.1, 0), {}],
	[3, "[a]Prove it[/a].", Vector2.ZERO, Vector3(-0.3, -0.1, -3), { motion = { style = "drop", from = "top" }, size = 1.5 }],
	[10, "[a]It [color=#7fd8ff]rained[/color] after midnight[/a]. That proves nothing.", Vector2(0, 12), Vector3(-0.4, 0.1, -3),
		{ motion = { from = "left", angle = -12 } }],
]

## What one speaker always does differently, by seat.
const SPEAKERS := {
	8: { font = "Typewriter" },
}

var camera := Camera3D.new()
var reticle := Reticle.new()
var shell: Shell
var statement: Statement
var current := -1
var shots := 0
var hits := 0

var _from := Vector4.ZERO  # angle round the room, metres to the side, height, roll
var _to := Vector4.ZERO
var _move_for := 0.0
var _talk_for := 0.0
var _spoken := false
var _gap_for := 0.0
var _pause_for := 0.0
var _reload_for := 0.0
var _shake := 0.0
var _stick := Vector2.ZERO
var _bullet: MeshInstance3D
var _bullet_from := Vector3.ZERO
var _bullet_for := -1.0
var _bullet_result := {}
var _walls: Array[MeshInstance3D] = []
var _floor: MeshInstance3D
var _room := -1
var _look_key := []
var _motion_key := []
var _figures: Array[Sprite3D] = []
var _score := Label.new()
var _popup := Label.new()
var _popup_for := 0.0
var _sound_fire: AudioStreamPlayer
var _sound_hit: AudioStreamPlayer
var _sound_block: AudioStreamPlayer


func _ready() -> void:
	_build_courtroom()
	_restyle()
	add_child(camera)
	camera.make_current()
	_bullet = MeshInstance3D.new()
	_bullet.mesh = SphereMesh.new()
	(_bullet.mesh as SphereMesh).radius = 0.05
	(_bullet.mesh as SphereMesh).height = 0.1
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.5, 0.95, 1.0)
	glow.no_depth_test = true
	glow.render_priority = 20
	_bullet.material_override = glow
	_bullet.visible = false
	add_child(_bullet)

	var hud := CanvasLayer.new()
	add_child(hud)
	hud.add_child(reticle)
	_score.position = Vector2(20, 14)
	_score.add_theme_font_size_override("font_size", 18)
	hud.add_child(_score)
	_popup.add_theme_font_size_override("font_size", 40)
	_popup.add_theme_color_override("font_outline_color", Color.BLACK)
	_popup.add_theme_constant_override("outline_size", 12)
	hud.add_child(_popup)
	_sound_fire = Placeholder.sound(self, 900, 300, 0.12, 0.25)
	_sound_hit = Placeholder.sound(self, 300, 1200, 0.35, 0.1)
	_sound_block = Placeholder.sound(self, 180, 90, 0.22, 0.35)

	shell = Shell.new("aiming", "Mouse: aim   Left button: fire   Hold Space: slow time",
			"Stick: aim   Right trigger: fire   Hold left trigger: slow time")
	add_child(shell)
	reticle.at = get_viewport().get_visible_rect().size / 2.0
	_next_statement()
	_from = _to
	_move_for = INF
	_place_camera()
	_show_score()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			reticle.at += event.relative * Tuning.value("aiming/mouse_speed")
		else:
			reticle.at = event.position
	elif event is InputEventMouseButton and event.is_action_pressed("fire"):
		fire()


func _process(delta: float) -> void:
	# Triggers send many events per pull, so gamepad shots are read here instead of from events.
	if shell.using_pad and Input.is_action_just_pressed("fire"):
		fire()

	# The room can slow down or freeze; the reticle never does.
	_pause_for -= delta
	var room_delta := 0.0 if _pause_for > 0.0 else delta
	if Input.is_action_pressed("slow"):
		room_delta *= Tuning.value("aiming/focus_speed")
	_restyle()
	_run_debate(room_delta)
	_place_camera()
	_move_reticle(delta)
	_fly_bullet(delta)

	_reload_for = maxf(_reload_for - delta, 0.0)
	_shake = maxf(_shake - delta * 4.0, 0.0)
	_popup_for -= delta
	_popup.visible = _popup_for > 0.0
	reticle.recoil = maxf(reticle.recoil - delta * 6.0, 0.0)
	reticle.reload = clampf(_reload_for / maxf(Tuning.value("aiming/reload_time"), 0.001), 0.0, 1.0)
	reticle.queue_redraw()


## What the reticle is over right now.
func aimed_at() -> Dictionary:
	if statement == null:
		return { kind = "" }
	return statement.hit_test(camera.project_ray_origin(reticle.at), camera.project_ray_normal(reticle.at),
			Tuning.value("aiming/hit_margin"))


func fire() -> void:
	if _reload_for > 0.0 or _bullet_for >= 0.0:
		return
	# The shot is judged when fired, so what the player sees under the reticle is what they hit.
	_bullet_result = aimed_at()
	if _bullet_result.kind == "marked":
		statement.claimed = true
	if not _bullet_result.has("at"):
		_bullet_result.at = camera.project_ray_origin(reticle.at) + camera.project_ray_normal(reticle.at) * 12.0
	_bullet_from = camera.global_transform * Vector3(0.35, -0.35, -0.6)
	_bullet_for = 0.0
	_reload_for = Tuning.value("aiming/reload_time")
	reticle.recoil = 1.0
	shots += 1
	_sound_fire.play()
	_show_score()


func _fly_bullet(delta: float) -> void:
	if _bullet_for < 0.0:
		return
	_bullet_for += delta
	var done := _bullet_for / maxf(Tuning.value("aiming/shot_time"), 0.0001)
	_bullet.visible = done < 1.0
	_bullet.global_position = _bullet_from.lerp(_bullet_result.at, minf(done, 1.0))
	if done < 1.0:
		return
	_bullet_for = -1.0
	if _bullet_result.kind == "marked":
		hits += 1
		statement.shatter()
		_pause_for = Tuning.value("aiming/hit_pause")
		_shake = 1.0
		_sound_hit.play()
		_show_popup("HIT", Color(1.0, 0.85, 0.2))
	elif _bullet_result.kind == "text":
		if statement != null:
			statement.jolt()
		_sound_block.play()
		_show_popup("BLOCKED", Color(0.7, 0.75, 0.85))
	_show_score()


func _move_reticle(delta: float) -> void:
	var screen := get_viewport().get_visible_rect().size
	var deadzone := Tuning.value("aiming/pad_deadzone")
	var curve := Tuning.value("aiming/pad_curve")
	var wanted := (Controls.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, deadzone, curve)
			+ Controls.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, deadzone, curve)).limit_length()
	var smoothing := Tuning.value("aiming/pad_smoothing")
	_stick = wanted if smoothing <= 0.0 else _stick.lerp(wanted, 1.0 - exp(-delta / smoothing))
	reticle.over_target = aimed_at().kind == "marked"
	var speed := Tuning.value("aiming/pad_speed") * screen.y
	if reticle.over_target:
		speed *= 1.0 - Tuning.value("aiming/pad_slowdown")
	reticle.at = (reticle.at + _stick * speed * delta).clamp(Vector2.ZERO, screen)


func _run_debate(delta: float) -> void:
	_move_for += delta
	if statement != null:
		_talk_for += delta
		statement.advance(delta)
		if statement.is_finished():
			statement.queue_free()
			statement = null
			_gap_for = 0.0
	elif not _spoken:
		if _move_for >= Tuning.value("aiming/camera_time") * Tuning.value("aiming/text_start"):
			_speak()
	else:
		_gap_for += delta
		_talk_for += delta
		if _gap_for >= Tuning.value("aiming/gap"):
			_next_statement()


func _next_statement() -> void:
	_from = _shot_now()
	current = (current + 1) % DEBATE.size()
	var line: Array = DEBATE[current]
	var variety := Tuning.value("aiming/shot_variety")
	var shot: Vector3 = line[3] * variety
	var angle: float = line[0] * TAU / SEATS
	# Swing the short way round.
	_to = Vector4(_from.x + wrapf(angle - _from.x, -PI, PI), shot.x, shot.y, deg_to_rad(shot.z))
	_move_for = 0.0
	_talk_for = 0.0
	_spoken = false
	for i in _figures.size():
		_figures[i].modulate = Color.WHITE if i == line[0] else Color(0.6, 0.6, 0.68)


func _speak() -> void:
	_spoken = true
	var line: Array = DEBATE[current]
	statement = Statement.new()
	add_child(statement)
	_look_key = _settings(LOOK_SETTINGS)
	_motion_key = _settings(MOTION_SETTINGS)
	statement.lifetime = time_for(line)
	_set_motion()
	# Place it against where the camera will end up, so it is framed the same however fast the move is.
	var view := _view(_to, 0.0)
	var turn: Vector2 = line[2] * Tuning.value("aiming/text_tilt")
	statement.home = Transform3D(view.basis * Basis.from_euler(Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), 0)),
			_toward(_to.x) * RING + Vector3.UP * (FACE - 0.4) + view.basis.z * TEXT_IN_FRONT)
	statement.home.basis *= Basis(Vector3.BACK, deg_to_rad(statement.motion.angle))
	statement.build(line[1], Tuning.value("aiming/text_size"), _look())


## How long a line stays, judged by its syllables against an average line.
func time_for(line: Array) -> float:
	var changes := _changes(line)
	if changes.has("time"):
		return changes.time
	var text: String = Markup.parse(line[1], Styles.TEXT_STYLES).text
	var length := Styles.syllables(text) / Tuning.value("aiming/average_syllables")
	var time := Tuning.value("aiming/statement_time") * lerpf(1.0, length, Tuning.value("aiming/length_effect"))
	time = maxf(time, Tuning.value("aiming/shortest_time"))
	if motion_for(line).by_word:
		# The last word gets its full time too.
		time += text.split(" ").size() * Tuning.value("aiming/word_delay")
	return time


## What this line changes: the speaker's own style first, then the line's.
func _changes(line: Array) -> Dictionary:
	if Tuning.value("aiming/own_styles") < 0.5:
		return {}
	var changes: Dictionary = SPEAKERS.get(line[0], {}).duplicate()
	changes.merge(line[4], true)
	return changes


## The default motion with this line's changes. A change is a motion's name, or a table of settings.
func motion_for(line: Array) -> Dictionary:
	var changed: Variant = _changes(line).get("motion", {})
	if changed is String:
		changed = { style = changed }
	var style: String = changed.get("style", Motion.STYLES.keys()[int(Tuning.value("aiming/motion"))])
	var motion: Dictionary = Motion.STYLES[style].duplicate()
	motion.merge({
		# Sides alternate, so that two lines running never feel the same.
		from = "left" if DEBATE.find(line) % 2 == 0 else "right",
		angle = Tuning.value("aiming/slide_angle"),
		speed = Tuning.value("aiming/text_speed"),
		drift = Tuning.value("aiming/drift"),
		enter_time = Tuning.value("aiming/enter_time"),
		exit_time = Tuning.value("aiming/exit_time"),
		by_word = Tuning.value("aiming/by_word") > 0.5,
		word_delay = Tuning.value("aiming/word_delay"),
		bounce = Tuning.value("aiming/bounce"),
		turns = Tuning.value("aiming/turns"),
	})
	motion.merge(changed, true)
	return motion


func _set_motion() -> void:
	statement.motion = motion_for(DEBATE[current])
	# A long line covers the same path as an average one, only slower, so it is not off screen for longer.
	statement.motion.speed *= minf(1.0, Tuning.value("aiming/statement_time") / statement.lifetime)


## The default look with this line's changes. Marks inside the text come last, in Statement.
func _look() -> Dictionary:
	var colors: Array = Styles.COLORS[int(Tuning.value("aiming/colors"))]
	var speaker := Color.from_hsv(float(DEBATE[current][0]) / SEATS, 0.4, 1.0)
	var look := {
		font = Styles.font(int(Tuning.value("aiming/font"))),
		size = 1.0,
		sizes = int(Tuning.value("aiming/sizes")),
		size_amount = Tuning.value("aiming/size_amount"),
		color = speaker if colors[1] == Color.TRANSPARENT else colors[1],
		marked_color = colors[2],
		outline = colors[3],
		show_areas = Tuning.value("aiming/show_areas") > 0.5,
		margin = Tuning.value("aiming/hit_margin"),
		strip = Styles.STRIPS[int(Tuning.value("aiming/strip"))][1],
	}
	var changes := _changes(DEBATE[current])
	for key: String in changes:
		if key == "font":
			look.font = Styles.font_named(changes.font)
		elif key in ["color", "marked_color", "outline", "strip"]:
			look[key] = Styles.color(changes[key])
		elif key == "size":
			look.size = changes.size
	return look


func _settings(keys: Array) -> Array:
	return keys.map(func(key: String) -> float: return Tuning.value("aiming/" + key))


## Applies a changed look at once, to the room and to the statement in the air.
func _restyle() -> void:
	var room := int(Tuning.value("aiming/room"))
	if room != _room:
		_room = room
		var wall: Color = Styles.ROOMS[room][1]
		var ground: Color = Styles.ROOMS[room][2]
		for i in _walls.size():
			_walls[i].material_override = Placeholder.matte(wall.darkened(0.15) if i % 2 == 0 else wall)
		_floor.material_override = Placeholder.checker(ground.darkened(0.15), ground)
	if statement == null or statement.claimed or statement.broken:
		return
	if _settings(MOTION_SETTINGS) != _motion_key:
		# Start the line again, so that the new motion can be seen straight away.
		statement.free()
		statement = null
		_speak()
	elif _settings(LOOK_SETTINGS) != _look_key:
		_look_key = _settings(LOOK_SETTINGS)
		statement.build(DEBATE[current][1], Tuning.value("aiming/text_size"), _look())


func _shot_now() -> Vector4:
	var time := Tuning.value("aiming/camera_time")
	return _from.lerp(_to, smoothstep(0.0, 1.0, 1.0 if time <= 0.0 else minf(_move_for / time, 1.0)))


func _place_camera() -> void:
	var time := Tuning.value("aiming/camera_time")
	var done := 1.0 if time <= 0.0 else minf(_move_for / time, 1.0)
	var pull := sin(done * PI) * Tuning.value("aiming/camera_pull_back") * absf(_to.x - _from.x) / PI
	var view := _view(_shot_now(), pull)
	view.origin += view.basis.x * _talk_for * Tuning.value("aiming/camera_drift")
	var screen := get_viewport().get_visible_rect().size
	var off := (reticle.at / screen - Vector2(0.5, 0.5)) * 2.0 * deg_to_rad(Tuning.value("aiming/camera_follow"))
	view.basis = view.basis * Basis.from_euler(Vector3(-off.y, -off.x, 0))
	if _shake > 0.0:
		var jolt := _shake * _shake * deg_to_rad(Tuning.value("aiming/shake"))
		view.basis = view.basis * Basis.from_euler(Vector3(randf_range(-jolt, jolt), randf_range(-jolt, jolt), 0))
	camera.global_transform = view.orthonormalized()
	camera.fov = Tuning.value("aiming/fov")


func _view(shot: Vector4, pull_back: float) -> Transform3D:
	var toward := _toward(shot.x)
	var side := Vector3.UP.cross(toward)
	var target := toward * RING + Vector3.UP * FACE
	var from := toward * (RING - Tuning.value("aiming/camera_distance") - pull_back) \
			+ side * shot.y + Vector3.UP * (FACE + 0.1 + shot.z)
	var view := Transform3D(Basis.IDENTITY, from).looking_at(target)
	view.basis = view.basis * Basis(Vector3.BACK, shot.w)
	return view


func _toward(angle: float) -> Vector3:
	return Vector3(sin(angle), 0, cos(angle))


func _build_courtroom() -> void:
	Placeholder.surroundings(self, Color(0.06, 0.06, 0.1), 0.55)
	Placeholder.light(self, Vector3(0, 5, 0), Color(1.0, 0.9, 0.75), 3.0, 14.0)
	var disc := CylinderMesh.new()
	disc.top_radius = 10.0
	disc.bottom_radius = 10.0
	disc.height = 0.2
	_floor = MeshInstance3D.new()
	_floor.mesh = disc
	_floor.position.y = -0.1
	add_child(_floor)
	for i in 24:
		var angle := i * TAU / 24
		var wall := Placeholder.box(self, Vector3(2.7, 6, 0.3), _toward(angle) * 10.0 + Vector3.UP * 3.0, Color.WHITE)
		wall.rotation.y = angle
		_walls.append(wall)
	for i in SEATS:
		var angle := i * TAU / SEATS
		var person := Placeholder.figure(Color.from_hsv(float(i) / SEATS, 0.5, 0.8))
		person.position = _toward(angle) * RING
		person.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		add_child(person)
		_figures.append(person)
		var stand := Placeholder.box(self, Vector3(1.5, 0.9, 0.15), _toward(angle) * (RING - 0.55) + Vector3.UP * 0.45, Color(0.45, 0.3, 0.2))
		stand.rotation.y = angle


func _show_popup(text: String, color: Color) -> void:
	_popup.text = text
	_popup.modulate = color
	_popup.position = reticle.at + Vector2(30, -60)
	_popup_for = 0.6


func _show_score() -> void:
	_score.text = "Hits %d / %d shots" % [hits, shots]
