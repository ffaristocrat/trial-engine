extends Control
## The trail of a cut, fading behind the reticle.

const LASTS := 0.22

var _points: Array = []  # [position, age]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add(at: Vector2) -> void:
	_points.append([at, 0.0])


func _process(delta: float) -> void:
	for point: Array in _points:
		point[1] += delta
	_points = _points.filter(func(point: Array) -> bool: return point[1] < LASTS)
	queue_redraw()


func _draw() -> void:
	for i in range(1, _points.size()):
		var left: float = 1.0 - _points[i][1] / LASTS
		draw_line(_points[i - 1][0], _points[i][0], Color(0.5, 0.95, 1.0, left * 0.5), 18.0 * left, true)
		draw_line(_points[i - 1][0], _points[i][0], Color(1, 1, 1, left), 6.0 * left, true)
