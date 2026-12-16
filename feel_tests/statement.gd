extends Node3D
## One statement floating in the air. Its hit areas come from the laid-out text, so nothing is placed by hand.

const Styles := preload("styles.gd")
const FONT_SIZE := 64
const WRAP_WIDTH := 860.0  # in font pixels
const MAX_HEIGHT := 1.45  # metres; taller text shrinks to fit the screen
const FADE_IN := 0.2
const FADE_OUT := 0.35

var velocity := Vector3.ZERO
var lifetime := 5.0
var age := 0.0
## Set once a shot is certain to hit, so the statement cannot expire or drift before it lands.
var claimed := false
var broken := false
var marked_areas: Array[Rect2] = []  # in metres, on this node's own plane
var text_areas: Array[Rect2] = []
var show_areas := false
var shown_margin := 0.0

var _runs: Array[Label3D] = []
var _strips: Array[StandardMaterial3D] = []
var _strip_alphas: Array[float] = []
var _spin: Array[Vector3] = []
var _jolt := 0.0


## Removes the marks from `source` and gives the text and where the marked phrase starts and ends.
static func unmark(source: String) -> Dictionary:
	var start := source.find("[a]")
	var text := source.replace("[a]", "")
	return { text = text.replace("[/a]", ""), start = start, end = text.find("[/a]") }


## `source` marks its target phrase with [a]...[/a]. `em` is the text size in metres.
## `style` holds font, sizes, size_amount, color, marked_color, outline and strip.
## Calling it again restyles a statement that is already in the air.
func build(source: String, em: float, style: Dictionary) -> void:
	for child in get_children():
		child.free()
	_runs.clear()
	_strips.clear()
	marked_areas.clear()
	text_areas.clear()
	_strip_alphas.clear()
	show_areas = style.show_areas
	shown_margin = style.margin
	var parts := unmark(source)
	var text: String = parts.text
	var font: Font = style.font
	var pixel := em / FONT_SIZE

	# One piece per word, cut again where the marked phrase starts and ends.
	var pieces: Array[Dictionary] = []
	for found in RegEx.create_from_string("\\S+\\s*|\\s+").search_all(text):
		var cuts := [found.get_start(), clampi(parts.start, found.get_start(), found.get_end()),
				clampi(parts.end, found.get_start(), found.get_end()), found.get_end()]
		for i in 3:
			if cuts[i] < cuts[i + 1]:
				var size := Styles.word_scale(style.sizes, style.size_amount, found.get_string(),
						float(found.get_start()) / text.length(), i == 1)
				pieces.append({ from = cuts[i], to = cuts[i + 1], marked = i == 1, size = roundi(FONT_SIZE * size) })
	var paragraph := TextParagraph.new()
	paragraph.width = WRAP_WIDTH
	for piece in pieces:
		paragraph.add_string(text.substr(piece.from, piece.to - piece.from), font, piece.size)

	var server := TextServerManager.get_primary_interface()
	pixel = minf(pixel, MAX_HEIGHT / paragraph.get_size().y)
	var y := paragraph.get_size().y / 2.0
	for i in paragraph.get_line_count():
		var span := paragraph.get_line_range(i)
		var visible_end := span.x + text.substr(span.x, span.y - span.x).strip_edges(false, true).length()
		var rid := paragraph.get_line_rid(i)
		var whole := server.shaped_text_get_selection(rid, span.x, visible_end)
		var width := 0.0
		for stretch in whole:
			width = maxf(width, stretch.y)
		var baseline := y - paragraph.get_line_ascent(i)
		var height := paragraph.get_line_ascent(i) + paragraph.get_line_descent(i)
		if style.strip.a > 0.0:
			_add_strip(Vector2(width + 40.0, height * 0.92) * pixel, (y - height / 2.0) * pixel, style.strip)
		y -= height
		_add_letter_areas(rid, -width / 2.0, baseline, visible_end, parts.start, parts.end, pixel)
		for piece in pieces:
			var from := maxi(piece.from, span.x)
			var to := mini(piece.to, visible_end)
			if from >= to:
				continue
			var ascent := font.get_ascent(piece.size)
			var descent := font.get_descent(piece.size)
			for stretch in server.shaped_text_get_selection(rid, from, to):
				var area := Rect2(stretch.x - width / 2.0, baseline - descent, stretch.y - stretch.x, ascent + descent)
				area = Rect2(area.position * pixel, area.size * pixel)
				_add_run(text.substr(from, to - from), area, pixel, piece.size, piece.marked, style)
	for area in marked_areas:
		_add_outline(area, Color(1.0, 0.2, 0.2, 0.45))
	for area in text_areas:
		_add_outline(area, Color(0.3, 0.6, 1.0, 0.35))
	_show_age()


