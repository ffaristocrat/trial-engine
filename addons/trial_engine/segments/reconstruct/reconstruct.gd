extends "../../trial/trial_segment.gd"
## Correct panels lock as soon as they land. The final sequence always tells the story in order.
const Tile := preload("tile.gd")
const Layouts := preload("layouts.gd")
const DESIGN := Vector2(1280,720)
const ink := Color("10121e")
const paper := Color("fff3cf")
var page := 0
var held := ""
var placed := {}
var _data := {}
var _drafts := []
var _solved := {}
var _telling := false
var _skip := false
var _book := Control.new()
var _panels := Control.new()
var _tray := GridContainer.new()
var _stock := ScrollContainer.new()
var _tabs := HBoxContainer.new()
var _piece_images := {}
var _remaining := {}
var _turn := 0.0
var _total := 0
var _filled := 0
var _art := {}
var _rejected := -1
var _story_index := 0
# Camera bounds in the continuous strip of completed pages.
var _view := Rect2()
const STAGE := Rect2(0,0,1280,574)
const PAGE_GUTTER := 42.0
## A laid-out page: its live area is this much wider than tall, and its gutters this much of its width.
const LIVE := 1764.0 / 990.0
const GUTTER := 20.0 / 1764.0
## Every page's panels as polygons in the page's own space, in reading order.
var _shapes := []
## The retelling, a line at a time: { page, who, text, first, last } with panels first to last-1 lit.
var _story := []
var _line := {}
var _act := ""
var mouse_mode := true
var _drag_piece := ""
var _drag_from := Vector2.ZERO
var _ghost := Control.new()
var _message := ""
var _message_time := 0.0


func wants_court() -> bool:
	return false


func start() -> void:
	_data = ctx.find("reconstruct", config.reconstruct)
	_panels.size = Vector2(865,454)
	for spread: Dictionary in _data.page:
		_drafts.append({})
		_shapes.append(_page_shapes(spread))
		var fixed := true
		for panel: Dictionary in spread.panels:
			_load_art(panel)
			if panel.has("gap"):
				fixed = false
				_total += 1
				_remaining[panel.gap] = _remaining.get(panel.gap,0) + 1
				if _art.has(panel.get("image","")):
					_piece_images[panel.gap] = _art[panel.image]
		if fixed:
			_solved[_drafts.size()-1] = true
	for id: String in _data.piece:
		if not _piece_images.has(id):
			var item: Dictionary = _data.piece[id]
			_load_art(item)
			_piece_images[id] = _art.get(item.get("image",""))
	while page+1 < _drafts.size() and _solved.has(page):
		page += 1
	placed = _drafts[page]
	time_left = ctx.setting("time_limit")
	if time_left <= 0:
		time_left = -1
	add_child(_book)
	_book.size = DESIGN
	_book.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_book.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	_book.add_child(_tabs)
	_tabs.position = Vector2(525,15)
	_tabs.add_theme_constant_override("separation",8)
	_book.add_child(_panels)
	_panels.position = Vector2(380,133)
	_book.add_child(_stock)
	_stock.position = Vector2(22,171)
	_stock.size = Vector2(329,425)
	_stock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_stock.follow_focus = true
	_stock.add_child(_tray)
	_tray.columns = 2
	_tray.add_theme_constant_override("h_separation",9)
	_tray.add_theme_constant_override("v_separation",9)
	_tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_book.add_child(_ghost)
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.size = Vector2(206,140)
	_ghost.hide()
	_ghost.draw.connect(_draw_drag)
	move_child(gauges,-1)
	_show_page()


func _fit() -> void:
	_book.scale = Vector2.ONE * minf(size.x / DESIGN.x, size.y / DESIGN.y)
	_book.position = (size - DESIGN * _book.scale) / 2
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),ink)


func _load_art(item: Dictionary) -> void:
	var file: String = item.get("image","")
	if file != "" and not _art.has(file):
		var path: String = ctx.content.asset(file)
		if path != "":
			_art[file] = load(path)


