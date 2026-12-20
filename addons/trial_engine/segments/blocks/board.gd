extends Control
## The blocks, over the picture they hide.

const Look := preload("../../ui/look.gd")

const COLORS := [Color("ee779d"), Color("f6cc65"), Color("dce5f5"), Color("16bcfa"), Color("a666ff")]
const GOLD := Color("ffdf53")
const INK := Color("110e2d")

# Texture positions and hit masks use cell units so resizing cannot change the answer.
var objects: Array[Texture2D] = []
var footprints: Array[Array] = []
var placements: Array[Rect2] = []
var areas: Array[Rect2i] = []
var solved := false

var bursts: Array[Dictionary] = []
var columns := 22
var rows := 11
var cells: Array = []  # kind of each block, row by row, or -1 where it is gone
var picture: Texture2D
var marked := Vector2i(-1, -1)
var group: Array = []  # the blocks that would go


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func cell_size() -> float:
	return minf(size.x / columns, size.y / rows)


func corner() -> Vector2:
	return (size - Vector2(columns, rows) * cell_size()) / 2.0


func cell_at(point: Vector2) -> Vector2i:
	var at := Vector2i(((point - global_position - corner()) / cell_size()).floor())
	return at if at.x >= 0 and at.y >= 0 and at.x < columns and at.y < rows else Vector2i(-1, -1)


func burst(removed: Array) -> void:
	if not Look.graphics or Look.Options.now.calm or Look.response == 0:
		return
	var effect := { cells = removed.duplicate(), t = 0.0 }
	bursts.append(effect)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		effect.t = t
		queue_redraw(), 0.0, 1.0, Look.response * 1.6)
	tween.tween_callback(func() -> void: bursts.erase(effect))


# Index zero is the evidence. Shuffle positions, never the answer index.
func bury(pictures: Array) -> void:
	objects.assign(pictures)
	# Spread evidence across the width, stagger its depth and leave gaps.
	var across := mini(objects.size(), columns / 2)
	var down := ceili(float(objects.size()) / across)
	var width := maxi(2, mini(columns / across, floori(rows * 0.74)))
	var height := maxi(2, mini(rows / down, width))
	areas.clear()
	for i in objects.size():
		var x := floori((i % across + 0.5) * columns / across - width * 0.5)
		var y := (i / across) * (rows / down) + randi_range(0, rows / down - height)
		areas.append(Rect2i(x, y, width, height))
	areas.shuffle()
	placements.clear()
	footprints.clear()
	for i in objects.size():
		var art := objects[i]
		var mask := BitMap.new()
		if art:
			var image := art.get_image()
			if image and (not image.is_compressed() or image.decompress() == OK):
				# Ignore near-invisible fringe pixels around antialiased edges.
				mask.create_from_image_alpha(image, 0.10)
		if mask.get_size() == Vector2i.ZERO or mask.get_true_bit_count() == 0:
			# A playable placeholder for missing or fully transparent artwork.
			var disc := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
			for y in 64:
				for x in 64:
					if Vector2(x, y).distance_to(Vector2(31.5, 31.5)) <= 30:
						disc.set_pixel(x, y, GOLD)
			art = ImageTexture.create_from_image(disc)
			objects[i] = art
			mask.create_from_image_alpha(disc)
		var placement := _fit(art, Rect2(areas[i]))
		placements.append(placement)
		var tiles: Array[Vector2i] = []
		for y in range(areas[i].position.y, areas[i].end.y):
			for x in range(areas[i].position.x, areas[i].end.x):
				if _touches(mask, placement, Vector2i(x, y)):
					tiles.append(Vector2i(x, y))
		footprints.append(tiles)


func _fit(art: Texture2D, box: Rect2) -> Rect2:
	var dims := art.get_size()
	var span := dims * minf(box.size.x / dims.x, box.size.y / dims.y)
	return Rect2(box.get_center() - span / 2, span)


# Scan the intersecting source pixels once, including thin parts between tile centers.
func _touches(mask: BitMap, placement: Rect2, tile: Vector2i) -> bool:
	var overlap := placement.intersection(Rect2(Vector2(tile), Vector2.ONE))
	if not overlap.has_area():
		return false
	var ratio := Vector2(mask.get_size()) / placement.size
	var first := Vector2i(((overlap.position - placement.position) * ratio).floor()).max(Vector2i.ZERO)
	var limit := Vector2i(((overlap.end - placement.position) * ratio).ceil()).min(mask.get_size())
	for y in range(first.y, limit.y):
		for x in range(first.x, limit.x):
			if mask.get_bit(x, y):
				return true
	return false


func object_at(at: Vector2i) -> int:
	for i in footprints.size():
		if at in footprints[i]:
			return i
	return -1


func exposed(index: int) -> bool:
	for tile: Vector2i in footprints[index]:
		if tile.x >= columns or tile.y >= rows or cells[tile.y * columns + tile.x] >= 0:
			return false
	return not footprints[index].is_empty()


