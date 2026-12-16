extends Control
## Draws the reticle at `at`, in viewport coordinates.

var at := Vector2.ZERO
var over_target := false
var recoil := 0.0  # 1 just after a shot, falling to 0
var reload := 0.0  # 1 when a shot has just been fired, 0 when ready


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var color := Color(1.0, 0.8, 0.2) if over_target else Color.WHITE
	var radius := 20.0 + recoil * 12.0
	draw_arc(at, radius, 0, TAU, 48, Color(0, 0, 0, 0.6), 5.0, true)
	draw_arc(at, radius, -PI / 2, -PI / 2 + TAU * (1.0 - reload), 48, color, 2.0, true)
	for i in 4:
		var way := Vector2.from_angle(i * PI / 2)
		draw_line(at + way * (radius - 5), at + way * (radius + 7), color, 2.0, true)
	draw_circle(at, 2.5, color)
