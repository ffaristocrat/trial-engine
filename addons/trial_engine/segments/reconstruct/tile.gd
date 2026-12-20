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


func _preview() -> void:
	var active: bool = game.page == preview_page
	var border: Color = Look.accent if active else paper_tint()
	draw_rect(Rect2(Vector2.ZERO,size),border)
	var cells: Array = game._data.page[preview_page].panels
	var width := (size.x-8) / maxi(1,cells.size())
	for i in cells.size():
		var rect := Rect2(4+i*width,4,width-1,size.y-8)
		var image: Texture2D = game._art.get(cells[i].get("image",""))
		if cells[i].has("gap") and not game._drafts[preview_page].has(i):
			draw_rect(rect,Look.health.darkened(0.35))
		elif image or cells[i].has("gap"):
			if not image:
				image = game.piece_art(cells[i].gap)
			if image:
				game.picture(self,image,rect,true)
		else:
			draw_rect(rect,Look.panel_color)
	var badge := Rect2(0,size.y-25,37,25)
	draw_rect(badge,border)
	game.words(self,"%02d" % (preview_page+1),badge,16,game.ink)
	if game._solved.has(preview_page):
		draw_polyline(PackedVector2Array([size-Vector2(29,19),size-Vector2(19,10),size-Vector2(6,32)]),Look.accent,5,true)


func paper_tint() -> Color:
	return game.paper if is_hovered() or has_focus() else Look.dim


func _draw() -> void:
	if preview_page >= 0:
		_preview()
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
