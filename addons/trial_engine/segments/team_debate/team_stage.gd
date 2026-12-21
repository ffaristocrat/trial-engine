extends Node2D
## Perspective stage for in-trial team debates. Seat selection stays with PeopleQuestion.
const Look := preload("../../ui/look.gd")
const Portraits := preload("../../stage/portraits.gd")
const Markup := preload("../../stage/markup.gd")
const INTRO := 1.4
const INK := Color("0b1023")
const PERSON_HEIGHT := 1.7  # metres, for anyone whose character file gives no height
const WAIST_UP := 0.55  # how much of someone, head down, a scrum picture shows, unless their [scrum] says
const VANISH := Vector2(640, 335)  # where the benches and the people behind them meet in the distance
var game: Control
var cast := {} # speaking sprites
var resting := {}
var mirror := {}
var memorials := {}
var benches := []
var counters := {}
var order := []
var landed := 0
const SLAM := 0.18
const STAGGER := 0.32
var fallback := []
var _shows := {}  # for each person, how much of them each of their scrum profiles shows
var rivals := []
var allies := []
var speaker := ""
var line := RichTextLabel.new()
var age := 0.0
var answering := false
var won := false
var font: Font
var portraits: Portraits
var last_pick := ""
var slide := 0.0


func setup(owner_game: Control) -> void:
	game = owner_game
	font = game.get_theme_default_font()
	portraits = Portraits.new(game.ctx.content)
	allies = game.people()
	for exchange: Dictionary in game._data.clash:
		for key: String in exchange:
			if key not in rivals and key in game.ctx.content.names("character"):
				rivals.append(key)
	benches = [rivals.duplicate(), allies.duplicate()]
	for who: String in game.ctx.content.names("character"):
		var absence: String = game.ctx.state().absence(who)
		if absence == "" or not game.court.has_seat(who):
			continue
		memorials[who] = portraits.scrum_art(who, absence)
		var bench: Array = benches[1 if who in game._data.ours else 0]
		if who not in bench:
			bench.append(who)
	for who: String in rivals + allies:
		if who in memorials:
			continue
		var facing := "left" if who in allies else "right"
		var idle := profile(who, facing, false)
		var talking := profile(who, facing, true)
		if not talking:
			talking = portraits.own(who, "scrum", _status(who))
			if talking:
				_note(who, talking, "")
			else:
				talking = picture(who, "default")
				fallback.append(who)
				if idle:
					talking = idle
					mirror[who][true] = mirror[who][false]
		cast[who] = talking
		resting[who] = idle if idle else talking
		if not idle:
			mirror[who][false] = mirror[who][true]
	order = allies.duplicate()
	var lead: String = game.ctx.player()
	if lead in order:
		order.erase(lead)
		order.append(lead)
	for who: String in order:
		var art := portraits.scrum_art(who, "counter", _status(who))
		counters[who] = art if art else cast[who]
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.scroll_active = false
	line.add_theme_font_override("normal_font", font)
	line.add_theme_color_override("default_color", Look.text_color)
	line.add_theme_constant_override("outline_size", 5)
	line.add_theme_color_override("font_outline_color", INK)
	line.hide()
	add_child(line)


func profile(who: String, facing: String, speaking: bool) -> Texture2D:
	var suffix := "_speaking" if speaking else ""
	var side := facing
	var art := portraits.scrum_art(who, side+suffix, _status(who))
	if not mirror.has(who):
		mirror[who] = {}
	mirror[who][speaking] = not art
	if not art:
		side = "right" if facing == "left" else "left"
		art = portraits.scrum_art(who, side+suffix, _status(who))
	if art:
		_note(who, art, side)
	else:
		mirror[who][speaking] = false
	return art


## Remembers how much of someone a profile shows: their [scrum] `shows`, which can differ for the pictures facing
## `left` and `right`.
func _note(who: String, art: Texture2D, side: String) -> void:
	var given: Variant = game.ctx.content.get_named("character", who).get("scrum", {}).get("shows", WAIST_UP)
	if given is Dictionary:
		given = given.get(side, WAIST_UP)
	if not _shows.has(who):
		_shows[who] = {}
	_shows[who][art] = float(given)


## How much of someone, head down, the picture they are shown with shows. A regular portrait shows all of them.
func shows(who: String, speaking := false) -> float:
	return _shows.get(who, {}).get(cast[who] if speaking else resting[who], 1.0)


func picture(who: String, pose: String) -> Texture2D:
	return portraits.picture(who, pose, _status(who))


func _status(who: String) -> String:
	return game.ctx.state().data.status.get(who, "")