func piece_art(piece: String) -> Texture2D:
	return _piece_images.get(piece)


func piece_name(piece: String) -> String:
	return Markup.parse(_data.piece[piece].name).text


func hint() -> String:
	return _data.get("hint","")


func panels() -> Array:
	return _data.page[page].panels


func gaps() -> Array:
	return range(panels().size()).filter(func(i: int) -> bool: return panels()[i].has("gap"))


func pick_up(piece: String) -> void:
	if _telling or _over or _solved.has(page) or _remaining.get(piece,1) == 0:
		return
	held = "" if held == piece else piece
	sounds.effect("pick")
	_show_page()


func put(index: int) -> void:
	if _over or _telling or held == "" or placed.has(index) or index not in gaps():
		return
	var piece := held
	held = ""
	_rejected = -1
	if piece != panels()[index].gap:
		_rejected = index
		_show_page()
		mistake(ctx.content.term("wrong_piece"))
	else:
		placed[index] = piece
		_remaining[piece] -= 1
		_filled += 1
		if placed.size() == gaps().size():
			_solved[page] = true
			_turn = 0.65
		sounds.effect("win" if _turn > 0 else "pick")
		_show_page()
	_pop(_panels.get_child(index))


func browse(index: int) -> void:
	if _telling or _over or _turn > 0 or index == page or index < 0 or index >= _drafts.size():
		return
	page = index
	placed = _drafts[page]
	held = ""
	_rejected = -1
	sounds.effect("pick")
	_show_page()
	_pop(_panels)


func _advance_page() -> void:
	for step in _drafts.size():
		var next := (page + step + 1) % _drafts.size()
		if not _solved.has(next):
			browse(next)
			return
	_tell()


## What is said in the retelling, in order. A page with `told` lines is presented by whoever says them, a
## few panels to a line. A page without is read out a caption at a time.
func _lines() -> Array:
	var story := []
	for i in _data.page.size():
		var spread: Dictionary = _data.page[i]
		var count: int = spread.panels.size()
		if not spread.has("told"):
			for j in count:
				story.append({ page = i, who = "", text = spread.panels[j].get("text",""), first = j, last = j+1, read = false })
			continue
		var reached := 0
		var mine := 0
		for said: Dictionary in spread.told:
			if not ctx.is_open(said):
				continue
			var upto := clampi(int(said.get("upto",count)),0,count)
			# A second line over the same panels stays on them.
			var first: int = reached if upto > reached or mine == 0 else story[-1].first
			reached = maxi(reached,upto)
			story.append({ page = i, who = said.get("who",""), text = said.text, first = first, last = reached, read = true })
			mine += 1
		if mine == 0:
			story.append({ page = i, who = "", text = "", first = 0, last = count, read = false })
		else:
			story[-1].last = count
	return story


func _hold(line: Dictionary) -> float:
	var each := maxf(0.1,ctx.setting("panel_time"))
	return maxf(each,1.5 + 0.05 * Markup.parse(line.text).text.length()) if line.read else each


func _tell() -> void:
	if _can_transition():
		await _transition(true)
	_telling = true
	_book.clip_contents = true
	_view = _wide(0)
	_notice_for = 0
	for node in [_stock,_tabs,_panels,gauges]:
		node.hide()
	_story = _lines()
	for line: Dictionary in _story:
		var turned: bool = _story_index == 0 or line.page != page
		_line = line
		page = line.page
		_story_index += 1
		_act = _data.page[page].get("act",_act)
		_skip = false
		var duration := _hold(line)
		var origin := _view
		var left := duration
		while left > 0 and not _skip:
			_view = _camera(origin,1 - left / duration,duration,turned)
			_book.queue_redraw()
			await get_tree().process_frame
			if can_process():
				left -= get_process_delta_time()
	finish("done",0.4)


func notice(text: String) -> void:
	_message = text
	_message_time = 3.0
	_book.queue_redraw()


