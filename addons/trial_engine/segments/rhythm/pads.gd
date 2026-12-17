extends Control
## The four buttons, the beats closing in on them, and the opponent's health.

const Look := preload("../../ui/look.gd")

const AHEAD := 1.3  # seconds before a beat that its ring appears
const PAD := 40.0  # radius
const APART := 118.0
const PLACES := { l = Vector2(-1, 0), d = Vector2(0, 0.82), u = Vector2(0, -0.82), r = Vector2(1, 0) }
const COLORS := { l = Color(0.35, 0.7, 1.0), d = Color(0.4, 0.85, 0.5), u = Color(1.0, 0.8, 0.3), r = Color(1.0, 0.42, 0.45) }
const FEVER := Color(1.0, 0.55, 0.95)

var notes: Array = []
var time := 0.0
var held := {}  # button -> true while it is down
var flash := {}  # button -> 1 just after a hit, falling to 0
var fever := 0.0  # how full the meter is, from 0 to 1
var fever_left := 0.0  # the same for the time left, while it lasts
var health := 1.0
var stages := 3
var opponent := ""
var using_pad := false
var letters := { l = "X", d = "A", u = "Y", r = "B" }  # what a gamepad calls them
var ready_text := ""  # what to say once fever can be started
var pieces := {}  # button -> text, in the last part

var _shown_health := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func middle() -> Vector2:
	return Vector2(size.x / 2.0, size.y * 0.735)


func place_of(button: String) -> Vector2:
	return middle() + PLACES[button] * APART * (1.0 if pieces.is_empty() else 1.15)


## The button under a point, or "".
func button_at(point: Vector2) -> String:
	for button: String in PLACES:
		if place_of(button).distance_to(point) < PAD * 1.35:
			return button
	return ""


func advance(delta: float) -> void:
	for button: String in flash:
		flash[button] = maxf(flash[button] - delta * 5.0, 0.0)
	_shown_health = move_toward(_shown_health, health, delta * 0.6)
	queue_redraw()


func _draw() -> void:
	_draw_health()
	draw_circle(middle(), APART * 1.42, Color(0.03, 0.035, 0.07, 0.5))
	for button: String in PLACES:
		_draw_pad(button)
	if not pieces.is_empty():
		return
	_draw_fever()
	for i in range(notes.size() - 1, -1, -1):
		_draw_note(notes[i])


func _draw_pad(button: String) -> void:
	var at := place_of(button)
	var lit: float = flash.get(button, 0.0)
	var color: Color = FEVER if fever_left > 0.0 else COLORS[button]
	draw_circle(at, PAD + 5, Color.BLACK)
	draw_circle(at, PAD + lit * 7.0, color.darkened(0.55).lerp(color, maxf(lit, 0.75 if held.get(button, false) else 0.0)))
	draw_arc(at, PAD, 0, TAU, 48, color, 3.0, true)
	if using_pad:
		_text(letters[button], at + Vector2(0, 11), 30, Color.WHITE)
	else:
		var way: Vector2 = PLACES[button].normalized()
		var across := Vector2(-way.y, way.x)
		draw_colored_polygon([at + way * 17, at - way * 10 + across * 15, at - way * 10 - across * 15], Color.WHITE)
	if pieces.has(button):
		# Beside the button, on the outside, so that nothing lies under anything else.
		var width := ThemeDB.fallback_font.get_string_size(pieces[button], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.scaled(26)).x
		_text(pieces[button], at + Vector2((PAD + 18 + width / 2.0) * (-1.0 if button == "l" else 1.0), 9), 26, color.lightened(0.5))


func _draw_note(note: Dictionary) -> void:
	var off: float = note.time - time
	if note.done or off > AHEAD:
		return
	if note.kind == "*":
		_draw_mash(note, off)
		return
	var at := place_of(note.kind)
	var color: Color = FEVER if fever_left > 0.0 else COLORS[note.kind]
	if note.started:
		# What is left of a hold runs down round the button.
		var left := clampf((note.end - time) / maxf(note.end - note.time, 0.01), 0.0, 1.0)
		draw_arc(at, PAD + 13, -PI / 2, -PI / 2 + TAU * left, 48, color, 10.0, true)
		return
	var near := clampf(1.0 - off / AHEAD, 0.0, 1.0)
	color.a = 0.25 + 0.75 * near
	var radius := PAD + maxf(off, 0.0) / AHEAD * PAD * 2.2
	draw_arc(at, radius, 0, TAU, 64, color, 4.0 + near * 3.0, true)
	if note.end > note.time:
		# A hold has a second ring, so it can be told from a tap in time.
		draw_arc(at, radius + 11, 0, TAU, 64, Color(color, color.a * 0.6), 5.0, true)


func _draw_mash(note: Dictionary, off: float) -> void:
	var near := clampf(1.0 - off / AHEAD, 0.0, 1.0)
	if off > 0.0:
		draw_arc(middle(), APART * (1.4 + off), 0, TAU, 96, Color(1, 1, 1, near), 5.0, true)
		return
	var left := clampf((note.end - time) / maxf(note.end - note.time, 0.01), 0.0, 1.0)
	draw_arc(middle(), APART * 1.4, -PI / 2, -PI / 2 + TAU * left, 96, Color.WHITE, 8.0, true)
	_text("x%d" % maxi(note.need - note.presses, 0), middle() + Vector2(0, 16), 46, Color.WHITE)


func _draw_fever() -> void:
	var full := fever_left if fever_left > 0.0 else fever
	var bar := Rect2(middle().x - 130, size.y - 22, 260, 10)
	draw_rect(bar.grow(3), Color.BLACK)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * full, bar.size.y)), FEVER if fever_left > 0.0 or fever >= 1.0 else FEVER.darkened(0.4))
	if fever >= 1.0 and fever_left <= 0.0:
		_text(ready_text, bar.get_center() + Vector2(0, -14), 22 + int(sin(time * 8.0) * 2.0), FEVER)


func _draw_health() -> void:
	var bar := Rect2(size.x / 2.0 - 220, 30, 440, 16)
	draw_rect(bar.grow(3), Color.BLACK)
	draw_rect(bar, Color(0.22, 0.18, 0.24))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _shown_health, bar.size.y)), Color(1, 1, 1, 0.8))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(health, _shown_health), bar.size.y)), Color(0.93, 0.5, 0.25))
	for i in range(1, stages):
		var x := bar.position.x + bar.size.x * i / stages
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color.BLACK, 3.0)
	_text(opponent, Vector2(size.x / 2.0, 72), 20, Color.WHITE)


func _text(text: String, at: Vector2, height: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	height = Look.scaled(height)
	var from := at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x / 2.0, 0)
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 10, Color.BLACK)
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, color)