func speak(who: String, pose: String, source: String, reply: bool) -> void:
	speaker = who
	answering = reply
	age = 0
	if who in fallback and pose != "default":
		cast[who] = picture(who, pose)
	var parsed := Markup.parse(source)
	line.size = Vector2(650, 225)
	line.position = Vector2(108 if reply else 522, 188)
	line.clear()
	var cursor := 0
	for span: Dictionary in parsed.spans:
		if span.has("target"):
			line.add_text(parsed.text.substr(cursor, span.from-cursor))
			line.push_color(Look.accent)
			line.add_text(parsed.text.substr(span.from, span.to-span.from))
			line.pop()
			cursor = span.to
	line.add_text(parsed.text.substr(cursor))
	var points := Look.scaled(46)
	line.add_theme_font_size_override("normal_font_size", points)
	while line.get_content_height() > 220 and points > 16:
		points -= 2
		line.add_theme_font_size_override("normal_font_size", points)


func victory() -> void:
	won = true
	age = 0
	line.hide()
	game.gauges.hide()


func _process(delta: float) -> void:
	scale = game.size / Vector2(1280,720)
	var calm: bool = Look.Options.now.calm or Look.response <= 0
	if game.selected != last_pick:
		last_pick = game.selected
		slide = 1
	slide = 0 if calm else move_toward(slide,0,delta*6)
	age = duration() if calm and won else (1.0 if calm else age+delta)
	if won:
		while landed < order.size() and age >= entrance(landed)+SLAM:
			landed += 1
			if not calm or landed == order.size():
				game.sounds.effect("win" if landed == order.size() else "hit")
	if game._listening > game.listen_for:
		age = 0
	line.visible = not won and game._listening <= game.listen_for
	queue_redraw()


