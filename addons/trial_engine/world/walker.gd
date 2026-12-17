extends CharacterBody3D
## The player on foot: first-person movement, looking around, and easing in close to things.
## The numbers come from the walking test in phase 0.

const Controls := preload("../ui/controls.gd")
const Options := preload("../ui/options.gd")

const WALK := 3.5
const RUN := 5.6
const SPEED_UP := 24.0
const SLOW_DOWN := 30.0
const MOUSE_LOOK := 0.12  # degrees per pixel
const STICK_LOOK := 170.0  # degrees per second
const STICK_LOOK_VERTICAL := 0.65
const STICK_SMOOTHING := 0.04
const EYES := 1.55
const FOV := 65.0
const BOB := 0.02
const STRIDE := 0.8
const CLOSE_UP_TIME := 0.45

var camera := Camera3D.new()
## False while something else has the player's attention.
var active := true
## True where the player can only look around.
var rooted := false
var yaw := 0.0
var pitch := 0.0

var _was := Vector3.ZERO
var _now := Vector3.ZERO
var _walked := 0.0
var _bob := 0.0
var _look := Vector2.ZERO
var _close := 0.0  # 0 = the player's own view, 1 = close up
var _close_wanted := false
var _close_view := Transform3D.IDENTITY


func _init() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	camera.top_level = true
	camera.near = 0.03
	camera.fov = FOV
	add_child(camera)


## Stands at a marker, looking the way its arrow points.
func place(at: Transform3D) -> void:
	position = at.origin
	velocity = Vector3.ZERO
	_was = position
	_now = position
	yaw = at.basis.get_euler().y
	pitch = 0.0
	_close = 0.0
	_close_wanted = false
	_place_camera(0.0)


## Eases the camera in to look at a point from `distance` away.
func look_close(point: Vector3, distance: float) -> void:
	var away := camera.global_position - point
	away.y *= 0.5
	if away.length() < 0.05:
		away = camera.global_basis.z
	var from := point + away.normalized() * distance
	# The text box covers the bottom of the screen, so aim a little low to lift the subject.
	_close_view = Transform3D(Basis.IDENTITY, from).looking_at(point - Vector3.UP * 0.12)
	_close_wanted = true


func look_away() -> void:
	_close_wanted = false


func turn(degrees: Vector2) -> void:
	degrees *= Options.now.look_speed
	yaw -= deg_to_rad(degrees.x)
	pitch = clampf(pitch - deg_to_rad(degrees.y) * (-1.0 if Options.now.invert_look else 1.0), -1.4, 1.4)


func _unhandled_input(event: InputEvent) -> void:
	if active and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		turn(event.screen_relative * MOUSE_LOOK)


func _physics_process(delta: float) -> void:
	var wanted := Vector2.ZERO
	if active and not rooted:
		wanted = (Input.get_vector("trial_left", "trial_right", "trial_forward", "trial_back")
				+ Controls.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, 1.0)).limit_length()
	var target := Basis(Vector3.UP, yaw) * Vector3(wanted.x, 0, wanted.y) * (RUN if Input.is_action_pressed("trial_run") else WALK)
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(target, (SPEED_UP if wanted != Vector2.ZERO else SLOW_DOWN) * delta)
	velocity = Vector3(flat.x, velocity.y - 9.8 * delta, flat.z)
	move_and_slide()
	_was = _now
	_now = position
	_walked += Vector2(_now.x - _was.x, _now.z - _was.z).length()


func _process(delta: float) -> void:
	_look = _look.lerp(Controls.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y), 1.0 - exp(-delta / STICK_SMOOTHING))
	if active:
		turn(_look * Vector2(1.0, STICK_LOOK_VERTICAL) * STICK_LOOK * delta)
	_place_camera(delta)


func _place_camera(delta: float) -> void:
	# Movement runs at 60 steps a second; blending between steps keeps faster screens smooth.
	var at := _was.lerp(_now, Engine.get_physics_interpolation_fraction())
	_bob = lerpf(_bob, clampf(Vector2(velocity.x, velocity.z).length() / 2.0, 0.0, 1.0), 1.0 - exp(-delta * 10.0))
	at.y += EYES - absf(sin(_walked / STRIDE * PI)) * _bob * (0.0 if Options.now.calm else BOB)
	var own := Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), at)
	_close = move_toward(_close, 1.0 if _close_wanted else 0.0, delta / CLOSE_UP_TIME)
	camera.global_transform = own.interpolate_with(_close_view, smoothstep(0.0, 1.0, _close)) if _close > 0.0 else own
