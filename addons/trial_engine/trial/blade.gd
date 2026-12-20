extends Control
## Showdown effects and targeting guide. The guide and slash use the same direction.
const Look := preload("../ui/look.gd")
var game: Control
var flash := 0.0
var cut := Vector2.UP
var connected := false
var impacts := []
var names := []
var total := 0
var cleared := 0
var intro := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(owner_game: Control, data: Dictionary) -> void:
	game = owner_game
	for who: String in [data.opponent,game.ctx.player()]:
		names.append(game.ctx.content.get_named("character",who).get("name",who))
	for group: Array in data.rounds:
		total += group.size()


func strike(direction: Vector2, landed: bool) -> void:
	connected = landed
	cut = direction
	flash = 0.0 if Look.Options.now.calm else 1.0


func impact(at: Vector2, along: Vector2, color: Color) -> void:
	impacts.append({at=at,dir=along.normalized(),color=color,age=0.0})


func _process(delta: float) -> void:
	intro = maxf(0,intro-delta)
	flash = maxf(0, flash - delta * 6)
	for hit: Dictionary in impacts:
		hit.age += delta
	while impacts.size() and impacts.front().age > 0.4:
		impacts.pop_front()
	queue_redraw()


func caption(words: String, at: Vector2, width: float, px: int, color: Color) -> void:
	var font := Look.title_font if Look.title_font else get_theme_default_font()
	var length := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	px = mini(px,int(width*px/maxf(1,length)))
	var start := at+Vector2(-width/2,px*0.32)
	draw_string_outline(font,start,words,HORIZONTAL_ALIGNMENT_CENTER,width,px,7,Look.back)
	draw_string(font,start,words,HORIZONTAL_ALIGNMENT_CENTER,width,px,color)


func _target(point: Vector2, hits: int, unit: float) -> bool:
	var ready: bool = game.aligned(point) and game._reload <= 0 and (game.in_rounds() or game.loaded >= 0)
	var color := Look.focus if game.in_rounds() else Look.accent
	if ready:
		color = Look.target
	var radius := maxf(16 * unit, point.distance_to(size / 2) * sin(game.tolerance))
	for i in 4:
		var a := i * PI / 2
		for width in [8, 4]:
			draw_arc(point, radius, a - 0.53, a + 0.53, 12, Look.back if width == 8 else color, width * unit, true)
	if ready:
		draw_arc(point, radius + 5 * unit, 0, TAU, 48, Color(color, 0.75), 2 * unit, true)
	if hits > 1:
		caption("×%d" % hits, point - Vector2(0, radius + 20 * unit), 72 * unit, int(24 * unit), Look.accent)
	return ready


