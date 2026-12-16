extends Node3D
## One statement floating in the air. Its hit areas come from the laid-out text, so nothing is placed by hand.

const Styles := preload("styles.gd")
const Markup := preload("markup.gd")
const Motion := preload("motion.gd")
const FONT_SIZE := 64
const WRAP_WIDTH := 860.0  # in font pixels
const MAX_HEIGHT := 1.45  # metres; taller text shrinks to fit the screen

var motion := {}
var home := Transform3D.IDENTITY  # where it is half way through its time
var lifetime := 5.0
var age := 0.0
## Set once a shot is certain to hit, so the statement cannot expire or drift before it lands.
var claimed := false
var broken := false
var marked_areas: Array[Rect2] = []  # in metres, on this node's own plane
var text_areas: Array[Rect2] = []

var _marked_words: Array[int] = []  # the word each area belongs to
var _text_words: Array[int] = []
var _words: Array[Dictionary] = []  # { node, label, middle, order, spin }
var _strips: Array[Dictionary] = []  # { material, alpha }
var _jolt := 0.0


## `look` holds font, size, color, marked_color, outline, strip, sizes, size_amount, show_areas and margin.
## `em` is the text size in metres. Calling it again restyles a statement that is already in the air.
func build(source: String, em: float, look: Dictionary) -> void:
	for child in get_children():
		child.free()
	for list: Array in [_words, _strips, marked_areas, text_areas, _marked_words, _text_words]:
		list.clear()
	var parsed := Markup.parse(source, Styles.TEXT_STYLES)
	for error: String in parsed.errors:
		push_warning("%s in: %s" % [error, source])
	var text: String = parsed.text
	var pieces := _cut(text, parsed.spans, look)
	var paragraph := TextParagraph.new()
	paragraph.width = WRAP_WIDTH
	for piece in pieces:
		paragraph.add_string(text.substr(piece.from, piece.to - piece.from), piece.font, piece.size)

	var server := TextServerManager.get_primary_interface()
	var pixel := minf(em * look.size / FONT_SIZE, MAX_HEIGHT / paragraph.get_size().y)
	var y := paragraph.get_size().y / 2.0
	for i in paragraph.get_line_count():
		var span := paragraph.get_line_range(i)
		var visible_end := span.x + text.substr(span.x, span.y - span.x).strip_edges(false, true).length()
		var rid := paragraph.get_line_rid(i)
		var width := 0.0
		for stretch in server.shaped_text_get_selection(rid, span.x, visible_end):
			width = maxf(width, stretch.y)
		var baseline := y - paragraph.get_line_ascent(i)
		var height := paragraph.get_line_ascent(i) + paragraph.get_line_descent(i)
		if look.strip.a > 0.0:
			_add_strip(self, Rect2(-width / 2.0 - 20.0, y - height * 0.96, width + 40.0, height * 0.92), pixel, look.strip, 9)
		y -= height
		for piece in pieces:
			var from := maxi(piece.from, span.x)
			var to := mini(piece.to, visible_end)
			if from >= to:
				continue
			var descent: float = piece.font.get_descent(piece.size)
			for stretch in server.shaped_text_get_selection(rid, from, to):
				var area := Rect2(stretch.x - width / 2.0, baseline - descent, stretch.y - stretch.x,
						piece.font.get_ascent(piece.size) + descent)
				piece.index = _words.size()
				_add_word(text.substr(from, to - from), area, pixel, piece)
		_add_letter_areas(rid, -width / 2.0, baseline, visible_end, pieces, pixel)
	if look.show_areas:
		for i in marked_areas.size():
			_add_strip(_words[_marked_words[i]].node, _around(marked_areas[i], _marked_words[i]).grow(look.margin), 1.0, Color(1.0, 0.2, 0.2, 0.45), 12)
		for i in text_areas.size():
			_add_strip(_words[_text_words[i]].node, _around(text_areas[i], _text_words[i]), 1.0, Color(0.3, 0.6, 1.0, 0.35), 12)
	_show_age()


## What a ray hits: "marked", "text" or "" for nothing, and where.
func hit_test(from: Vector3, direction: Vector3, margin: float) -> Dictionary:
	var plane := Plane(global_basis.z.normalized(), global_position)
	var point: Variant = plane.intersects_ray(from, direction)
	if point == null or broken:
		return { kind = "" }
	var local := to_local(point)
	var flat := Vector2(local.x, local.y)
	for i in marked_areas.size():
		if marked_areas[i].grow(margin).has_point(flat) and _has_arrived(_marked_words[i]):
			return { kind = "marked", at = point }
	for i in text_areas.size():
		if text_areas[i].has_point(flat) and _has_arrived(_text_words[i]):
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
		for word in _words:
			word.node.position += word.spin * delta * 1.6
			word.node.rotate_z(word.spin.x * delta * 2.0)
			word.node.scale = Vector3.ONE * (1.0 + age)
	_show_age()


func shatter() -> void:
	broken = true
	age = 0.0
	for word in _words:
		word.spin = Vector3(randf_range(-1, 1), randf_range(-0.6, 1), randf_range(0, 0.8))


func jolt() -> void:
	_jolt = 1.0


