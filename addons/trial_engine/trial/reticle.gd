extends Control
## Draws the reticle at `at`, and moves it with the stick.

const Controls := preload("../ui/controls.gd")
const Options := preload("../ui/options.gd")
const Look := preload("../ui/look.gd")

const STICK_SPEED := 1.1  # screens per second
const STICK_SLOWDOWN := 0.35  # over a target
const STICK_SMOOTHING := 0.04

var at := Vector2.ZERO
var over_target := false
var recoil := 0.0  # 1 just after a shot, falling to 0
var reload := 0.0  # 1 when a shot has just been fired, 0 when ready
var lying := false

var _stick := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Mouse movement. Where the mouse cannot be captured, the reticle simply follows the pointer.
func follow(event: InputEventMouseMotion) -> void:
	at = at + event.relative * Options.now.look_speed if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else event.position


func advance(delta: float, area: Vector2) -> void:
	var wanted := (Controls.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) + Controls.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)).limit_length()
	_stick = _stick.lerp(wanted, 1.0 - exp(-delta / STICK_SMOOTHING))
	at = (at + _stick * STICK_SPEED * Options.now.look_speed * area.y * (1.0 - STICK_SLOWDOWN if over_target else 1.0) * delta).clamp(Vector2.ZERO, area)
	recoil = maxf(recoil - delta * 6.0, 0.0)
	queue_redraw()


func _draw() -> void:
	# Paper, orange over a weak point, magenta for a lie; an ink ring under it keeps it on any background.
	var color := Look.noise if lying else Look.target if over_target else Look.text_color
	var radius := 20.0 + recoil * 12.0
	draw_arc(at, radius, 0, TAU, 48, Look.outline_color, 6.0, true)
	for i in 4:
		var way := Vector2.from_angle(i * PI / 2)
		draw_line(at + way * (radius - 6), at + way * (radius + 8), Look.outline_color, 6.0, true)
	draw_circle(at, 4.0, Look.outline_color)
	draw_arc(at, radius, -PI / 2, -PI / 2 + TAU * (1.0 - reload), 48, color, 2.0, true)
	for i in 4:
		var way := Vector2.from_angle(i * PI / 2)
		draw_line(at + way * (radius - 5), at + way * (radius + 7), color, 2.0, true)
	draw_circle(at, 2.5, color)