func poly(coords: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(points,color)


func caption(words: String, x: float, y: float, width: float, points: int, color := Color.WHITE) -> void:
	var px := Look.scaled(points)
	var length := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	px = maxi(12,mini(px,int(px*width/maxf(length,1))))
	var at := Vector2(x-width/2,y+px*0.34)
	draw_string_outline(font,at,words,HORIZONTAL_ALIGNMENT_CENTER,width,px,5,INK)
	draw_string(font,at,words,HORIZONTAL_ALIGNMENT_CENTER,width,px,color)


## Draws someone's picture to one scale for everyone: `height` pixels is a waist-up picture of someone PERSON_HEIGHT
## tall, and anyone else is as much larger or smaller as they are. Their head is at y, or with `standing`, y is
## where such a person's head would be and theirs is lower or higher. Nothing is drawn below `cut`, and a picture
## that stops short of it sits lower, so its edge stays hidden.
func portrait(who: String, x: float, y: float, height: float, speaking := false, standing := false, cut := INF) -> void:
	if who in memorials:
		var side := height*0.52
		draw_texture_rect(memorials[who],Rect2(x-side/2,y+height*0.18,side,side),false)
		return
	var texture: Texture2D = cast[who] if speaking else resting[who]
	var tall := float(game.ctx.content.get_named("character", who).get("height", PERSON_HEIGHT))
	var metre := height / (WAIST_UP * PERSON_HEIGHT)
	var drawn := shows(who, speaking) * tall * metre
	var extent := texture.get_size() * minf(drawn/texture.get_height(),drawn*0.9/texture.get_width())
	var top := y + (PERSON_HEIGHT - tall) * metre if standing else y
	if cut < INF:
		top = maxf(top, cut - extent.y)
	var shown := clampf((cut - top) / extent.y, 0.0, 1.0)
	if shown <= 0.0:
		return
	if mirror[who][speaking]:
		extent.x *= -1
	var source := Rect2(Vector2.ZERO, texture.get_size() * Vector2(1, shown))
	draw_texture_rect_region(texture,Rect2(Vector2(x-absf(extent.x)/2,top),Vector2(extent.x,extent.y*shown)),source)


func chamber() -> void:
	draw_rect(Rect2(0,0,1280,720),Color("252945"))
	for side: int in [-1,1]:
		var color := Look.health if side < 0 else Look.focus
		draw_set_transform(Vector2(640,335),0,Vector2(side,1))
		for i in range(12,-1,-1):
			var k := 1.0/(1+i*0.34)
			var x: float = 800*k
			var y := 450*k
			poly([x,-y, x,y, x*0.74,y*0.74, x*0.74,-y*0.74],Color("727aaa").darkened(i*0.045))
			draw_rect(Rect2(x*0.77,-y*0.82,x*0.13,y*1.65),Color("c7d5f9").darkened(i*0.045))
			draw_line(Vector2(x,-y),Vector2(0,-y),Color("ecfaff"),30*k)
			draw_line(Vector2(x,y),Vector2(0,y),color,6*k)
		draw_line(Vector2(0,0),Vector2(335,390),color,4)
	draw_set_transform(Vector2.ZERO)
	draw_circle(Vector2(640,335),77,INK)
	draw_arc(Vector2(640,335),69,0,TAU,64,Look.accent,3,true)
	for i in 12:
		var u := Vector2.RIGHT.rotated(i*TAU/12)
		draw_line(Vector2(640,335)+u*52,Vector2(640,335)+u*63,Look.accent,4)
	draw_line(Vector2(604,335),Vector2(640,335),Look.accent,5)
	draw_line(Vector2(640,335),Vector2(640,286),Look.accent,5)
	for side: int in [-1,1]:
		var row: Array = benches[1 if side > 0 else 0]
		var color := Look.focus if side > 0 else Look.health
		for i in range(row.size()-1,-1,-1):
			var k := 1.0/(1+i*0.56)
			var x: float = 640+side*460*k*k
			draw_set_transform(Vector2.ZERO)
			# People and benches shrink towards the same point, so everyone stays behind their bench, and
			# anything a picture shows below the bench is left out.
			portrait(row[i],x,VANISH.y-281*k,550*k,false,true,VANISH.y+400*k)
			draw_set_transform(Vector2(x-side*50*k,VANISH.y+165*k),0,Vector2(side*k,k))
			poly([-146,0,140,35,110,270,-119,224],INK)
			poly([-122,17,119,46,98,260,-100,224],color.darkened(0.63))
			draw_line(Vector2(-146,0),Vector2(140,35),color,12)
			draw_line(Vector2(-100,17),Vector2(-76,225),color,6)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if won:
		finale()
		return
	chamber()
	if game.introducing:
		return
	if game._listening > game.listen_for:
		ribbon(425,Look.accent)
		caption(Markup.parse(game.prompt()).text,640,425,1080,54)
		return
	var side := 1 if answering else -1
	var tint := Look.focus if answering else Look.health
	draw_rect(Rect2(0,0,1280,720),Color(INK,0.53))
	var slope := 58*side
	poly([0,86,1280,86+slope,1280,470,0,470+slope],Color(INK,0.91))
	draw_line(Vector2(0,86),Vector2(1280,86+slope),tint,5)
	draw_line(Vector2(1280,470),Vector2(0,470+slope),tint,5)
	var kick := 1.0-smoothstep(0,0.21,age)
	portrait(speaker,640+side*(458+kick*230),8,739,game.is_listening())
	caption(display_name(speaker),405 if answering else 856,154,550,28,tint)
	caption("%02d   /   %02d" % [game.clash+1,game._data.clash.size()],640,33,230,24)
	var pick: String = speaker if answering else game.selected
	var index := allies.find(pick)
	for i in range(mini(4,allies.size())-1,-1,-1):
		var who: String = allies[posmod(index+i,allies.size())]
		var words: Array = game.offers(who)
		arrow(1,i,display_name(who)," / ".join(words) if words else "…",Look.focus)
	for i in range(mini(4,game._data.clash.size()-game.clash)-1,-1,-1):
		var clash: Dictionary = game._data.clash[game.clash+i]
		for who: String in rivals:
			if clash.has(who):
				var speech: Variant = clash[who]
				arrow(-1,i,display_name(who),game._key_words(speech.values()[0] if speech is Dictionary else speech) if i == 0 else "???",Look.health)
	draw_set_transform(Vector2(640,610),0)
	for i in 8:
		var dir := Vector2.RIGHT.rotated(PI*(i+0.5)/4)
		draw_line(dir*66,dir.rotated(PI/4)*66,Look.focus if dir.y > 0 else Look.health,7,true)
	draw_circle(Vector2.ZERO,60,INK)
	draw_set_transform(Vector2.ZERO)
	caption(game.ctx.content.term("team_vs"),640,610,95,39,Look.accent)


func display_name(who: String) -> String:
	return game.ctx.content.get_named("character",who).get("name",who)


func arrow(side: int, depth: int, who: String, words: String, color: Color) -> void:
	var k := 1.0 if depth == 0 else 0.72-depth*0.055
	var y := 610 if depth == 0 else 580-depth*50
	var x: float = 640+side*(625+100*slide if side > 0 and depth == 0 else 625)
	draw_set_transform(Vector2(x,y),0,Vector2(-side*k,k))
	poly([0,-44,478,-38,560,0,478,38,0,44,18,0],INK)
	poly([10,-37,477,-32,548,0,477,32,10,37,26,0],color.darkened(0.56 if depth == 0 else 0.74))
	draw_line(Vector2(10,-37),Vector2(477,-32),color,5)
	draw_line(Vector2(10,37),Vector2(477,32),color,3)
	draw_line(Vector2(214,-26),Vector2(205,26),color,3)
	draw_set_transform(Vector2.ZERO)
	caption(who,x-side*118*k,y,166*k,int(23*k),color.lightened(0.42))
	caption(words,x-side*355*k,y,258*k,int(31*k))


func ribbon(y: float, color: Color) -> void:
	poly([0,y-54,1280,y-82,1280,y+54,0,y+82],Color(INK,0.91))
	draw_line(Vector2(0,y-54),Vector2(1280,y-82),color,4)
	draw_line(Vector2(0,y+82),Vector2(1280,y+54),color,4)


func entrance(index: int) -> float:
	return index*minf(STAGGER,1.35/maxi(1,order.size()-1))


func duration() -> float:
	return entrance(order.size()-1)+SLAM+1.2


# Clip the portrait to its slanted frame without stretching the artwork.
func panel(points: PackedVector2Array, who: String, center: Vector2, height: float, elapsed: float, direction: int) -> void:
	if elapsed < 0:
		return
	var travel := pow(maxf(0,1-elapsed/SLAM),2)
	var recoil := maxf(0,1-absf(elapsed-SLAM)/0.11)
	draw_set_transform(Vector2(direction*(1420*travel-14*recoil),0),0)
	draw_colored_polygon(points,Look.focus.darkened(0.48))
	if Look.graphics:
		# Fan the ink strokes toward the center of the portrait.
		for i in 36:
			var start := Vector2(-70 if i%2 else 1350, (i*173)%720)
			var end := start.lerp(center,0.39+0.055*(i%9))
			for segment in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([start,end]),points):
				draw_polyline(segment,Color(Look.focus,0.24+i%3*0.1),2+i%6,true)
	var texture: Texture2D = counters[who]
	var extent := texture.get_size()*height*(1+0.065*recoil)/texture.get_height()
	var origin := center-extent*0.5
	var inset := extent.x*0.09
	var bounds := PackedVector2Array([origin,origin+Vector2(extent.x,0),origin+extent-Vector2(inset,0),origin+Vector2(0,extent.y)])
	for cut in Geometry2D.intersect_polygons(points,bounds):
		var uv := PackedVector2Array()
		for vertex in cut:
			uv.append((vertex-origin)/extent)
		draw_polygon(cut,PackedColorArray([Color.WHITE]),uv,texture)
	var edge := points.duplicate()
	edge.append(points[0])
	draw_polyline(edge,INK,18,true)
	draw_polyline(edge,Look.focus.lightened(0.5),3,true)
	draw_set_transform(Vector2.ZERO)