func _evidence(index: int, rect: Rect2) -> void:
	var art := objects[index]
	var active := solved or (exposed(index) and marked in footprints[index])
	if Look.graphics:
		draw_texture_rect(art, Rect2(rect.position + Vector2(3, 5), rect.size), false, Color(INK, 0.64))
	draw_texture_rect(art, rect, false, Color.WHITE if active else Color(0.92, 0.95, 1.0))


func _draw() -> void:
	var each := cell_size()
	var from := corner()
	var whole := Rect2(from, Vector2(columns, rows) * each)
	draw_rect(Rect2(Vector2(-global_position.x, -6), Vector2(get_viewport_rect().size.x, size.y + 12)), Color("091526"))
	draw_rect(whole.grow(6), Color("17354b"))
	for i in range(2 * columns + 1):
		var x := from.x + each * 0.5 * i
		draw_line(Vector2(x, from.y), Vector2(x, whole.end.y), Color("305671"), 1)
	for i in range(2 * rows + 1):
		var y := from.y + each * 0.5 * i
		draw_line(Vector2(from.x, y), Vector2(whole.end.x, y), Color("305671"), 1)
	draw_rect(whole.grow(5), Color("4bdcfc"), false, 2)
	if solved:
		_evidence(0, _fit(objects[0], whole.grow(-14)))
		return
	for i in areas.size():
		_evidence(i, Rect2(from + placements[i].position * each, placements[i].size * each))
	for i in cells.size():
		if cells[i] < 0:
			continue
		var at := Vector2i(i % columns, i / columns)
		var box := Rect2(from + Vector2(at) * each, Vector2.ONE * each)
		var color: Color = COLORS[cells[i]]
		var hot := at in group
		draw_rect(box, INK)
		var face := box.grow(-each * 0.026)
		draw_rect(face, color.darkened(0.55))
		face.size.y -= each * 0.085
		draw_rect(face, color.lightened(0.42) if hot else color)
		if Look.graphics:
			var p := face.position
			var q := face.end
			draw_colored_polygon([p, Vector2(q.x, p.y), Vector2(p.x, q.y)], Color(1,1,1,0.21))
			draw_line(p, Vector2(q.x,p.y), Color(1,1,1,0.7), each * 0.045)
			draw_line(Vector2(p.x,q.y), q, Color(0,0,0,0.2), each * 0.045)
		var center := face.get_center()
		var bevel := each * 0.30
		var diamond := PackedVector2Array([center + Vector2.UP * bevel, center + Vector2.RIGHT * bevel, center + Vector2.DOWN * bevel, center + Vector2.LEFT * bevel])
		draw_colored_polygon(diamond, color.darkened(0.79))
		_draw_sign(cells[i], face.get_center(), each * 0.13)
		if hot:
			for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				if at + step in group:
					continue
				var side := Vector2(step) * (each / 2 - 2)
				var edge := box.get_center() + side
				var along := side.orthogonal()
				draw_line(edge - along, edge + along, INK, 6)
				draw_line(edge - along, edge + along, GOLD, 3)
	for effect in bursts:
		var t: float = effect.t
		for cell in effect.cells:
			var center := from + (Vector2(cell)+Vector2.ONE*0.5)*each
			for i in 8:
				var ray := Vector2.from_angle(i*TAU/8)*each
				draw_line(center+ray*t*0.78, center+ray*(t*0.78+0.22), Color(GOLD,1-t), 5, true)
	if marked.x >= 0:
		var target := object_at(marked)
		var ready := target >= 0 and exposed(target)
		var point := from + (Vector2(marked) + Vector2.ONE * 0.5) * each
		if ready:
			point = from + placements[target].get_center() * each
		var radius := each * 0.62
		draw_circle(point, radius, Color(INK, 0.75), false, 7, true)
		draw_circle(point, radius, GOLD, false, 3, true)
		draw_circle(point, radius * 1.15, Color(GOLD, 0.72), false, 1.5, true)
		for i in 4:
			var ray := Vector2.from_angle(i * PI / 2)
			draw_line(point + ray * radius * 0.7, point + ray * radius * 1.3, Color.WHITE, 3, true)
		if ready:
			draw_circle(point, radius * 0.56, INK)
			draw_polyline([point + Vector2(-9,0), point + Vector2(-2,7), point + Vector2(10,-7)], GOLD, 3, true)


## Each kind has a sign as well as a colour.
func _draw_sign(kind: int, at: Vector2, half: float) -> void:
	var color := Color(1, 1, 1, 0.85)
	match kind:
		0:
			draw_arc(at, half, 0, TAU, 24, color, 4.0, true)
		1:
			draw_rect(Rect2(at - Vector2.ONE * half * 0.85, Vector2.ONE * half * 1.7), color, false, 4.0)
		2:
			draw_colored_polygon([at + Vector2(0, -half), at + Vector2(half, half * 0.8), at + Vector2(-half, half * 0.8)], color)
		3:
			draw_line(at - Vector2(half, 0), at + Vector2(half, 0), color, 5.0, true)
			draw_line(at - Vector2(0, half), at + Vector2(0, half), color, 5.0, true)
		_:
			draw_colored_polygon([at + Vector2(0, -half), at + Vector2(half, 0), at + Vector2(0, half), at + Vector2(-half, 0)], color)
