extends Node3D
## One statement floating in the air. Its hit areas come from the laid-out text, letter by letter.

const Markup := preload("../stage/markup.gd")
const Motion := preload("motion.gd")
const TextStyle := preload("text_style.gd")

const FONT_SIZE := 64
const EM := 0.22  # metres
const WRAP_WIDTH := 860.0  # in font pixels
const MAX_HEIGHT := 1.45  # metres; taller text shrinks to fit the screen
const BREAK_TIME := 0.7
const OUTLINE := 12  # font pixels: about 3 px of ink round each letter on screen
const DROP := 0.013  # metres down and right: about 4 px on screen at the trial camera's distance

var max_width := INF
var wrap_width := WRAP_WIDTH
var max_height := MAX_HEIGHT
var target_scale := 1.0
var motion := {}
var home := Transform3D.IDENTITY  # where it is half way through its time
var lifetime := 5.0
var age := 0.0
## Set once a shot is certain to land, so the statement cannot expire or drift first.
var claimed := false
var broken := false
## The plain text of each target phrase.
var phrases := {}
## Letters, as { rect, target, word }. `target` is "" for plain words.
var areas: Array[Dictionary] = []

var _words: Array[Dictionary] = []  # { node, label, drop, middle, order, spin, target }
var _strips: Array[Dictionary] = []  # { material, alpha }
var _spent := {}  # targets that no longer react
var _jolt := 0.0


## `look` comes from TextStyle. `support` lists the targets to show in the colour for agreeing.
func build(source: String, look: Dictionary, styles: TextStyle, support: Array) -> void:
	var parsed := Markup.parse(source, styles.named())
	var text: String = parsed.text
	for span: Dictionary in parsed.spans:
		if span.has("target"):
			phrases[span.target] = text.substr(span.from, span.to - span.from)
	var pieces := _cut(text, parsed.spans, look, styles, support)
	var paragraph := TextParagraph.new()
	paragraph.width = wrap_width
	for piece in pieces:
		paragraph.add_string(text.substr(piece.from, piece.to - piece.from), piece.font, piece.size)
	var server := TextServerManager.get_primary_interface()
	var pixel := minf(EM * look.size / FONT_SIZE, max_height / maxf(paragraph.get_size().y, 1.0))
	pixel = minf(pixel, max_width / maxf(paragraph.get_size().x, 1.0))
	var strip := TextStyle.color(look.strip)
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
		if strip.a > 0.0:
			_add_strip(Rect2(-width / 2.0 - 20.0, y - height * 0.96, width + 40.0, height * 0.92), pixel, strip)
		y -= height
		for piece in pieces:
			var from := maxi(piece.from, span.x)
			var to := mini(piece.to, visible_end)
			if from >= to:
				continue
			var descent: float = piece.font.get_descent(piece.size)
			for stretch in server.shaped_text_get_selection(rid, from, to):
				var area := Rect2(stretch.x - width / 2.0, baseline - descent, stretch.y - stretch.x, piece.font.get_ascent(piece.size) + descent)
				piece.index = _words.size()
				_add_word(text.substr(from, to - from), area, pixel, piece)
		_add_letter_areas(rid, -width / 2.0, baseline, visible_end, pieces, pixel)
	_show_age()


## What a ray hits: { kind = "target", target, at }, { kind = "text", at } or { kind = "" }.
func hit_test(from: Vector3, direction: Vector3, margin := 0.0, plain_margin := 0.0) -> Dictionary:
	var point: Variant = Plane(global_basis.z.normalized(), global_position).intersects_ray(from, direction)
	if point == null or broken:
		return { kind = "" }
	var local := to_local(point)
	var flat := Vector2(local.x, local.y)
	var plain := false
	for area in areas:
		var marked: bool = area.target != "" and not _spent.has(area.target)
		if area.rect.grow(margin if marked else plain_margin).has_point(flat) and _has_arrived(area.word):
			if marked:
				return { kind = "target", target = area.target, at = point }
			plain = true
	return { kind = "text", at = point } if plain else { kind = "" }


func is_finished() -> bool:
	return age > (BREAK_TIME if broken else lifetime)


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


## Makes a target an ordinary phrase, once it has given what it had.
func spend(target: String, color: Color) -> void:
	_spent[target] = true
	for word in _words:
		if word.target == target:
			word.label.modulate = Color(color, word.label.modulate.a)