func tick(delta: float) -> void:
	if _message_time > 0:
		_message_time -= delta
		if _message_time <= 0:
			_book.queue_redraw()
	if _turn > 0:
		_turn = maxf(0,_turn-delta)
		if _turn == 0:
			_advance_page()
	elif not _telling and time_left >= 0:
		run_clock(delta)


func begin_drag(piece: String, at: Vector2) -> void:
	_drag_piece = piece
	_drag_from = at


func _draw_drag() -> void:
	if _drag_piece == "":
		return
	_ghost.draw_rect(Rect2(Vector2.ZERO,_ghost.size),Look.accent)
	var image := piece_art(_drag_piece)
	if image:
		picture(_ghost,image,Rect2(Vector2.ZERO,_ghost.size).grow(-5),true)
	else:
		words(_ghost,piece_name(_drag_piece),Rect2(Vector2.ZERO,_ghost.size),18,ink)


func _target_at(point: Vector2) -> int:
	for index: int in gaps():
		if not placed.has(index) and _panels.get_child(index).holds(point):
			return index
	return -1


func _end_drag() -> void:
	if _ghost.visible:
		for card in _panels.get_children():
			card.targeted = false
			card.queue_redraw()
	_drag_piece = ""
	_ghost.hide()


func _input(event: InputEvent) -> void:
	if _over:
		return
	if event is InputEventMouse:
		mouse_mode = true
	elif event is InputEventKey or event is InputEventJoypadButton:
		mouse_mode = false
	if _drag_piece != "" and event is InputEventMouse:
		var moved: bool = event.position.distance_to(_drag_from) > 8 * _book.scale.x
		if event is InputEventMouseMotion and moved:
			_ghost.position = _book.get_global_transform().affine_inverse() * event.position - Vector2(103,114)
			var target := _target_at(event.position)
			for card in _panels.get_children():
				card.targeted = target >= 0 and card.slot == target
				card.queue_redraw()
			_ghost.show()
			_ghost.queue_redraw()
		if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var piece := _drag_piece
			_end_drag()
			if moved:
				var index := _target_at(event.position)
				if index >= 0:
					held = piece
					put(index)
					get_viewport().set_input_as_handled()
					return
	if _telling:
		if Look.is_advance(event):
			get_viewport().set_input_as_handled()
			_skip = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if held != "":
			pick_up(held)
	elif event.is_action_pressed("trial_next") or event.is_action_pressed("trial_previous"):
		if event is InputEventMouseButton and _stock.get_global_rect().has_point(event.position):
			return
		browse(page + (1 if event.is_action_pressed("trial_next") else -1))
		get_viewport().set_input_as_handled()


func _pop(node: Control) -> void:
	if not Look.graphics or Options.now.calm or Look.response <= 0:
		return
	node.pivot_offset = node.size / 2
	node.scale = Vector2.ONE * 0.95
	node.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(node,"scale",Vector2.ONE,Look.response)


