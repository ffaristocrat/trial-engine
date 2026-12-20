extends Control
## Registration marks and a graduated dial, scaled to the live viewport.
const Look := preload("look.gd")
const Options := preload("options.gd")

var side := ""
var picture := false
var phase := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	if side != "" and not Options.now.calm and Look.response > 0:
		phase = 0.5
		create_tween().tween_method(_turn, phase, 0.0, Look.response * 4).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func _turn(value: float) -> void:
	phase = value
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var ink := Look.accent
	var menu := side == ""
	if side == "right":
		draw_set_transform(Vector2(w, 0), 0, Vector2(-1, 1))
	if not menu and side != "centre":
		var x := w * 0.49
		var slope := h * 0.12
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(x+slope,0), Vector2(x,h), Vector2(0,h)]), Color(Look.back, 0.94))
		for i in [0, 10, 15]:
			draw_line(Vector2(x+slope+i,0), Vector2(x+i,h), ink, 6 if i == 0 else 1, true)
	elif picture:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Look.back, 0.68))
	var center := Vector2(w * (0.93 if menu else 0.78), h * 0.46)
	var r := h * 0.41
	var strength := 0.085 if menu else (0.32 if side == "centre" else 0.95)
	if not picture:
		_dial(center, r, ink, strength)
	for i in 14:
		var p := Vector2(28 + 11*i, h-10)
		draw_line(p, p+Vector2(6,-10), ink, 5, true)
	draw_line(Vector2(196,h-15), Vector2(w-28,h-15), Color(ink,0.4), 1)


func _dial(center: Vector2, r: float, ink: Color, strength: float) -> void:
	var line := Color(ink, strength)
	for radius: float in [0.54, 0.91, 1.0, 1.04]:
		draw_arc(center, r*radius, 0, TAU, 180, Color(ink, strength*0.55), 1.5, true)
	for i in 120:
		var axis := Vector2.from_angle(i * TAU / 120 + phase)
		draw_line(center + axis*r*(0.92 if i%5 == 0 else 0.97), center + axis*r, line, 3 if i%5 == 0 else 1, true)
	for i in 3:
		var a := i * TAU / 3 - phase - 0.4
		draw_arc(center, r*0.84, a, a+1.55, 64, line, 9, true)
		draw_arc(center, r*0.60, a, a+0.48, 32, Color(Look.focus, strength), 4, true)
	for i in 4:
		var axis := Vector2.from_angle(i * PI / 2)
		draw_line(center + axis*r*0.09, center + axis*r*0.72, line, 2, true)
	draw_circle(center, 7, line)
