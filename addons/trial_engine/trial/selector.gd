extends Control
## A marker over the person who would be chosen, with their name.

const Look := preload("../ui/look.gd")

var at := Vector2.ZERO
var title := ""

var _age := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	var bob := 0.0 if Look.Options.now.calm or Look.response <= 0 else sin(_age * 5.0) * 4.0
	var tip := at + Vector2(0, bob - 4.0)
	var arrow := PackedVector2Array([tip, tip + Vector2(-16, -22), tip + Vector2(16, -22)])
	var edge := PackedVector2Array([tip + Vector2(0, 6), tip + Vector2(-23, -26), tip + Vector2(23, -26)])
	draw_colored_polygon(edge, Look.outline_color)
	draw_colored_polygon(arrow, Look.accent)
	# The name on a yellow tab at the slant.
	var font := ThemeDB.fallback_font
	var size := Look.scaled(26)
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var height := size * 1.3
	var base := tip + Vector2(0, -34)
	var lean := height * Look.LEAN / 2.0
	var half := width / 2.0 + 16
	var outer := PackedVector2Array([base + Vector2(-half - lean - 2, 2), base + Vector2(-half + lean - 2, -height - 2),
			base + Vector2(half + lean + 2, -height - 2), base + Vector2(half - lean + 2, 2)])
	draw_colored_polygon(outer, Look.outline_color)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-half - lean, 0), base + Vector2(-half + lean, -height),
			base + Vector2(half + lean, -height), base + Vector2(half - lean, 0)]), Look.accent)
	draw_string(font, base + Vector2(-width / 2.0, -height * 0.27), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Look.back)
