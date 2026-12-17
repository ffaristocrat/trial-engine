extends Control
## The blocks, over the picture they hide.

const COLORS := [Color(0.9, 0.36, 0.4), Color(0.33, 0.66, 0.95), Color(0.96, 0.76, 0.28), Color(0.42, 0.78, 0.5), Color(0.72, 0.5, 0.9)]

var columns := 12
var rows := 7
var cells: Array = []  # kind of each block, row by row, or -1 where it is gone
var picture: Texture2D
var marked := Vector2i(-1, -1)
var group: Array = []  # the blocks that would go


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func cell_size() -> float:
	return minf(size.x / columns, size.y / rows)


func corner() -> Vector2:
	return (size - Vector2(columns, rows) * cell_size()) / 2.0


func cell_at(point: Vector2) -> Vector2i:
	var at := Vector2i(((point - global_position - corner()) / cell_size()).floor())
	return at if at.x >= 0 and at.y >= 0 and at.x < columns and at.y < rows else Vector2i(-1, -1)


func _draw() -> void:
	var each := cell_size()
	var from := corner()
	var whole := Rect2(from, Vector2(columns, rows) * each)
	draw_rect(whole.grow(6), Color(0.04, 0.045, 0.08, 0.95))
	if picture != null:
		draw_texture_rect(picture, whole, false)
	else:
		# No picture yet: a plain card with a ring on it.
		draw_rect(whole, Color(0.82, 0.78, 0.66))
		draw_arc(whole.get_center(), whole.size.y * 0.3, 0, TAU, 64, Color(0.5, 0.42, 0.3), 14.0, true)
	for i in cells.size():
		if cells[i] < 0:
			continue
		var at := Vector2i(i % columns, i / columns)
		var box := Rect2(from + Vector2(at) * each, Vector2.ONE * each).grow(-2)
		var color: Color = COLORS[cells[i]]
		draw_rect(box, color.darkened(0.25))
		draw_rect(box.grow(-4), color.lightened(0.35) if at in group else color)
		_draw_sign(cells[i], box.get_center(), each * 0.2)
	if marked.x >= 0:
		draw_rect(Rect2(from + Vector2(marked) * each, Vector2.ONE * each), Color.WHITE, false, 4.0)


## Each kind has a sign as well as a colour.
func _draw_sign(kind: int, at: Vector2, half: float) -> void:
	var color := Color(1, 1, 1, 0.85)
	match kind:
		0:
			draw_arc(at, half, 0, TAU, 24, color, 4.0, true)
		1:
			draw_rect(Rect2(at - Vector2.ONE * half * 0.85, Vector2.ONE * half * 1.7), color, false, 4.0)
		2:
			draw_colored_polygon([at + Vector2(0, -half), at + Vector2(half, half * 0.8), at + Vector2(-half, half * 0.8)], color)
		3:
			draw_line(at - Vector2(half, 0), at + Vector2(half, 0), color, 5.0, true)
			draw_line(at - Vector2(0, half), at + Vector2(0, half), color, 5.0, true)
		_:
			draw_colored_polygon([at + Vector2(0, -half), at + Vector2(half, 0), at + Vector2(0, half), at + Vector2(-half, 0)], color)
