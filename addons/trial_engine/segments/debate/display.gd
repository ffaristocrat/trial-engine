extends "../../trial/gauges.gd"
## Keep the play field clear between four fixed instruments.

var badges := []
var handoff := 0.0
var witness := ""
var turn := 0
var total := 0
var clues: Array[Dictionary] = []
var rotation_left := 0.0
var selected := 0:
	set(value):
		if value != selected and not Look.Options.now.calm:
			rotation_left = signf(value - selected) * TAU / clampi(clues.size(), 6, 10)
		selected = value
var caption := ""
var falsehood := ""
var concentrating := false


func _process(delta: float) -> void:
	if rotation_left != 0.0:
		rotation_left = move_toward(rotation_left, 0.0, delta * 7.0)
		queue_redraw()


func _draw() -> void:
	var ink := Look.outline_color
	var paper := Look.text_color
	var gold := Look.accent
	var cyan := Look.focus
	if concentrating:
		for i in 10:
			draw_rect(Rect2(Vector2.ZERO, size).grow(-i * 3), Color(cyan, 0.3 - i * 0.03), false, 3)
	for badge in badges:
		var pos: Vector2 = badge.at * size
		_plate(pos - Vector2(4, 3), 75, 35, ink)
		_plate(pos, 67, 29, Look.health)
		_text("×%d" % badge.hits, pos + Vector2(17, 22), 21, ink, 44)
	if witness != "":
		_plate(Vector2(14, 20), 304, 51, ink)
		_plate(Vector2(18, 20), 6, 51, gold)
		_text(witness, Vector2(48, 48), 25, paper, 252)
		var step := minf(16, 248.0 / maxi(total, 1))
		for i in total:
			_plate(Vector2(43 + step*i, 58), step * 0.72, 5, gold if i == turn else Look.dim.darkened(0.45))
		if handoff > 0.0 and handoff < 1.0:
			_plate(Vector2(18, 72), 288 * handoff, 4, gold)
	var width := minf(size.x * 0.35, most_health * (TICKET.x + TICKET_GAP)) + 60
	var start := size.x - width - 10
	_plate(Vector2(start, 12), width - 12, 58, ink)
	draw_set_transform(Vector2(start, 4))
	_draw_health()
	draw_set_transform(Vector2.ZERO)
	if fast_forward:
		_draw_fast(Vector2(start - 106, 26))
	if time_left >= 0:
		var stamp := floori(time_left * 100)
		var clock := "%02d:%02d.%02d" % [stamp / 6000, stamp / 100 % 60, stamp % 100]
		_plate(Vector2(size.x-246, size.y-106), 208, 54, ink)
		var tint := Look.health if time_left < LOW_TIME else gold
		_plate(Vector2(size.x-250, size.y-54), 204, 3, tint)
		_numerals(clock, size - Vector2(213, 66), 36, tint)
	if not clues.is_empty():
		_magazine()


func _plate(at: Vector2, w: float, h: float, color: Color) -> void:
	if Look.graphics:
		draw_colored_polygon(_leaning(at + Vector2.DOWN*h, Vector2(w,h)), color)
	else:
		draw_rect(Rect2(at,Vector2(w,h)), color)


func _text(value: String, at: Vector2, height: int, tint: Color, limit: float) -> void:
	var font: Font = Look.heavy_font if Look.heavy_font else ThemeDB.fallback_font
	var px := Look.scaled(height)
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var fit := minf(limit / maxf(1, width), float(height + 3) / px)
	draw_set_transform(at, 0, Vector2.ONE * fit)
	draw_string(font, Vector2.ZERO, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
	draw_set_transform(Vector2.ZERO)


func _magazine() -> void:
	var ink := Look.outline_color
	var color := Look.noise if falsehood != "" else Look.focus
	var y := size.y - maxf(110, 56 + 42 * Look.Options.now.text_size)
	var hub := Vector2(78, y + 6)
	var width := minf(440, size.x * 0.44)
	_plate(Vector2(80,y-39), 205, 27, ink)
	_text("%s   %02d / %02d" % [caption.to_upper(), selected+1, clues.size()], Vector2(139,y-19), 16, color, 140)
	_plate(Vector2(66,y-12), width, 50, ink)
	_plate(Vector2(68,y-9), width-8, 42, color)
	_plate(Vector2(69,y-7), width-16, 36, Look.text_color)
	_text(falsehood if falsehood != "" else clues[selected].name, Vector2(143,y+21), 25, ink, width-100)
	if Look.graphics:
		draw_circle(hub, 55, ink, true, -1, true)
		draw_arc(hub, 49, 0, TAU, 64, color, 3, true)
		draw_circle(hub, 43, color, true, -1, true)
		draw_circle(hub, 10, ink)
		var count := clampi(clues.size(), 6, 10)
		for i in count:
			var at := hub + Vector2.from_angle(TAU * (i - selected) / count + rotation_left)*28
			draw_circle(at, 9, ink, true, -1, true)
			if i == selected % count:
				draw_circle(at, 8, Look.accent, true, -1, true)
				draw_circle(at, 3, ink)
