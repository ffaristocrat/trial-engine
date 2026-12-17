extends Control
## Health, focus and time, drawn along the top of the screen.

const Look := preload("../ui/look.gd")

var health := 5
var most_health := 5
var focus := 1.0  # 0 to 1
var shows_focus := false
var time_left := -1.0  # seconds, or less than 0 for no limit


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	for i in most_health:
		var box := Rect2(24 + i * 30, 20, 24, 12)
		draw_rect(box.grow(2), Color(0, 0, 0, 0.6))
		draw_rect(box, Look.health if i < health else Color(0.25, 0.2, 0.24))
	if shows_focus:
		var bar := Rect2(24, 42, most_health * 30 - 6, 6)
		draw_rect(bar.grow(2), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * focus, bar.size.y)), Look.focus)
	if time_left >= 0.0:
		var seconds := ceili(time_left)
		var text := "%d:%02d" % [seconds / 60, seconds % 60]
		var font := ThemeDB.fallback_font
		var height := Look.scaled(30)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
		var place := Vector2(size.x - width - 28, 14 + height)
		draw_string_outline(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 8, Color.BLACK)
		draw_string(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, Color.WHITE if time_left > 20.0 else Look.health)