## One box per letter, as tall as that letter, so the edge steps up and down along a word.
## Boxes join up sideways. A space is as tall as a small letter, so a phrase has no holes in it.
func _add_letter_areas(rid: RID, left: float, baseline: float, end: int, marked_from: int, marked_to: int, pixel: float) -> void:
	var server := TextServerManager.get_primary_interface()
	var x := left
	for glyph in server.shaped_text_get_glyphs(rid):
		var width: float = glyph.advance * glyph.repeat
		var at: int = glyph.start
		if at < end and width > 0.0:
			var span := _letter_height(glyph.font_rid, glyph.font_size, glyph.index)
			var marked := at >= marked_from and at < marked_to
			if span == Vector2.ZERO:
				span.y = _letter_height(glyph.font_rid, glyph.font_size,
						server.font_get_glyph_index(glyph.font_rid, glyph.font_size, "x".unicode_at(0), 0)).y
			var area := Rect2(x, baseline + span.x, width, span.y - span.x)
			(marked_areas if marked else text_areas).append(Rect2(area.position * pixel, area.size * pixel))
		x += width


## How far a letter reaches below and above the line it stands on, in font pixels. Zero if it has no shape.
func _letter_height(font: RID, size: int, index: int) -> Vector2:
	var shape := TextServerManager.get_primary_interface().font_get_glyph_contours(font, size, index)
	var span := Vector2.ZERO
	for point: Vector3 in shape.get("points", PackedVector3Array()):
		span = Vector2(minf(span.x, -point.y), maxf(span.y, -point.y))
	return span


## What a ray hits: "marked", "text" or "" for nothing, and where.
func hit_test(from: Vector3, direction: Vector3, margin: float) -> Dictionary:
	var plane := Plane(global_basis.z.normalized(), global_position)
	var point: Variant = plane.intersects_ray(from, direction)
	if point == null or broken:
		return { kind = "" }
	var local := to_local(point)
	var flat := Vector2(local.x, local.y)
	for area in marked_areas:
		if area.grow(margin).has_point(flat):
			return { kind = "marked", at = point }
	for area in text_areas:
		if area.has_point(flat):
			return { kind = "text", at = point }
	return { kind = "" }


func is_finished() -> bool:
	return age > (0.7 if broken else lifetime)


func advance(delta: float) -> void:
	if claimed and not broken:
		return
	age += delta
	_jolt = maxf(_jolt - delta * 4.0, 0.0)
	if broken:
		for i in _runs.size():
			_runs[i].position += _spin[i] * delta * 1.6
			_runs[i].rotate_z(_spin[i].x * delta * 2.0)
			_runs[i].scale = Vector3.ONE * (1.0 + age)
	else:
		position += velocity * delta
	_show_age()


func shatter() -> void:
	broken = true
	age = 0.0
	for run in _runs:
		_spin.append(Vector3(randf_range(-1, 1), randf_range(-0.6, 1), randf_range(0, 0.8)))


func jolt() -> void:
	_jolt = 1.0


func _add_run(text: String, area: Rect2, pixel_size: float, size: int, marked: bool, style: Dictionary) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = style.font
	label.font_size = size
	label.outline_size = 18
	label.pixel_size = pixel_size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.modulate = style.marked_color if marked else style.color
	label.outline_modulate = style.outline
	label.no_depth_test = true
	label.render_priority = 11
	label.outline_render_priority = 10
	label.position = Vector3(area.position.x, area.get_center().y, 0)
	add_child(label)
	_runs.append(label)


## Shows a hit area, for checking by eye.
func _add_outline(area: Rect2, color: Color) -> void:
	if not show_areas:
		return
	var grown := area.grow(shown_margin)
	_add_strip(grown.size, grown.get_center().y, color, grown.get_center().x, 12)


func _add_strip(size: Vector2, y: float, color: Color, x := 0.0, priority := 9) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	material.render_priority = priority
	material.albedo_color = color
	var strip := MeshInstance3D.new()
	strip.mesh = quad
	strip.material_override = material
	strip.position = Vector3(x, y, 0)
	add_child(strip)
	_strips.append(material)
	_strip_alphas.append(color.a)


func _show_age() -> void:
	var seen := clampf(1.0 - age / 0.7, 0.0, 1.0) if broken \
			else minf(clampf(age / FADE_IN, 0.0, 1.0), clampf((lifetime - age) / FADE_OUT, 0.0, 1.0))
	for run in _runs:
		run.modulate.a = seen
		run.outline_modulate.a = seen
	for i in _strips.size():
		_strips[i].albedo_color.a = seen * _strip_alphas[i]
	if not broken:
		scale = Vector3.ONE * (lerpf(1.25, 1.0, ease(clampf(age / FADE_IN, 0.0, 1.0), 0.4)) + _jolt * 0.08 * sin(_jolt * 30.0))