func _show_page() -> void:
	_end_drag()
	_message_time = 0
	for list in [_panels,_tray,_tabs]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
	var first := clampi(page-3,0,maxi(0,_drafts.size()-7))
	for i in range(first,mini(first+7,_drafts.size())):
		var tab := Tile.new()
		tab.game = self
		tab.preview_page = i
		tab.custom_minimum_size = Vector2(minf(113,460.0/mini(7,_drafts.size())-8),58)
		tab.pressed.connect(browse.bind(i))
		_tabs.add_child(tab)
	var solved := _solved.has(page)
	var drawn := laid_out(page)
	for i in panels().size():
		var panel: Dictionary = panels()[i]
		var card := Tile.new()
		card.game = self
		card.panel = true
		card.number = i+1
		card.tint = Look.panel_color
		card.item = panel
		card.disabled = placed.has(i) or not panel.has("gap")
		if card.disabled:
			card.art = _art.get(panel.get("image",""))
			card.caption = Markup.parse(panel.get("text","")).text
			if not card.art and panel.has("gap"):
				card.art = piece_art(panel.gap)
		else:
			card.slot = i
			card.rejected = i == _rejected
			card.tint = Look.health.darkened(0.42)
			card.caption = "" if drawn else Markup.parse(panel.get("hint","")).text
			card.pressed.connect(put.bind(i))
			# A drawn page keeps its panels clear of words: the hint is shown under the page.
			for change in [card.mouse_entered,card.mouse_exited,card.focus_entered,card.focus_exited]:
				change.connect(_book.queue_redraw)
		var rect := bounds(_shapes[page][i])
		card.position = rect.position
		card.size = rect.size
		if drawn:
			card.shape = Transform2D(0,-rect.position) * _shapes[page][i]
			card.keyline = i > 0 and _data.page[page].get("layout","") in Layouts.INSETS
		_panels.add_child(card)
	for piece: String in _data.piece:
		var tile := Tile.new()
		tile.game = self
		tile.piece = piece
		tile.set_meta("piece",piece)
		tile.caption = piece_name(piece)
		tile.art = piece_art(piece)
		tile.selected = held == piece
		tile.tooltip_text = tile.caption
		tile.used = _remaining.get(piece,1) == 0
		tile.disabled = solved or tile.used
		tile.custom_minimum_size = Vector2(0,111)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.pressed.connect(pick_up.bind(piece))
		_tray.add_child(tile)
	if solved:
		Look.focus_first(_tabs)
	elif held != "":
		Look.focus_first(_panels)
	else:
		Look.focus_first(_tray)
	_book.queue_redraw()


func _layout(i: int, count: int) -> Rect2:
	if count == 3:
		return [Rect2(0,0,339,221),Rect2(0,233,339,221),Rect2(351,0,514,454)][i]
	var cols := 2 if count == 4 else mini(count,ceili(sqrt(count * 1.5)))
	var rows := ceili(float(count)/cols)
	var step := (_panels.size + Vector2(12,12)) / Vector2(cols,rows)
	return Rect2(Vector2(i%cols,i/cols)*step,step-Vector2(12,12))


## True for a page with a layout: black, wordless, its panels cut to their shapes.
func laid_out(index: int) -> bool:
	var spread: Dictionary = _data.page[index]
	return Layouts.outlines(spread,right_to_left()).size() >= spread.panels.size() and not spread.panels.is_empty()


## True for a comic read like manga: each page from its top right panel, and the pages from right to left.
func right_to_left() -> bool:
	return _data.get("reading","ltr") == "rtl"


func _page_shapes(spread: Dictionary) -> Array:
	var count: int = spread.panels.size()
	var outlines := Layouts.outlines(spread,right_to_left())
	var shapes := []
	if outlines.size() < count or count == 0:  # no layout: an even grid
		for i in count:
			var cell := _layout(i,count)
			shapes.append(PackedVector2Array([cell.position,Vector2(cell.end.x,cell.position.y),cell.end,Vector2(cell.position.x,cell.end.y)]))
		return shapes
	var live := Vector2(_panels.size.y * LIVE,_panels.size.y)
	var origin := Vector2((_panels.size.x - live.x) / 2,0)
	for i in count:
		var corners := PackedVector2Array()
		for point: Array in outlines[i]:
			corners.append(origin + Vector2(point[0],point[1]) * live)
		if Geometry2D.is_polygon_clockwise(corners):
			corners.reverse()
		# Neighbors share an edge, so pulling each in by half a gutter leaves a whole one between them.
		var pulled := Geometry2D.offset_polygon(corners,-live.x * GUTTER / 2,Geometry2D.JOIN_MITER)
		shapes.append(pulled[0] if pulled.size() == 1 else corners)
	return shapes


func bounds(shape: PackedVector2Array) -> Rect2:
	var box := Rect2(shape[0],Vector2.ZERO)
	for point in shape:
		box = box.expand(point)
	return box


