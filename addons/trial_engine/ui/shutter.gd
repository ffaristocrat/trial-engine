extends Control
## A split shutter over both the 3D viewport and Controls. Never takes input.
const Look := preload("look.gd")
var amount := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 100
	var tween := create_tween()
	tween.tween_method(_open, 0.0, 1.0, minf(Look.response * 1.8, 0.4))
	tween.tween_callback(queue_free)


func _open(value: float) -> void:
	amount = value
	queue_redraw()


## Two halves of ink part from a split that leans at the slant, each edge printed with a yellow strip and a
## paper rule behind it.
func _draw() -> void:
	var skew := size.y * Look.LEAN
	for direction: int in [-1, 1]:
		var edge := size.x * (0.5 + direction)
		var x := size.x * 0.5 + direction * (size.x + skew + 100) * 0.5 * (1.0 - pow(1.0 - amount, 2))
		var top := Vector2(x + skew * 0.5, 0)
		var bottom := Vector2(x - skew * 0.5, size.y)
		draw_colored_polygon([Vector2(edge, 0), top, bottom, Vector2(edge, size.y)], Look.back)
		var inward := Vector2(direction * 12, 0)
		draw_colored_polygon([top, top + inward, bottom + inward, bottom], Look.accent)
		draw_line(top + inward * 1.8, bottom + inward * 1.8, Look.text_color, Look.RULE)