func finale() -> void:
	draw_rect(Rect2(0,0,1280,720),INK)
	if Look.graphics:
		for i in 44:
			var y := float(i*83%720)
			draw_line(Vector2(0,y),Vector2(1280,y-160),Look.focus.darkened(0.55+i%4*0.09),1+i%6)
	var last := order.size()-1
	var columns := last if last <= 3 else ceili(last/2.0)
	for i in last:
		var bottom := i >= columns
		var w := 1280.0/(last-columns if bottom else columns)
		var x := w*(i%columns)
		var y := 535 if bottom else 0
		var h := 340 if bottom else 400
		var frame := PackedVector2Array([Vector2(x+45,y-100),Vector2(x+w+45,y-100),Vector2(x+w-45,y+h),Vector2(x-45,y+h)])
		var cx := 988.0 if last == 1 else x+w/2
		panel(frame,order[i],Vector2(cx,590 if bottom else 156),minf(w*1.3,588 if not bottom else 405),age-entrance(i),1 if i%2 == 0 else -1)
	var t := age-entrance(last)
	var stripe := PackedVector2Array([Vector2(-60,128),Vector2(1340,374),Vector2(1340,655),Vector2(-60,478)])
	panel(stripe,order[last],Vector2(320,319),696,t,-1)
	if t < SLAM:
		return
	var punch := maxf(0,1-(t-SLAM)*7)
	draw_set_transform(Vector2(945,466),-0.09,Vector2.ONE*(1+0.35*punch))
	var title: String = game.ctx.content.term("team_counter")
	var words := title.split(" ",false,1)
	if words.size() == 2:
		caption(words[0],-75,-81,478,104,Look.text_color)
		caption(words[1],0,30,612,139,Look.accent)
	else:
		caption(title,0,0,660,127,Look.accent)
	draw_set_transform(Vector2.ZERO)
