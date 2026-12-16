extends Node3D
## One statement floating in the air. Its hit areas come from the laid-out text, so nothing is placed by hand.

const FONT_SIZE := 64
const WRAP_WIDTH := 860.0  # in font pixels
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

var _runs: Array[Label3D] = []
var _spin: Array[Vector3] = []
var _jolt := 0.0


## `source` marks its target phrase with [a]...[/a]. `em` is the text size in metres.
func build(source: String, em: float) -> void:
	var start := source.find("[a]")
	var text := source.replace("[a]", "")
	var end := text.find("[/a]")
	text = text.replace("[/a]", "")
	var font := ThemeDB.fallback_font
	var scale_to_metres := em / FONT_SIZE

	var paragraph := TextParagraph.new()
	paragraph.width = WRAP_WIDTH
	paragraph.add_string(text, font, FONT_SIZE)
	var line_height := font.get_height(FONT_SIZE)
	var top := paragraph.get_line_count() * line_height / 2.0
	for i in paragraph.get_line_count():
		var span := paragraph.get_line_range(i)
		var content := text.substr(span.x, span.y - span.x).strip_edges(false, true)
		var line := TextLine.new()
		line.add_string(content, font, FONT_SIZE)
		var left := -line.get_line_width() / 2.0
		var middle := top - (i + 0.5) * line_height
		# Cut the line where the marked phrase starts and ends.
		var a := clampi(start - span.x, 0, content.length())
		var b := clampi(end - span.x, 0, content.length())
		for piece: Array in [[0, a, false], [a, b, true], [b, content.length(), false]]:
			if piece[0] >= piece[1]:
				continue
			for stretch in TextServerManager.get_primary_interface().shaped_text_get_selection(line.get_rid(), piece[0], piece[1]):
				var area := Rect2(left + stretch.x, middle - line_height / 2.0, stretch.y - stretch.x, line_height)
				area = Rect2(area.position * scale_to_metres, area.size * scale_to_metres)
				(marked_areas if piece[2] else text_areas).append(area)
				_add_run(content.substr(piece[0], piece[1] - piece[0]), area, scale_to_metres, piece[2])
	_show_age()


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


func _add_run(text: String, area: Rect2, pixel_size: float, marked: bool) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = ThemeDB.fallback_font
	label.font_size = FONT_SIZE
	label.outline_size = 18
	label.pixel_size = pixel_size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.modulate = Color(1.0, 0.75, 0.15) if marked else Color.WHITE
	label.no_depth_test = true
	label.render_priority = 11
	label.outline_render_priority = 10
	label.position = Vector3(area.position.x, area.get_center().y, 0)
	add_child(label)
	_runs.append(label)


func _show_age() -> void:
	var seen := clampf(1.0 - age / 0.7, 0.0, 1.0) if broken \
			else minf(clampf(age / FADE_IN, 0.0, 1.0), clampf((lifetime - age) / FADE_OUT, 0.0, 1.0))
	for run in _runs:
		run.modulate.a = seen
		run.outline_modulate.a = seen
	if not broken:
		scale = Vector3.ONE * (lerpf(1.25, 1.0, ease(clampf(age / FADE_IN, 0.0, 1.0), 0.4)) + _jolt * 0.08 * sin(_jolt * 30.0))