## One panel of a laid-out page, cut to its shape: its picture, or what the picture will show.
func draw_panel(canvas: Control, shape: PackedVector2Array, art: Texture2D, item: Dictionary, zoom: float) -> void:
	var box := bounds(shape)
	if art:
		var ratio := box.size / art.get_size()
		var factor := maxf(ratio.x,ratio.y)
		var corner := (art.get_size() - box.size / factor) / 2
		var uvs := PackedVector2Array()
		for point in shape:
			uvs.append((corner + (point - box.position) / factor) / art.get_size())
		canvas.draw_colored_polygon(shape,Color.WHITE,uvs,art)
	else:
		canvas.draw_colored_polygon(shape,Color("23263a"))
		var room := box.grow_individual(-box.size.x*0.1,-box.size.y*0.08,-box.size.x*0.1,-box.size.y*0.08)
		var sound: String = item.get("sound","")
		if sound != "":
			words(canvas,sound,Rect2(room.position,Vector2(room.size.x,room.size.y*0.3)),int(30*zoom),Look.accent,5)
			room = Rect2(room.position + Vector2(0,room.size.y*0.3),Vector2(room.size.x,room.size.y*0.7))
		words(canvas,item.get("shows",Markup.parse(item.get("text","")).text),room,int(15*zoom),Color(paper,0.82),5)
	# The soft edge into the gutter, and the darkening toward it.
	var edge := shape.duplicate()
	edge.append(shape[0])
	for width: float in [16.0,10.0,5.0]:
		canvas.draw_polyline(edge,Color(0,0,0,0.1),width*zoom,true)
	canvas.draw_polyline(edge,Color(0,0,0,0.6),1.5*zoom,true)


func picture(canvas: Control, art: Texture2D, rect: Rect2, cover: bool) -> void:
	var ratio := rect.size / art.get_size()
	var factor := (maxf(ratio.x,ratio.y) if cover else minf(ratio.x,ratio.y))
	var shown := (art.get_size() * factor).min(rect.size)
	var source := Rect2((art.get_size()-shown/factor)/2,shown/factor)
	canvas.draw_texture_rect_region(art,Rect2(rect.get_center()-shown/2,shown),source)


func words(canvas: Control, line: String, rect: Rect2, pixels: int, color: Color, least := 10) -> void:
	var font := Look.title_font if Look.title_font else get_theme_default_font()
	var block := TextParagraph.new()
	block.width = rect.size.x
	block.alignment = HORIZONTAL_ALIGNMENT_CENTER
	block.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var px := Look.scaled(pixels)
	while px >= least:
		block.clear()
		block.add_string(line,font,px)
		if block.get_size().y <= rect.size.y:
			break
		px -= 1
	block.draw(canvas.get_canvas_item(),rect.position+Vector2(0,(rect.size.y-block.get_size().y)/2),color)


func _paint() -> void:
	if _telling:
		_recap()
		return
	_book.draw_rect(Rect2(Vector2.ZERO,DESIGN),Look.back.lerp(Color("105343"),0.8))
	if Look.graphics:
		for i in 60:
			var offset := Vector2(i*23-170,0)
			_book.draw_line(offset,offset+Vector2(170,720),Color(0,0,0,0.09),10)
	_book.draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(1280,0),Vector2(1280,81),Vector2(0,114)]),ink)
	_book.draw_line(Vector2(0,114),Vector2(1280,81),Look.focus,6)
	_book.draw_set_transform(Vector2(25,45),-0.032)
	words(_book,ctx.content.term("comic_title").to_upper(),Rect2(0,0,478,62),45,Look.accent)
	_book.draw_set_transform(Vector2.ZERO)
	words(_book,ctx.content.term("comic_page").to_upper()+"   %02d / %02d" % [page+1,_drafts.size()],Rect2(991,27,174,40),24,paper)
	words(_book,ctx.content.term("pieces").to_upper(),Rect2(22,122,329,40),24,paper)
	_book.draw_rect(Rect2(367,120,891,480),Color.BLACK if laid_out(page) else ink)
	_book.draw_rect(Rect2(367,120,891,480),paper,false,4)
	var note := ""
	if _solved.has(page):
		note = ctx.content.term("comic_review")
	elif held != "":
		note = piece_name(held)
	elif laid_out(page):
		note = _gap_hint()
	_book.draw_rect(Rect2(904,630,341,60),ink)
	words(_book,ctx.content.term("comic_progress").to_upper()+"    %02d / %02d" % [_filled,_total],Rect2(910,631,329,50),23,paper)
	_book.draw_rect(Rect2(904,683,341.0*_filled/maxi(_total,1),7),Look.focus)
	if note == "" and _message_time <= 0:
		return
	_book.draw_colored_polygon(PackedVector2Array([Vector2(28,635),Vector2(878,619),Vector2(856,687),Vector2(48,698)]),paper)
	if _message_time > 0:
		note = _message
	words(_book,note,Rect2(60,637,788,47),24,ink)