## One piece per word, cut again wherever a mark starts or ends, each with its own final look.
func _cut(text: String, spans: Array, look: Dictionary) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	var order := 0
	for found in RegEx.create_from_string("\\S+\\s*|\\s+").search_all(text):
		var cuts := [found.get_start(), found.get_end()]
		for span: Dictionary in spans:
			for cut: int in [span.from, span.to]:
				if cut > found.get_start() and cut < found.get_end() and cut not in cuts:
					cuts.append(cut)
		cuts.sort()
		for i in cuts.size() - 1:
			var piece := { from = cuts[i], to = cuts[i + 1], order = order, marked = false,
					font = look.font, color = look.color, outline = look.outline }
			var size := 1.0
			for span: Dictionary in spans:
				if piece.from < span.from or piece.from >= span.to:
					continue
				if span.has("target"):
					piece.marked = true
					piece.color = look.marked_color
					continue
				if span.style.has("size"):
					size *= span.style.size
				# A named style must not hide that a phrase is a target; only [color] itself can.
				if span.style.has("color") and (not piece.marked or span.tag == "color"):
					piece.color = Styles.color(span.style.color)
				if span.style.has("font"):
					piece.font = Styles.font_named(span.style.font)
			size *= Styles.word_scale(look.sizes, look.size_amount, found.get_string(),
					float(found.get_start()) / text.length(), piece.marked)
			piece.size = roundi(FONT_SIZE * clampf(size, 0.25, 4.0))
			pieces.append(piece)
		order += 1
	return pieces


## One box per letter, as tall as that letter, so the edge steps up and down along a word.
## Boxes join up sideways. A space is as tall as a small letter, so a phrase has no holes in it.
func _add_letter_areas(rid: RID, left: float, baseline: float, end: int, pieces: Array[Dictionary], pixel: float) -> void:
	var server := TextServerManager.get_primary_interface()
	var x := left
	for glyph in server.shaped_text_get_glyphs(rid):
		var width: float = glyph.advance * glyph.repeat
		var at: int = glyph.start
		if at < end and width > 0.0:
			var span := _letter_height(glyph.font_rid, glyph.font_size, glyph.index)
			if span == Vector2.ZERO:
				span.y = _letter_height(glyph.font_rid, glyph.font_size,
						server.font_get_glyph_index(glyph.font_rid, glyph.font_size, "x".unicode_at(0), 0)).y
			var area := Rect2(x * pixel, (baseline + span.x) * pixel, width * pixel, (span.y - span.x) * pixel)
			for piece in pieces:
				if at >= piece.from and at < piece.to:
					(marked_areas if piece.marked else text_areas).append(area)
					(_marked_words if piece.marked else _text_words).append(piece.index)
		x += width


## How far a letter reaches below and above the line it stands on, in font pixels. Zero if it has no shape.
func _letter_height(font: RID, size: int, index: int) -> Vector2:
	var shape := TextServerManager.get_primary_interface().font_get_glyph_contours(font, size, index)
	var span := Vector2.ZERO
	for point: Vector3 in shape.get("points", PackedVector3Array()):
		span = Vector2(minf(span.x, -point.y), maxf(span.y, -point.y))
	return span


func _add_word(text: String, area: Rect2, pixel: float, piece: Dictionary) -> void:
	# Each word hangs from its own middle, so it can grow and spin in place.
	var node := Node3D.new()
	var middle := Vector3(area.get_center().x, area.get_center().y, 0) * pixel
	add_child(node)
	var label := Label3D.new()
	label.text = text
	label.font = piece.font
	label.font_size = piece.size
	label.outline_size = 18
	label.pixel_size = pixel
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.modulate = piece.color
	label.outline_modulate = piece.outline
	label.no_depth_test = true
	label.render_priority = 11
	label.outline_render_priority = 10
	label.position.x = -area.size.x / 2.0 * pixel
	node.add_child(label)
	_words.append({ node = node, label = label, middle = middle, order = piece.order, spin = Vector3.ZERO })


func _around(area: Rect2, word: int) -> Rect2:
	var middle: Vector3 = _words[word].middle
	return Rect2(area.position - Vector2(middle.x, middle.y), area.size)


func _add_strip(to: Node3D, area: Rect2, pixel: float, color: Color, priority: int) -> void:
	var quad := QuadMesh.new()
	quad.size = area.size * pixel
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
	strip.position = Vector3(area.get_center().x, area.get_center().y, 0) * pixel
	to.add_child(strip)
	_strips.append({ material = material, alpha = color.a })


## A word that is still on its way in cannot be hit.
func _has_arrived(word: int) -> bool:
	return Motion.word_progress(motion, age, _words[word].order) > 0.5


func _show_age() -> void:
	if motion.is_empty():
		return
	var seen := clampf(1.0 - age / 0.7, 0.0, 1.0)
	if not broken:
		var pose := Motion.whole(motion, age, lifetime)
		seen = pose.seen
		# A size of exactly 0 cannot be turned back into a position, so stop just short of it.
		var size := maxf(pose.scale, 0.01) + _jolt * 0.08 * sin(_jolt * 30.0)
		transform = home * Transform3D(Basis(Vector3.BACK, pose.turn).scaled(Vector3.ONE * size),
				Vector3(pose.offset.x, pose.offset.y, 0))
	for word in _words:
		var word_seen := seen
		if not broken:
			var pose := Motion.word(motion, age, word.order)
			word_seen *= pose.seen
			word.node.transform = Transform3D(Basis(Vector3.BACK, pose.turn).scaled(Vector3.ONE * maxf(pose.scale, 0.01)),
					word.middle + Vector3(pose.offset.x, pose.offset.y, 0))
		word.label.modulate.a = word_seen
		word.label.outline_modulate.a = word_seen
	for strip in _strips:
		strip.material.albedo_color.a = seen * strip.alpha
