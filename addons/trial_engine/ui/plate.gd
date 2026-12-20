extends Control
## The printed sheet behind menus: halftone tone, crop marks and a slanted rule, scaled to the live viewport.
## On a title screen, `side` is where the menu sits: a panel of ink there, its edge leaning at the slant.
const Look := preload("look.gd")
const Options := preload("options.gd")

var side := ""
var picture := false
var phase := 0.0  # 1 while the panel is still out of sight, 0 once it is in place

var _shade: ArrayMesh
var _shade_height := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	if side != "" and side != "centre" and not Options.now.calm and Look.response > 0:
		phase = 1.0
		create_tween().tween_method(_slide, phase, 0.0, Look.response * 3).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func _slide(value: float) -> void:
	phase = value
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var menu := side == ""
	if side == "right":
		draw_set_transform(Vector2(w, 0), 0, Vector2(-1, 1))
	if not menu and side != "centre":
		_panel(w, h)
	elif picture:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Look.back, 0.68))
	if not picture:
		# Tone in the open part of the sheet: raised-ink dots growing toward the far corner.
		var tone := Rect2(w * (0.55 if menu else 0.5), h * 0.35, w * (0.45 if menu else 0.5), h * 0.65)
		Look.halftone(self, tone, Look.button_color, 14.0, 0.0, 1.0, Vector2(1, 1))
	_crop_marks(w, h)
	# A run of slanted hash marks and a rule along the foot of the sheet.
	for i in 14:
		var p := Vector2(28 + 11 * i, h - 10)
		draw_line(p, p + Vector2(12 * Look.LEAN, -12), Look.accent, 5)
	draw_rect(Rect2(196, h - 16, w - 224, Look.RULE), Look.dim)


## A panel of ink with its edge leaning at the slant, then a yellow strip and a paper rule beside it.
func _panel(w: float, h: float) -> void:
	var x := w * 0.47 - phase * w * 0.6
	var lean := h * Look.LEAN
	# The left side reaches off the sheet, so the shape stays whole while the panel slides in from there.
	var left := minf(0.0, x) - 200.0
	draw_colored_polygon(PackedVector2Array([Vector2(left, 0), Vector2(x + lean, 0), Vector2(x, h), Vector2(left, h)]),
			Color(Look.back, 0.94) if picture else Look.back)
	if picture:
		# Halftone shade where the panel meets the picture, instead of a soft gradient. It is worked out
		# once from the leaning edge, and moves with the panel.
		if _shade == null or _shade_height != h:
			_shade_height = h
			var dots := PackedVector3Array()
			for row in int(h / 7.0) + 1:
				var y := row * 7.0 + 3.5
				for step in 13:
					dots.append(Vector3(lean * (1.0 - y / h) + step * 7.0 + (3.5 if row % 2 else 0.0), y, 3.6 * (1.0 - step / 13.0)))
			_shade = Look.dot_mesh(dots)
		if _shade != null:
			draw_mesh(_shade, null, Transform2D(0, Vector2(x, 0)), Look.back)
	draw_colored_polygon(PackedVector2Array([Vector2(x + lean, 0), Vector2(x + lean + 12, 0), Vector2(x + 12, h), Vector2(x, h)]), Look.accent)
	draw_line(Vector2(x + lean + 22, 0), Vector2(x + 22, h), Look.text_color, Look.RULE)


## Crop marks at the corners and a registration target, in ash, as at the edge of a printed sheet.
func _crop_marks(w: float, h: float) -> void:
	var ink := Look.dim
	for corner: Vector2 in [Vector2(18, 18), Vector2(w - 18, 18), Vector2(18, h - 34), Vector2(w - 18, h - 34)]:
		var out := Vector2(-1 if corner.x < w / 2 else 1, -1 if corner.y < h / 2 else 1)
		draw_line(corner, corner - Vector2(out.x * 22, 0), ink, Look.RULE)
		draw_line(corner, corner - Vector2(0, out.y * 22), ink, Look.RULE)
	var target := Vector2(w - 46, h - 62)
	draw_arc(target, 9, 0, TAU, 32, ink, Look.RULE, true)
	draw_line(target - Vector2(15, 0), target + Vector2(15, 0), ink, Look.RULE)
	draw_line(target - Vector2(0, 15), target + Vector2(0, 15), ink, Look.RULE)
