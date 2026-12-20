extends Control
const Look := preload("../../ui/look.gd")
const INK := Color("080e23ed")
var game: Control
var font: Font
var pulse := 0.0
var impact := 0.0
var origin := Vector2.ZERO
var bolts: Array[Dictionary] = []


func setup(driver: Control) -> void:
	game = driver
	mouse_filter = MOUSE_FILTER_IGNORE
	font = Look.title_font if Look.title_font else ThemeDB.fallback_font
	size = Vector2(1280,720)


func type_at(text: String, center: Vector2, px: int, color: Color, width: float) -> void:
	var wide := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	px = maxi(1,mini(px,int(px*width/maxf(wide,1))))
	width = maxf(width,font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+4)
	var at := center + Vector2(-width/2, (font.get_ascent(px)-font.get_descent(px))/2)
	draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_CENTER,width,px,6,INK)
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_CENTER,width,px,color)


func panel(p: Vector2, w: float, h: float, tint: Color) -> void:
	var corners := PackedVector2Array([p+Vector2(10,0),p+Vector2(w,0),p+Vector2(w-10,h),p+Vector2(0,h)])
	draw_colored_polygon(corners,INK)
	draw_line(corners[2],corners[3],tint,3,true)


func _draw() -> void:
	if game.summary:
		_summary()
		return
	var calm: bool = game.calm()
	var gold := Look.accent
	var blue: Color = game.palette[0]
	if game.lift_time > 0:
		_draw_bolts(1.0 - game.lift_time/game.LIFT_TIME)
	if game.signs.is_empty():
		_question_hud(calm,gold,blue)
	_dial(gold,blue)


func _question_hud(calm: bool, gold: Color, blue: Color) -> void:
	var text: String = game._question.text
	var step := minf(37,965.0/maxi(1,text.length()))
	if game.gates_open or step < 19:
		var para := TextParagraph.new()
		para.width = 960
		para.alignment = HORIZONTAL_ALIGNMENT_CENTER
		for px in range(41,10,-2):
			para.clear()
			para.add_string(text,font,px)
			if para.get_size().y < 108:
				break
		var point := Vector2(160,85-para.get_size().y/2)
		para.draw_outline(get_canvas_item(),point,10,INK)
		para.draw(get_canvas_item(),point,gold if game.gates_open else Color.WHITE)
	else:
		for i in text.length():
			if text[i] == " ":
				continue
			var center := Vector2(640+(i-(text.length()-1)*0.5)*step,86)
			var rect := Rect2(center-Vector2(step*.44,22),Vector2(step*.88,44))
			draw_rect(rect,INK)
			if text[i] == "_":
				draw_rect(rect,Color(blue,.78),false,2)
			else:
				draw_rect(Rect2(rect.position+Vector2(0,41),Vector2(rect.size.x,3)),gold)
				type_at(text[i],center,34,Color.WHITE,step*.83)
	if pulse > 0 and not calm:
		for i in 16:
			var dir := Vector2.from_angle(i*TAU/16)
			var end := origin+dir*(40+(1-pulse)*112)
			draw_line(end,end-dir*34*pulse,Color(gold,pulse),4,true)
		var dest := Vector2(640,117)
		var head := dest.lerp(origin,pulse)
		draw_line(head,head.lerp(origin,.23),Color(gold,pulse),5,true)
		draw_circle(head,8,gold)
	if impact > 0:
		draw_rect(Rect2(0,0,1280,720),Color(Look.health,impact*.74),false,13,true)
	if game.gates_open and game.lift_time <= 0 and not game._over:
		var choices: Array = game.routes
		var w := 1080.0/choices.size()
		for i in choices.size():
			var active: bool = i == game.selected_lane()
			var x := 100+(i+.5)*w
			var col := gold if active else blue
			panel(Vector2(x-w*.5+4,152),w-8,58,col)
			type_at(choices[i],Vector2(x,181),32,col if active else Color.WHITE,w-36)
			if active:
				draw_colored_polygon(PackedVector2Array([Vector2(x-14,214),Vector2(x+14,214),Vector2(x,228)]),gold)


func _dial(gold: Color, blue: Color) -> void:
	# The dial uses actual longitudinal speed, including braking on impact.
	var dial := Vector2(1160,594)
	for i in 5:
		draw_arc(dial,88+i*2,2.35,7.07,80,Color(blue,.12),7,true)
	draw_circle(dial,88,INK)
	draw_arc(dial,83,2.35,7.07,80,Color(blue,.4),3,true)
	var fraction: float = game.speed/maxf(game.cruise,0.01)
	draw_arc(dial,76,2.35,2.35+4.72*minf(fraction/1.2,1),80,gold,6,true)
	if fraction > 1:
		draw_arc(dial,83,2.35,2.35+4.72*minf((fraction-1)*8,1),80,blue,5,true)
	var needle := Vector2.from_angle(2.35+4.72*minf(fraction/1.2,1.0))
	draw_line(dial+needle*49,dial+needle*83,Color.WHITE,4,true)
	for i in 33:
		var dir := Vector2.from_angle(2.35+4.72*i/32)
		draw_line(dial+dir*69,dial+dir*(56 if i%4==0 else 63),blue,2,true)
	type_at(str(roundi(game.speed*3.6)),dial-Vector2(0,6),50,Color.WHITE,110)
	type_at("km/h",dial+Vector2(0,32),18,blue,100)
	panel(Vector2(29,627),222,58,blue)
	type_at("%05d m" % int(game._driven),Vector2(140,656),30,Color.WHITE,184)
	panel(Vector2(563,633),154,48,blue)
	type_at("%02d / 03" % (game.stage+1),Vector2(640,657),25,blue,126)


# Use the pickup's projected position at the instant of collection. Continued
# steering or camera pitch must never bend a vertical streak.
func _draw_bolts(t: float) -> void:
	for bolt in bolts:
		var base: Vector2 = bolt.point
		var width: float = bolt.width
		var color: Color = bolt.color
		var head := base - Vector2.DOWN * (base.y + 350.0) * (.58*t + .95*t*t)
		var tail := base - Vector2.DOWN * maxf(0,base.y-head.y-250.0)
		if game.calm():
			head = base - Vector2.DOWN * 14
			tail = base
			color.a = 1.0-t
		var flash := clampf(1-t*4,0,1)
		for j in [5,3,2,1]:
			draw_line(tail,head,Color(color,color.a*.75/j),width*j,true)
		draw_line(tail,head,Color(Color.WHITE,color.a),width*.45,true)
		draw_circle(head,width*.66,Color(Color.WHITE,color.a))
		if flash > 0:
			draw_line(base-Vector2.RIGHT*width*6,base+Vector2.RIGHT*width*6,Color(color,flash),3,true)


func _summary() -> void:
	draw_rect(Rect2(0,0,1280,720),Color("04071bd9"))
	type_at(game.ctx.content.term("drive_summary"),Vector2(640,85),54,Look.accent,1130)
	for i in game.history.size():
		var item: Dictionary = game.history[i]
		var y: float = 354.0 + (i-(game.history.size()-1)*.5)*146
		var tint := Color(game.Roadside.PALETTES[item.stage][0])
		panel(Vector2(110,y-62),1060,126,tint)
		type_at("%02d" % (i+1),Vector2(193,y),48,tint,96)
		type_at(item.question,Vector2(687,y-23),26,Color.WHITE,846)
		type_at(item.answer,Vector2(687,y+21),38,tint,846)
	draw_colored_polygon(PackedVector2Array([Vector2(625,636), Vector2(655,636), Vector2(640,652)]), Look.accent)
