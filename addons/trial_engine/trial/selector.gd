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
	var tip := at + Vector2(0, sin(_age * 5.0) * 4.0 - 4.0)
	var arrow := PackedVector2Array([tip, tip + Vector2(-16, -22), tip + Vector2(16, -22)])
	var edge := PackedVector2Array([tip + Vector2(0, 6), tip + Vector2(-23, -26), tip + Vector2(23, -26)])
	draw_colored_polygon(edge, Color.BLACK)
	draw_colored_polygon(arrow, Look.accent)
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.scaled(26)).x
	var place := tip + Vector2(-width / 2.0, -38)
	draw_string_outline(font, place, title, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.scaled(26), 10, Color.BLACK)
	draw_string(font, place, title, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.scaled(26))