## The hint of the gap the player is on, or of the page's first open one.
func _gap_hint() -> String:
	var open := gaps().filter(func(i: int) -> bool: return not placed.has(i))
	for i: int in open:
		var card: Control = _panels.get_child(i) if i < _panels.get_child_count() else null
		if card and (card.is_hovered() or (card.has_focus() and not mouse_mode)):
			return Markup.parse(panels()[i].get("hint","")).text
	return "" if open.is_empty() else Markup.parse(panels()[open[0]].get("hint","")).text


## Where a page lies in the row of pages the retelling travels along, counting from the left.
func _slot(index: int) -> int:
	return _data.page.size() - 1 - index if right_to_left() else index


func _page_origin(index: int) -> Vector2:
	return Vector2(_slot(index) * (_panels.size.x + PAGE_GUTTER),0)


func _wide(index: int) -> Rect2:
	var extent := STAGE.size / ((STAGE.size.y-54) / _panels.size.y)
	return Rect2(_page_origin(index) + (_panels.size-extent)/2,extent)


func _travel(a: Rect2, b: Rect2, t: float) -> Rect2:
	return Rect2(a.position.lerp(b.position,t),a.size.lerp(b.size,t))


## The part of the page the line being said is about.
func _subject() -> Rect2:
	var shapes: Array = _shapes[page]
	if _line.first >= _line.last or shapes.is_empty():
		return Rect2(Vector2.ZERO,_panels.size)
	var area := bounds(shapes[_line.first])
	for i in range(_line.first+1,_line.last):
		area = area.merge(bounds(shapes[i]))
	return area


func _camera(origin: Rect2, t: float, duration: float, turned: bool) -> Rect2:
	var wide := _wide(page)
	if not Look.graphics or Options.now.calm or Look.response <= 0:
		return wide
	var subject := _subject()
	var fit := minf(914.0/subject.size.x,minf(574.0/subject.size.y,(STAGE.size.y-54)/_panels.size.y*1.9))
	var extent := STAGE.size / (fit * lerpf(0.95,1.08,smoothstep(0,1,t)))
	# Keep some of the surrounding panels in frame even at the closest point.
	var center := _page_origin(page) + subject.get_center()
	center.x = lerpf(center.x,wide.get_center().x,0.16)
	# Avoid panning off the ends of the book, especially on a tall last panel.
	var book_end: float = _data.page.size() * (_panels.size.x + PAGE_GUTTER) - PAGE_GUTTER
	var inset := minf(book_end/2,extent.x*0.41)
	center.x = clampf(center.x,inset,book_end-inset)
	var target := Rect2(center-extent/2,extent)
	var travel := minf(0.32,0.82/duration)
	var shot: Rect2
	if turned:
		# Cross the binding at page scale before pushing into the first frame.
		var across := minf(0.22,0.63/duration)
		shot = _travel(origin,wide,smoothstep(0,across,t))
		shot = _travel(shot,target,smoothstep(across,across+travel,t))
	else:
		shot = _travel(origin,target,smoothstep(0,travel,t))
	if _story_index == _story.size():
		shot = _travel(shot,wide,smoothstep(0.77,1,t))
	return shot


