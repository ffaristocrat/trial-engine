extends Button
## Keep the hit area stationary while the selection marker moves.
const Options := preload("options.gd")

var ink: Color
var active_ink: Color
var duration: float
var progress := 0.0
var transition: Tween


func _ready() -> void:
	for event: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited, button_down, button_up]:
		event.connect(_respond)
	_respond()


func _respond() -> void:
	if transition:
		transition.kill()
	var target := 0.0
	if not disabled and (has_focus() or is_hovered()):
		target = 1.45 if is_pressed() else 1.0
	if Options.now.calm or duration == 0 or is_equal_approx(progress, target):
		_mark(target)
		return
	transition = create_tween()
	transition.tween_method(_mark, progress, target, duration).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


func _mark(value: float) -> void:
	progress = value
	queue_redraw()


func _draw() -> void:
	if disabled:
		return
	var tint := active_ink if has_focus() or is_hovered() or is_pressed() else ink
	var h := size.y * 0.5
	var length := minf(h - 5, 4 + progress * 11)
	draw_line(Vector2(4, h - length), Vector2(4, h + length), Color(tint, 0.32 + 0.68 * minf(progress, 1)), 3)
	if progress > 0:
		var point := Vector2(6 + 6 * progress, h)
		draw_polyline(PackedVector2Array([point + Vector2(-4,-5), point, point + Vector2(-4,5)]), Color(tint, minf(progress, 1)), 2, true)
