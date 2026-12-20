extends Control
## The two strands in each panel run between its outer edges and its diagonal seams.
const Options := preload("../../ui/options.gd")
const BREAK_TIME := 0.56
const INK := Color("100e1b")
const STEEL := Color("47506d")
const RIM := Color("809aba")

var panels := []
var strands := []
var locked: Array[int] = []
var breaking: Array[int] = []
var elapsed := 0.0
var _ring := PackedVector2Array()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [1, -1]:
		for i in 11:
			_ring.append((Vector2(10, 0) + Vector2.from_angle(PI * (i / 10.0 - 0.5)) * 10) * side)
	_ring.append(_ring[0])
	set_process(false)


func reset() -> void:
	locked.clear()
	breaking.clear()
	set_process(false)
	queue_redraw()


# Keep the broken links in the frame they broke in as the panels spring back.
func frame(joint: Vector2, edges: Vector3) -> void:
	if locked.is_empty():
		return
	var a := Vector2(0, edges.x)
	var b := Vector2(0, edges.y)
	var c := Vector2(1, edges.z)
	panels = [
		[a, joint, b],
		[Vector2.ZERO, Vector2.RIGHT, c, joint, a],
		[b, joint, c, Vector2.ONE, Vector2.DOWN],
	]
	strands = [
		[a.lerp(b, 0.19), b.lerp(joint, 0.68), a.lerp(b, 0.81), a.lerp(joint, 0.68)],
		[a.lerp(joint, 0.62), Vector2(1, 0.03), Vector2(0.35, 0), c.lerp(joint, 0.06)],
		[b.lerp(joint, 0.62), Vector2(1, 0.97), Vector2(0.35, 1), c.lerp(joint, 0.06)],
	]
	queue_redraw()


func release() -> void:
	if not Options.now.calm:
		breaking.assign(locked)
		elapsed = 0
		set_process(true)
	locked.clear()
	queue_redraw()


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= BREAK_TIME:
		breaking.clear()
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if panels.is_empty():
		return
	for lane in locked + breaking:
		if lane in locked:
			draw_set_transform(Vector2.ZERO, 0, size)
			draw_colored_polygon(PackedVector2Array(panels[lane - 1]), Color(INK, 0.53))
		var ends: Array = strands[lane - 1]
		var t := elapsed / BREAK_TIME if lane in breaking else 0.0
		for i in [0, 2]:
			_strand(size * ends[i], size * ends[i + 1], t)
	draw_set_transform(Vector2.ZERO)


func _strand(a: Vector2, b: Vector2, t: float) -> void:
	var unit := size.y / 720.0
	var count := maxi(4, roundi(a.distance_to(b) / (64 * unit)) * 2)
	var angle := (b - a).angle()
	var alpha := 1.0 - smoothstep(0.45, 1.0, t)
	var stretch := a.distance_to(b) / count / 32.0
	# The edge-on links bridge the open rings. After impact the two halves
	# recoil outwards, then individual links tumble under gravity.
	for parity in 2:
		for i in range(parity, count, 2):
			var u := (i + 0.5) / count
			var side := signf(u - 0.5)
			var spin := sin(i * 7.3 + angle)
			var pos := a.lerp(b, u)
			pos += Vector2(side * (195 + 65 * spin) * t, (spin * 180 - 110) * t + 650 * t * t) * unit
			draw_set_transform(pos, angle + spin * t * 5, Vector2(stretch, unit * 0.78))
			if parity == 0:
				draw_polyline(_ring, Color(INK, alpha), 13, true)
				draw_polyline(_ring, Color(STEEL, alpha), 8, true)
				draw_polyline(_ring, Color(RIM, alpha), 2.5, true)
			else:
				for layer in [[INK, 15], [STEEL, 10], [RIM, 3]]:
					draw_line(Vector2(-21, 0), Vector2(21, 0), Color(layer[0], alpha), layer[1], true)
	if t <= 0.0 or t > 0.55:
		return
	draw_set_transform(a.lerp(b, 0.5), angle, Vector2.ONE * unit)
	var flash := 1.0 - t / 0.55
	draw_circle(Vector2.ZERO, 28 * flash, Color(Color.WHITE, flash))
	for i in 12:
		var dir := Vector2.from_angle(i * TAU / 12.0)
		var radius := (155 + 75 * cos(i * 21.0)) * t
		draw_line(dir * radius, dir * (radius + 38 * flash), Color(Color.GOLD, flash), 5 * flash, true)
