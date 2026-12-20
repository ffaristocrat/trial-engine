extends Control
## Health, focus and time, along the top of the screen: health as slanted tickets top left with the focus bar
## under them, and the clock top right on a plate of its own.

const Look := preload("../ui/look.gd")

const FAST := 3.0
const TICKET := Vector2(30, 22)  # pixels, before the slant
const TICKET_GAP := 7.0
const TOP_LEFT := Vector2(26, 20)
const LOW_TIME := 20.0  # seconds; below this the clock turns to the health colour
const CONDENSE := 0.78  # how wide the clock's numerals are drawn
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
	var right := _draw_health()
	if fast_forward:
		_draw_fast(Vector2(right + 22, TOP_LEFT.y))
	if time_left >= 0.0:
		_draw_clock()


## A parallelogram leaning at the slant, its bottom left corner at `at`.
static func _leaning(at: Vector2, size: Vector2) -> PackedVector2Array:
	var lean := size.y * Look.LEAN
	return PackedVector2Array([at, at + Vector2(lean, -size.y), at + Vector2(size.x + lean, -size.y), at + Vector2(size.x, 0)])


static func _grown(shape: PackedVector2Array, by: float) -> PackedVector2Array:
	var grown := Geometry2D.offset_polygon(shape, by, Geometry2D.JOIN_MITER)
	return grown[0] if grown.size() > 0 else shape


## Draws the tickets and the focus bar, and gives the right-hand edge of what it drew.
func _draw_health() -> float:
	var step := minf(TICKET.x + TICKET_GAP, size.x * 0.35 / maxf(most_health, 1))
	var ticket := Vector2(step - TICKET_GAP, TICKET.y)
	var base := TOP_LEFT + Vector2(0, TICKET.y)
	for i in most_health:
		var shape := _leaning(base + Vector2(i * step, 0), ticket)
		if not Look.graphics:
			draw_rect(Rect2(shape[0] - Vector2(0, ticket.y), ticket), Look.health if i < health else Look.dim.darkened(0.7))
			continue
		draw_colored_polygon(_grown(shape, Look.RULE), Look.outline_color)
		var stock := Look.health if i < health else Look.back
		if i == health:
			stock = stock.lerp(Look.text_color, flash)
		draw_colored_polygon(shape, stock)
		if i >= health:
			draw_polyline(shape + PackedVector2Array([shape[0]]), Look.dim, Look.RULE)
		# Punched notches, so each reads as a ticket.
		for side in [0.0, 1.0]:
			var middle := shape[0].lerp(shape[1], 0.5) + Vector2(ticket.x * side, 0)
			draw_circle(middle, 3.0, Look.outline_color)
	var right := base.x + most_health * step - TICKET_GAP + ticket.y * Look.LEAN
	if shows_focus:
		var bar := Vector2(right - base.x - 8 * Look.LEAN, 8)
		var under := base + Vector2(0, 8 + bar.y)
		var whole := _leaning(under, bar)
		draw_colored_polygon(_grown(whole, Look.RULE), Look.outline_color)
		draw_colored_polygon(whole, Look.back)
		if focus > 0.0:
			draw_colored_polygon(_leaning(under, Vector2(bar.x * focus, bar.y)), Look.focus)
	return right


func _draw_fast(at: Vector2) -> void:
	var plate := Rect2(at - Vector2(0, 2), Vector2(98, TICKET.y + 6))
	draw_rect(plate.grow(Look.RULE), Look.outline_color)
	draw_rect(plate, Look.button_color)
	draw_rect(Rect2(plate.position.x, plate.end.y - Look.RULE, plate.size.x, Look.RULE), Look.accent)
	var middle := Vector2(plate.position.x + 14, plate.get_center().y)
	for i in 2:
		var tip := middle + Vector2(i * 13, 0)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -9), tip + Vector2(12, 0), tip + Vector2(0, 9)]), Look.accent)
	_numerals("%d×" % FAST, Vector2(middle.x + 36, middle.y + 9), 26, Look.text_color)


## The clock: condensed numerals on a raised plate with a yellow rule, all pink when time is short.
func _draw_clock() -> void:
	var seconds := ceili(time_left)
	var text := "%d:%02d" % [seconds / 60, seconds % 60]
	var height := Look.scaled(40)
	var ink := Look.health if time_left < LOW_TIME else Look.text_color
	var width := _numeral_width(text, height)
	var plate := Rect2(size.x - width - 26 - 36, 14, width + 36, height + 14)
	if Look.graphics:
		draw_rect(plate.grow(Look.RULE), Look.outline_color)
		draw_rect(plate, Look.button_color)
		draw_rect(Rect2(plate.position.x, plate.end.y - Look.RULE * 2, plate.size.x, Look.RULE * 2),
				Look.health if time_left < LOW_TIME else Look.accent)
	_numerals(text, Vector2(plate.position.x + 18, plate.position.y + height * 0.86 + 4), height, ink)


func _numeral_width(text: String, height: int) -> float:
	var font: Font = Look.heavy_font if Look.heavy_font != null else ThemeDB.fallback_font
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x * CONDENSE


## Heavy numerals squeezed to a condensed width.
func _numerals(text: String, at: Vector2, height: int, color: Color) -> void:
	var font: Font = Look.heavy_font if Look.heavy_font != null else ThemeDB.fallback_font
	draw_set_transform(at, 0, Vector2(CONDENSE, 1))
	if not Look.graphics:
		draw_string_outline(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 8, Look.outline_color)
	draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, color)
	draw_set_transform(Vector2.ZERO)
