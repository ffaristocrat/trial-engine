extends Control
## Draws the beats as they glide towards the ring.

const AHEAD := 2.2  # seconds that fit between the ring and the edge
const COLORS := { x = Color(0.35, 0.75, 1.0), o = Color(1.0, 0.42, 0.45) }

var notes: Array = []
var time := 0.0
var flash := 0.0  # 1 just after a hit, falling to 0
var flash_color := Color.WHITE


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var y := size.y * 0.74
	var ring := Vector2(size.x * 0.26, y)
	draw_rect(Rect2(0, y - 46, size.x, 92), Color(0.03, 0.035, 0.07, 0.82))
	draw_line(Vector2(0, y), Vector2(size.x, y), Color(1, 1, 1, 0.12), 2.0)
	draw_arc(ring, 32 + flash * 14, 0, TAU, 48, flash_color.lerp(Color.WHITE, 1.0 - flash), 5.0, true)
	for note: Dictionary in notes:
		var off: float = note.time - time
		if note.judged or off > AHEAD or off < -0.3:
			continue
		var at := ring + Vector2(off / AHEAD * (size.x - ring.x), 0)
		draw_circle(at, 25, Color.BLACK)
		draw_circle(at, 21, COLORS[note.kind])
		# Told apart by shape as well as colour.
		if note.kind == "x":
			draw_line(at + Vector2(-8, -8), at + Vector2(8, 8), Color.WHITE, 4.0, true)
			draw_line(at + Vector2(8, -8), at + Vector2(-8, 8), Color.WHITE, 4.0, true)
		else:
			draw_arc(at, 9, 0, TAU, 24, Color.WHITE, 4.0, true)