func _sword(unit: float) -> void:
	var locked := false
	if game.in_rounds():
		for phrase: Dictionary in game.flying:
			if not phrase.text.broken:
				locked = _target(game.target_point(phrase.text), phrase.hits, unit) or locked
	else:
		locked = _target(game.target_point(game.last_phrase), 1, unit)
	var color := Look.focus if game.in_rounds() else Look.accent
	if locked:
		color = Look.target
	var center := size / 2
	if game._reload > 0:
		color = Look.focus if connected else Look.health
	var tip: Vector2 = center + game.direction * size.length() * 0.5
	draw_dashed_line(center, tip, Color(Look.back, 0.8), 5 * unit, 10 * unit, true, true)
	draw_dashed_line(center, tip, Color(color, 0.9), 2 * unit, 10 * unit, true, true)
	if game.mouse_aim and game.pointer.distance_to(center) > 26 * unit:
		# Leave the letter legible under the pointer.
		draw_circle(game.pointer, 6 * unit, Look.back)
		draw_circle(game.pointer, 4 * unit, color)
		draw_circle(game.pointer, 2 * unit, Look.text_color)
	if flash > 0:
		var end := center + cut * size.length() * 0.5
		for w in [24, 10, 4]:
			draw_line(center, end, Color(Look.text_color if w == 4 else color, flash * minf(1, 7.0/w)), w * unit * flash, true)
	draw_set_transform(center, game.direction.angle(), Vector2.ONE * unit)
	draw_circle(Vector2.ZERO, 24, Color(Look.back, 0.85))
	draw_arc(Vector2.ZERO, 25, 0, TAU * (1 - game._reload / game.RECOVERY), 48, color, 5 if game._reload > 0 else 3, true)
	draw_line(Vector2(-33,0), Vector2(7,0), Look.back, 12, true)
	draw_line(Vector2(-33,0), Vector2(7,0), Look.accent, 6, true)
	draw_line(Vector2(6,-16), Vector2(6,16), Look.accent, 6, true)
	var steel := PackedVector2Array([Vector2(10,-7), Vector2(71,-5), Vector2(94,0), Vector2(71,5), Vector2(10,7)])
	draw_colored_polygon(steel, Look.text_color)
	draw_colored_polygon(PackedVector2Array([Vector2(10,0),steel[2],steel[3],steel[4]]),color)
	draw_polyline(steel, Look.back, 2, true)
	draw_circle(Vector2.ZERO, 5, Look.text_color)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if not game:
		return
	var unit := size.y/720.0
	for i in 2:
		var x := 190 if i == 0 else 1090
		var color := Look.health if i == 0 else Look.focus
		draw_set_transform(Vector2(x,88),0,size/Vector2(1280,720))
		draw_colored_polygon(PackedVector2Array([Vector2(-171,-22),Vector2(175,-22),Vector2(146,20),Vector2(-190,20)]),Look.panel_color)
		draw_line(Vector2(-190,20),Vector2(146,20),color,4)
		caption(names[i].to_upper(),Vector2.ZERO,272,24,Look.text_color)
	draw_set_transform(Vector2.ZERO,0,size/Vector2(1280,720))
	draw_colored_polygon(PackedVector2Array([Vector2(465,0),Vector2(815,0),Vector2(772,67),Vector2(508,67)]),Look.back)
	if not game.in_rounds() and not game._over and game.ammo.size():
		var blade := PackedVector2Array([Vector2(63,619),Vector2(465,619),Vector2(526,645),Vector2(461,671),Vector2(63,671)])
		draw_colored_polygon(blade,Look.back)
		draw_polyline(blade,Look.focus,3,true)
		draw_line(Vector2(0,645),Vector2(61,645),Look.back,28)
		for j in 5:
			draw_line(Vector2(12*j,635),Vector2(12*j+8,655),Look.accent,4)
		draw_line(Vector2(63,609),Vector2(63,680),Look.accent,9)
		caption(game.ammo[game.loaded].name if game.loaded >= 0 else game.ctx.content.term("duel_select"),Vector2(227,645),291,28,Look.text_color)
		caption("%02d / %02d" % [game.loaded+1,game.ammo.size()],Vector2(424,645),82,20,Look.accent)
	var label: String = game.ctx.content.term("duel_round")+" %02d / %02d" % [game.round_now+1,game._data.rounds.size()] if game.in_rounds() and game._closing <= 0 else game.ctx.content.term("duel_final")
	caption(label,Vector2(640,32),440,24,Look.accent)
	var step := 252.0/maxi(total,1)
	for j in total:
		var x := 514+j*step
		draw_line(Vector2(x,58),Vector2(x+step*0.9,58),Look.focus if j < cleared else Look.back,7)
	if (intro > 0 or game._split.won) and not (game._split.won and game._can_transition()):
		var title: String = game.ctx.content.term("duel_title") if game.round_now == 0 else label
		if game._split.won:
			title = game.ctx.content.term("call_weak")
		elif game._closing > 0:
			title = game.ctx.content.term("last_word")
		var scale_in := 1.0 if Look.Options.now.calm or Look.response <= 0 else 1.0+0.4*pow(intro/0.9,6)
		draw_set_transform(size/2,-Look.SLANT,Vector2.ONE*unit*scale_in)
		draw_rect(Rect2(-900,-65,1800,130),Color(Look.back,0.9))
		draw_line(Vector2(-900,-65),Vector2(900,-65),Look.health,5)
		draw_line(Vector2(-900,65),Vector2(900,65),Look.focus,5)
		caption(title,Vector2.ZERO,1020,83,Look.accent if game._split.won else Look.text_color)
	draw_set_transform(Vector2.ZERO)
	if not game._over and game._closing <= 0 and intro <= 0:
		_sword(unit)
	for hit: Dictionary in impacts:
		var t: float = hit.age/0.4
		draw_set_transform(hit.at,hit.dir.angle(),Vector2.ONE*unit)
		var moving: bool = not Look.Options.now.calm and Look.response > 0
		# For less movement the ring stays the same size and only fades.
		draw_arc(Vector2.ZERO,22+(t*94 if moving else 30.0),0,TAU,48,Color(hit.color,1-t),4*(1-t) if moving else 4.0,true)
		if Look.graphics and moving:
			for j in 22:
				var ray := Vector2.RIGHT.rotated(j*2.4)*(60+j%5*35)
				draw_line(ray*t,ray*(t+0.24*(1-t)),Color(hit.color,1-t),3,true)
			for width in [28,10,4]:
				var v := Vector2(310+170*t,0)
				draw_line(-v,v,Color(Look.text_color if width==4 else hit.color,(1-t)*(1-t)*minf(1,6.0/width)),width*(1-t),true)
		draw_set_transform(Vector2.ZERO)
