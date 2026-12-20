extends Control
## Health, focus and time, drawn along the top of the screen.

const Look := preload("../ui/look.gd")

const FAST := 3.0
var fast_forward := false:
	set(value):
		if value != fast_forward:
			fast_forward = value
			queue_redraw()

var flash := 0.0
var impact: Tween
var health := 5:
	set(value):
		if value < health and is_inside_tree() and Look.response > 0 and not Look.Options.now.calm:
			if impact:
				impact.kill()
			impact = create_tween()
			impact.tween_method(_fade, 1.0, 0.0, Look.response * 2)
		health = value
var most_health := 5
var focus := 1.0  # 0 to 1
var shows_focus := false
var time_left := -1.0  # seconds, or less than 0 for no limit


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _fade(amount: float) -> void:
	flash = amount
	queue_redraw()


func _draw() -> void:
	var span := minf(most_health * 30, size.x * 0.35)
	var step := span / maxf(most_health, 1)
	if Look.graphics:
		draw_rect(Rect2(12, 12, span + 20, 41 if shows_focus else 28), Look.panel_color)
	for i in most_health:
		var box := Rect2(24 + i * step, 20, step * 0.8, 12)
		draw_rect(box.grow(2), Color(0, 0, 0, 0.6))
		var color := Look.health if i < health else Look.dim.darkened(0.7)
		if i == health:
			color = color.lerp(Look.text_color, flash)
		if Look.graphics:
			var shift := Vector2(minf(step * 0.1, 3), 0)
			draw_colored_polygon(PackedVector2Array([box.position+shift, Vector2(box.end.x,20)+shift, box.end-shift, Vector2(box.position.x,32)-shift]), color)
		else:
			draw_rect(box, color)
	if fast_forward:
		var origin := Vector2(span+44, 27)
		draw_rect(Rect2(origin-Vector2(8,16),Vector2(94,34)),Look.panel_color)
		for i in 2:
			var tip := origin+Vector2(i*14,0)
			draw_colored_polygon(PackedVector2Array([tip+Vector2(0,-10),tip+Vector2(13,0),tip+Vector2(0,10)]),Look.accent)
		draw_string(ThemeDB.fallback_font,origin+Vector2(34,8),"%d×" % FAST,HORIZONTAL_ALIGNMENT_LEFT,-1,22,Look.text_color)
	if shows_focus:
		var bar := Rect2(24, 42, span - step * 0.2, 6)
		draw_rect(bar.grow(2), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * focus, bar.size.y)), Look.focus)
	if time_left >= 0.0:
		var seconds := ceili(time_left)
		var text := "%d:%02d" % [seconds / 60, seconds % 60]
		var font := ThemeDB.fallback_font
		var height := Look.scaled(30)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
		var place := Vector2(size.x - width - 28, 14 + height)
		if Look.graphics:
			draw_rect(Rect2(place.x-14, 10, width+28, height+12), Look.panel_color)
			draw_rect(Rect2(place.x-14, 10, 4, height+12), Look.accent if seconds > 20 else Look.health)
		draw_string_outline(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 8, Color.BLACK)
		draw_string(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, Look.text_color if time_left > 20.0 else Look.health)
