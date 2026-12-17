extends "trial_segment.gd"
## A trial segment with a reticle: aiming, firing, and the shot on its way.

const Reticle := preload("reticle.gd")

const SHOT_TIME := 0.16
const RELOAD := 0.35

var reticle := Reticle.new()

var _stage: Node3D  # for whatever floats in the room
var _camera: Camera3D
var _bullet := MeshInstance3D.new()
var _shot := {}
var _shot_for := -1.0
var _shot_from := Vector3.ZERO
var _reload := 0.0
var _using_pad := false
var _aiming := false
var _keys := Look.label("", 15)


## For subclasses: what is under the reticle, as { kind, at, ... }, or {}. `kind` "target" lights it up.
func aimed_at() -> Dictionary:
	return {}


## For subclasses: a shot has just been fired at what `aimed_at` gave.
func shot_fired(_at: Dictionary) -> void:
	pass


## For subclasses: that shot has arrived.
func shot_landed(_at: Dictionary) -> void:
	pass


## For subclasses: a button other than firing.
func other_press(_event: InputEvent) -> void:
	pass


## For subclasses: the line of controls at the bottom.
func keys_text() -> String:
	return ""


## Builds the reticle and the space in front of the camera. Call it from `start`.
func start_aiming() -> void:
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
	add_child(Look.fill(reticle))
	reticle.at = get_viewport_rect().size / 2.0
	_keys = corner_label(_keys, -40)
	_aiming = true
	hold_mouse(true)
	show_keys()


## Puts a label in the bottom left corner, `up` pixels from the bottom.
func corner_label(label: Label, up: float) -> Label:
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.offset_left = 28
	label.offset_top = up
	return label


## A place for text in front of the camera, `up` metres above the usual line.
func text_place(up: float) -> Transform3D:
	return court.text_place(up) if court != null else Transform3D(Basis.IDENTITY, Vector3(0, up - 0.35, -Courtroom.TEXT_DISTANCE))


func aim_ray() -> Array:
	return [_camera.project_ray_origin(reticle.at), _camera.project_ray_normal(reticle.at)]


## Fires at whatever is under the reticle.
func fire() -> void:
	if _over or not _aiming or _reload > 0.0 or _shot_for >= 0.0:
		return
	# The shot is judged when fired, so what the player sees under the reticle is what they hit.
	_shot = aimed_at()
	shot_fired(_shot)
	_shot_from = _camera.global_transform * Vector3(0.35, -0.35, -0.6)
	_shot_for = 0.0
	_reload = RELOAD
	reticle.recoil = 1.0
	sounds.effect("fire")


## Call it every frame while aiming.
func advance_aim(delta: float) -> void:
	reticle.over_target = aimed_at().get("kind", "") == "target"
	var sway: Variant = ctx.setting("aim_sway")
	if sway != null and sway > 0.0:
		var now := Time.get_ticks_msec() / 1000.0
		reticle.at += Vector2(sin(now * 1.7), cos(now * 2.3)) * sway * delta * 10.0
	reticle.advance(delta, size)
	if court != null:
		_stage.position = court.zoomed
		court.lean = (reticle.at / size.max(Vector2.ONE) - Vector2(0.5, 0.5)) * 2.0
	_reload = maxf(_reload - delta, 0.0)
	reticle.reload = _reload / RELOAD
	if _shot_for < 0.0:
		return
	_shot_for += delta
	var done := minf(_shot_for / SHOT_TIME, 1.0)
	var ray := aim_ray()
	_bullet.visible = done < 1.0
	_bullet.global_position = _shot_from.lerp(_shot.get("at", ray[0] + ray[1] * 12.0), done)
	if done >= 1.0:
		_shot_for = -1.0
		if not _over:
			shot_landed(_shot)


func show_keys() -> void:
	_keys.text = keys_text()


func finish(outcome: String, wait := 0.0) -> void:
	hold_mouse(false)
	super(outcome, wait)


func hold_mouse(held: bool) -> void:
	if _aiming:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if held else Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	var pad := _using_pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		pad = true
	elif event is InputEventKey or event is InputEventMouse:
		pad = false
	if pad != _using_pad:
		_using_pad = pad
		show_keys()


func _unhandled_input(event: InputEvent) -> void:
	if _over or not _aiming:
		return
	if event is InputEventMouseMotion:
		reticle.follow(event)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event.button_index == MOUSE_BUTTON_LEFT:
		# A browser lets go of the mouse by itself, so a click takes it back, and still fires.
		hold_mouse(true)
		fire()
	elif event is InputEventJoypadMotion:
		# Triggers send many events for one pull, so only the first is a shot.
		if Input.is_action_just_pressed("trial_fire") and event.is_action("trial_fire"):
			fire()
	elif event.is_echo():
		return
	elif event.is_action_pressed("trial_fire"):
		fire()
	else:
		other_press(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED or what == NOTIFICATION_EXIT_TREE:
		hold_mouse(false)
	elif what == NOTIFICATION_ENABLED and not _over:
		hold_mouse(true)