func _cut(text: String, spans: Array, look: Dictionary, styles: TextStyle, support: Array) -> Array[Dictionary]:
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
			var piece := { from = cuts[i], to = cuts[i + 1], order = order, target = "",
					font = styles.font(look.font), color = TextStyle.color(look.color), outline = TextStyle.color(look.outline),
					drop = TextStyle.color(look.get("drop", "none")) }
			var size := 1.0
			for span: Dictionary in spans:
				if piece.from < span.from or piece.from >= span.to:
					continue
				if span.has("target"):
					piece.target = span.target
					size *= target_scale
					piece.color = TextStyle.color(look.support_color if span.target in support else look.target_color)
					continue
				size *= span.style.get("size", 1.0)
				# A named style must not hide that a phrase is a target; only [color] itself can.
				if span.style.has("color") and (piece.target == "" or span.tag == "color"):
					piece.color = TextStyle.color(span.style.color)
				if span.style.has("font"):
					piece.font = styles.font(span.style.font)
			piece.size = roundi(FONT_SIZE * clampf(size, 0.25, 4.0))
			pieces.append(piece)
		order += 1
	return pieces


## One box per letter, as tall as that letter, joined up sideways. A space is as tall as a small letter.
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
			for piece in pieces:
				if at >= piece.from and at < piece.to:
					areas.append({ rect = Rect2(x * pixel, (baseline + span.x) * pixel, width * pixel, (span.y - span.x) * pixel),
							target = piece.target, word = piece.index })
		x += width


func _letter_height(font: RID, size: int, index: int) -> Vector2:
	var shape := TextServerManager.get_primary_interface().font_get_glyph_contours(font, size, index)
	var span := Vector2.ZERO
	for point: Vector3 in shape.get("points", PackedVector3Array()):
		span = Vector2(minf(span.x, -point.y), maxf(span.y, -point.y))
	return span


func _add_word(text: String, area: Rect2, pixel: float, piece: Dictionary) -> void:
	# Each word hangs from its own middle, so it can grow and spin in place.
	var node := Node3D.new()
	add_child(node)
	var label := Label3D.new()
	label.text = text
	label.font = piece.font
	label.font_size = piece.size
	label.outline_size = OUTLINE
	label.pixel_size = pixel
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.modulate = piece.color
	label.outline_modulate = piece.outline
	label.no_depth_test = true
	label.render_priority = 11
	label.outline_render_priority = 10
	label.position.x = -area.size.x / 2.0 * pixel
	# The same word again in ink, down and to the right, under every word of every statement.
	var drop: Label3D = null
	if piece.drop.a > 0.0:
		drop = label.duplicate()
		drop.modulate = piece.drop
		drop.outline_modulate = piece.drop
		drop.render_priority = 9
		drop.outline_render_priority = 8
		drop.position += Vector3(DROP, -DROP, 0)
		node.add_child(drop)
	node.add_child(label)
	_words.append({ node = node, label = label, drop = drop, middle = Vector3(area.get_center().x, area.get_center().y, 0) * pixel,
			order = piece.order, spin = Vector3.ZERO, target = piece.target })


func _add_strip(area: Rect2, pixel: float, color: Color) -> void:
	var quad := QuadMesh.new()
	quad.size = area.size * pixel
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	material.render_priority = 7
	material.albedo_color = color
	var strip := MeshInstance3D.new()
	strip.mesh = quad
	strip.material_override = material
	strip.position = Vector3(area.get_center().x, area.get_center().y, 0) * pixel
	add_child(strip)
	_strips.append({ material = material, alpha = color.a })


## A word that is still on its way in cannot be hit.
func _has_arrived(word: int) -> bool:
	return Motion.word_progress(motion, age, _words[word].order) > 0.5


func _show_age() -> void:
	var seen := clampf(1.0 - age / BREAK_TIME, 0.0, 1.0)
	if not broken:
		var pose := Motion.whole(motion, age, lifetime)
		seen = pose.seen
		# A size of exactly 0 cannot be turned back into a position, so stop just short of it.
		var size := maxf(pose.scale, 0.01) + _jolt * 0.08 * sin(_jolt * 30.0)
		transform = home * Transform3D(Basis(Vector3.BACK, pose.turn).scaled(Vector3.ONE * size), Vector3(pose.offset.x, pose.offset.y, 0))
	for word in _words:
		var word_seen := seen
		if not broken:
			var pose := Motion.word(motion, age, word.order)
			word_seen *= pose.seen
			word.node.transform = Transform3D(Basis(Vector3.BACK, pose.turn).scaled(Vector3.ONE * maxf(pose.scale, 0.01)),
					word.middle + Vector3(pose.offset.x, pose.offset.y, 0))
		word.label.modulate.a = word_seen
		word.label.outline_modulate.a = word_seen
		if word.drop != null:
			word.drop.modulate.a = word_seen
			word.drop.outline_modulate.a = word_seen
	for strip in _strips:
		strip.material.albedo_color.a = seen * strip.alpha