func _draw_spread(index: int, scale_by: float) -> void:
	var offset := _page_origin(index)
	var sheet := Rect2((offset-_view.position)*scale_by,_panels.size*scale_by)
	var drawn := laid_out(index)
	if drawn:
		_book.draw_rect(sheet.grow(13*scale_by),Color.BLACK)
	else:
		_book.draw_rect(sheet.grow(13*scale_by),paper)
		_book.draw_rect(sheet.grow(7*scale_by),ink)
	var cells: Array = _data.page[index].panels
	var onto := Transform2D(0,Vector2.ONE*scale_by,0,sheet.position)
	for i in cells.size():
		var shape: PackedVector2Array = onto * _shapes[index][i]
		var rect := bounds(shape)
		if not rect.intersects(STAGE):
			continue
		var item: Dictionary = cells[i]
		var art: Texture2D = _art.get(item.get("image",""))
		if not art and item.has("gap"):
			art = piece_art(item.gap)
		var lit: bool = index == page and i >= _line.first and i < _line.last
		if drawn:
			draw_panel(_book,shape,art,item,scale_by)
			if i > 0 and _data.page[index].get("layout","") in Layouts.INSETS:
				var keyline := shape.duplicate()
				keyline.append(shape[0])
				_book.draw_polyline(keyline,paper,3*scale_by,true)
			# Panels the telling hasn't reached yet stay in the dark.
			if not lit:
				_book.draw_colored_polygon(shape,Color(0,0,0,0.5 if index != page or i < _line.first else 0.82))
			continue
		if art:
			picture(_book,art,rect,true)
		else:
			_book.draw_rect(rect,Look.panel_color)
			words(_book,Markup.parse(item.get("text",item.get("shows",""))).text,rect.grow(-14),22,paper)
		if lit:
			_book.draw_rect(rect.grow(3),Look.accent,false,6)
		else:
			_book.draw_rect(rect,Color(ink,0.48 if index == page else 0.75))
			_book.draw_rect(rect,paper,false,2)


func _recap() -> void:
	_book.draw_rect(Rect2(Vector2.ZERO,DESIGN),Color.BLACK if laid_out(page) else ink)
	var scale_by := STAGE.size.x / _view.size.x
	var stride := _panels.size.x + PAGE_GUTTER
	for slot in range(maxi(0,floori((_view.position.x-14)/stride)),mini(_data.page.size(),ceili((_view.end.x+14)/stride))):
		_draw_spread(_slot(slot),scale_by)

	# The words stay at reading size while the paper travels beneath them.
	_book.draw_rect(Rect2(0,574,1280,146),ink)
	_book.draw_rect(Rect2(0,574,1280,4),Look.accent)
	_book.draw_rect(Rect2(0,584,1280,92),paper)
	var said: String = Markup.parse(_line.text).text
	var who: String = _line.who
	if who != "":
		# Whoever is presenting the page: their name on a tab over the words.
		var speaker: String = Markup.parse(ctx.content.get_named("character",who,ctx.from).get("name",who)).text
		var stock := Look.speaker_ink(ctx.content,who,ctx.from)
		_book.draw_colored_polygon(PackedVector2Array([Vector2(52,540),Vector2(300,540),Vector2(288,586),Vector2(40,586)]),stock)
		words(_book,speaker.to_upper(),Rect2(52,542,236,42),22,Look.on(stock))
	words(_book,said,Rect2(68,586,1144,88),28,ink)
	words(_book,(_act if _act != "" else ctx.content.term("comic_recap")).to_upper(),Rect2(22,676,300,44),19,Look.accent)
	words(_book,ctx.content.term("comic_page").to_upper()+"   %02d / %02d" % [page+1,_data.page.size()],Rect2(420,676,206,44),18,paper)
	words(_book,"%02d   /   %02d" % [_story_index,_story.size()],Rect2(639,676,150,44),19,Look.accent)
	_book.draw_colored_polygon(PackedVector2Array([Vector2(1210,688), Vector2(1230,698), Vector2(1210,708)]),paper)
