extends Button
## A stock card or a panel. Buttons keep keyboard focus and click-to-place alongside drag.
const Look := preload("../../ui/look.gd")
var game: Control
var piece := ""
var slot := -1
var selected := false
var used := false
var targeted := false
var panel := false
var art: Texture2D
var caption := ""
var number := 0
var tint := Color.WHITE
var rejected := false
var preview_page := -1
## On a laid-out page: the panel's outline inside this control, the panel itself, and whether it lies on top.
var shape := PackedVector2Array()
var item := {}
var keyline := false


func _ready() -> void:
	flat = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not disabled else Control.CURSOR_ARROW
	for state in ["normal", "pressed", "disabled", "hover", "focus", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for signal_from in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		signal_from.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not disabled and piece != "":
		game.begin_drag(piece, get_global_transform() * event.position)


func _has_point(point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point,shape) if not shape.is_empty() else Rect2(Vector2.ZERO,size).has_point(point)


## Whether a point of the screen is on this panel.
func holds(point: Vector2) -> bool:
	return _has_point(get_global_transform().affine_inverse() * point)


func _preview() -> void:
	var active: bool = game.page == preview_page
	var border: Color = Look.accent if active else paper_tint()
	draw_rect(Rect2(Vector2.ZERO,size),border)
	var cells: Array = game._data.page[preview_page].panels
	var inside := Rect2(4,4,size.x-8,size.y-8)
	draw_rect(inside,Color.BLACK)
	# The page in small: every panel where it is on the page.
	var onto := Transform2D(0,inside.size / game._panels.size,0,inside.position)
	for i in cells.size():
		var outline: PackedVector2Array = onto * game._shapes[preview_page][i]
		var image: Texture2D = game._art.get(cells[i].get("image",""))
		if cells[i].has("gap") and not game._drafts[preview_page].has(i):
			draw_colored_polygon(outline,Look.health.darkened(0.35))
			continue
		if not image and cells[i].has("gap"):
			image = game.piece_art(cells[i].gap)
		if image:
			game.picture(self,image,game.bounds(outline),true)
		else:
			draw_colored_polygon(outline,Look.dim.darkened(0.5))
	var badge := Rect2(0,size.y-25,37,25)
	draw_rect(badge,border)
	game.words(self,"%02d" % (preview_page+1),badge,16,game.ink)
	if game._solved.has(preview_page):
		draw_polyline(PackedVector2Array([size-Vector2(29,19),size-Vector2(19,10),size-Vector2(6,32)]),Look.accent,5,true)


func paper_tint() -> Color:
	return game.paper if is_hovered() or has_focus() else Look.dim


## A panel of a laid-out page: its picture cut to its shape, or the gap where one goes.
func _draw_shaped() -> void:
	var hot: bool = not disabled and (is_hovered() or (has_focus() and not game.mouse_mode))
	var edge := shape.duplicate()
	edge.append(shape[0])
	if slot < 0:
		game.draw_panel(self,shape,art,item,1.0)
		if keyline:
			draw_polyline(edge,game.paper,3,true)
		return
	draw_colored_polygon(shape,Look.health.darkened(0.62))
	var box: Rect2 = game.bounds(shape)
	var radius := minf(minf(box.size.x,box.size.y)*0.3,70)
	game.words(self,"?",Rect2(box.get_center()-Vector2.ONE*radius,Vector2.ONE*radius*2),int(radius*1.28),game.paper)
	if rejected:
		draw_polyline(edge,Look.health,5,true)
	elif targeted:
		draw_polyline(edge,Look.focus,9,true)
	elif hot:
		draw_polyline(edge,Look.accent,5,true)
	else:
		draw_polyline(edge,Look.accent if game.held != "" else Color(game.paper,0.7),3 if game.held != "" else 2,true)


func _draw() -> void:
	if preview_page >= 0:
		_preview()
		return
	if panel and not shape.is_empty():
		_draw_shaped()
		return
	var hot: bool = not disabled and (is_hovered() or (has_focus() and not game.mouse_mode))
	var edge: Color = Look.accent if selected or hot else game.paper
	if rejected:
		edge = Look.health
	var box := Rect2(Vector2.ZERO, size)
	draw_rect(Rect2(Vector2(5,6), size), Color(0,0,0,0.52))
	draw_rect(box, game.ink)
	draw_rect(box.grow(-3), edge, false, 4 if hot or selected else 2)
	var inside := box.grow(-7)
	if not panel:
		if art:
			game.picture(self,art,inside,true)
		else:
			game.words(self,caption,inside,20,game.paper)
		if used:
			draw_rect(inside,Color(game.ink,0.67))
			var center := box.get_center()
			draw_polyline(PackedVector2Array([center+Vector2(-21,0),center+Vector2(-5,14),center+Vector2(24,-17)]),Look.focus,8,true)
		if hot or selected:
			draw_rect(box.grow(-4),Look.accent,false,7)
		return
	draw_rect(inside, tint)
	if art:
		var image_area := inside
		if caption != "":
			image_area.size.y -= minf(size.y*0.42, 76)
		game.picture(self, art, image_area, true)
	elif slot >= 0:
		var middle := size / 2 - Vector2(0,16)
		var radius := minf(size.y*0.31,78)
		if Look.graphics:
			for i in 32:
				var ray := Vector2.from_angle(i*TAU/32)
				draw_line(middle + ray*radius*0.51, middle + ray*radius*(1.0 if i%2 else 0.8), Color(game.paper,0.22), 3,true)
		game.words(self, "?", Rect2(middle-Vector2.ONE*radius,Vector2.ONE*radius*2), int(radius*1.28), game.paper)
	if slot >= 0 and game.held != "" and not hot:
		draw_rect(box.grow(-4),Look.accent,false,3)
	var badge := Rect2(8,8,54,32)
	draw_rect(badge,edge)
	game.words(self,"%02d" % number,badge,20,game.ink)
	if caption != "":
		var height := minf(size.y*0.42, 76 if art else 54)
		var strip := Rect2(inside.position.x,inside.end.y-height,inside.size.x,height)
		draw_rect(strip,Color(game.ink,0.93))
		game.words(self,caption,strip.grow(-5),20,game.paper)
	if targeted:
		draw_rect(box.grow(-5),Look.focus,false,10)
	elif hot and slot >= 0:
		draw_rect(box.grow(-3),Look.accent,false,6)
