extends Control
## A charted syllable and its timing ring share a target, including for pointer input.
const Look := preload("../../ui/look.gd")
const AHEAD := 1.3
const PLACES := { l = Vector2(0.14,0.47), r = Vector2(0.86,0.47), u = Vector2(0.5,0.18), d = Vector2(0.5,0.78) }
const COLORS := { l = Color("fe80d3"), r = Color("ff716a"), u = Color("87f299"), d = Color("64d7ff") }

var notes: Array = []
var time := 0.0
var held := {}
var fever := 0.0
var fever_left := 0.0
var health := 1.0
var stages := 3
var opponent := ""
var using_pad := false
var letters := {}
var ready_text := ""
var pieces := {}
var player_name := ""
var portrait: Texture2D
var gauges: Control
var combo := 0
var finish_text := ""
var entrance := 0.0
var _shown_health := 1.0
var _sparks: Array[Dictionary] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func place_of(button: String) -> Vector2:
	if pieces.is_empty():
		for note in notes:
			if not note.done and note.kind == button:
				return size * note.at
	return size * PLACES[button]


func button_at(point: Vector2) -> String:
	for button: String in pieces:
		if (point - place_of(button)).abs().x < size.x*0.125 and absf(point.y-place_of(button).y) < 62:
			return button
	for note in notes:
		if not note.done and note.time - time <= AHEAD and point.distance_to(size * note.at) < 52:
			return "l" if note.kind == "*" else note.kind
	return ""


func strike(button: String) -> void:
	if Look.Options.now.calm or Look.response == 0:
		return
	var at := place_of(button)
	for note in notes:
		if note.kind == button and absf((note.end if note.started else note.time)-time) < 0.2:
			at = size * note.at
			break
	_sparks.append({at=at,life=1.0})


func advance(delta: float) -> void:
	for spark in _sparks:
		spark.life -= delta*4.0
	while not _sparks.is_empty() and _sparks[0].life <= 0:
		_sparks.pop_front()
	_shown_health = move_toward(_shown_health, health, delta*0.6)
	queue_redraw()


func _draw() -> void:
	_hud()
	if not finish_text.is_empty():
		_finish()
		return
	for key: String in pieces:
		var at := place_of(key)
		var sign := -1 if key == "u" else 1
		_target(at, key, 1.0, 1.0)
		_text(pieces[key],at+Vector2(0,sign*58),26,Color.WHITE,size.x*0.245)
	# Show at most one approaching prompt per lane, even for very dense charts.
	var lanes := {}
	for note in notes:
		if note.time-time > AHEAD:
			break
		if not note.done and not lanes.has(note.at.y):
			lanes[note.at.y] = true
			_note(note)
	for spark in _sparks:
		var a: float = spark.life
		for j in 12:
			var ray := Vector2.from_angle(TAU*j/12)
			draw_line(spark.at+ray*(84-50*a),spark.at+ray*(84-24*a),Color(Look.accent,a),4*a,true)


func _note(note: Dictionary) -> void:
	var pos: Vector2 = size*note.at
	var off: float = note.time-time
	var near := clampf(1-off/AHEAD,0,1)
	var motion: bool = not Look.Options.now.calm and Look.response > 0
	var scale_factor := lerpf(0.76,1.0,near) if motion else 1.0
	var alpha := 0.75 + near*0.25
	var mash: bool = note.kind == "*"
	var hold: bool = note.end > note.time
	var left := clampf((note.end-time)/maxf(note.end-note.time,0.01),0,1)
	draw_set_transform(pos,0,Vector2.ONE*scale_factor)
	if note.word != "":
		_text(note.word, Vector2(0,-57), 38, Color("ffe5f2",alpha),size.x*0.36,Look.health)
	_target(Vector2.ZERO,note.kind,near,alpha)
	if hold:
		draw_arc(Vector2.ZERO,44,-PI/2,-PI/2+TAU*left,64,Look.accent,5,true)
	if mash:
		draw_arc(Vector2.ZERO,58,-PI/2,TAU-PI/2,64,Look.accent,3,true)
		_text("×%d" % maxi(note.need-note.presses,0), Vector2(70,0),24,Look.accent,80)
	draw_set_transform(Vector2.ZERO)


func _target(at: Vector2, key: String, near: float, alpha: float) -> void:
	var tint: Color = Look.accent if fever_left > 0 else COLORS.get(key,Look.focus)
	var ring := 32+22*(1-near)
	draw_circle(at,ring+6,Color(tint,0.18*alpha))
	draw_circle(at,32,Color(Look.back,alpha))
	draw_arc(at,32,0,TAU,64,Color(tint,alpha),2,true)
	draw_arc(at,ring,-PI/2,-PI/2+TAU*near,64,Color(Look.focus,alpha),5,true)
	_text(letters.get(key,"×"),at,29,Color(tint,alpha),57)


func _stripe(at: Vector2, width: float, h: float, tint: Color) -> void:
	if width <= 0:
		return
	var slant := Vector2(-h*0.55,h)
	var span := Vector2(width,0)
	draw_colored_polygon([at,at+span,at+span+slant,at+slant],tint)


func _hud() -> void:
	var dark := Color(Look.back,0.94)
	var w := size.x*0.46
	_stripe(Vector2(42,23),w+14,30,dark)
	_stripe(Vector2(46,28),w*_shown_health,18,Color.WHITE)
	_stripe(Vector2(46,28),w*health,18,Look.health)
	for i in range(1,stages):
		_stripe(Vector2(46+w*i/stages,28),4,18,dark)
	_stripe(Vector2(34,50),230,32,dark)
	_text(opponent,Vector2(140,65),23,Look.text_color,200)
	var base := size-Vector2(335,64)
	if portrait:
		draw_texture_rect(portrait,Rect2(base+Vector2(157,-150),Vector2(162,162)),false)
	_stripe(base-Vector2(5,5),320,43,dark)
	_stripe(base,300*gauges.health/maxf(gauges.most_health,1),14,Look.health)
	_stripe(base+Vector2(-10,19),300*(fever_left if fever_left>0 else fever),9,Look.focus)
	_text(player_name,base+Vector2(190,45),20,Color.WHITE,240)
	if combo > 1:
		_text("×%02d" % combo,base+Vector2(100,-40),43,Look.accent,150)
	if fever >= 1 and fever_left <= 0 and pieces.is_empty() and finish_text.is_empty():
		_text(ready_text,base+Vector2(14,-78),21,Look.accent,260)
	if gauges.time_left >= 0:
		_text("%.1f" % gauges.time_left,Vector2(100,size.y-116),34,Look.focus,170)


func _finish() -> void:
	draw_set_transform(Vector2(-entrance*size.x,0))
	var y := size.y*0.5
	draw_rect(Rect2(0,y-142,size.x,284),Look.back)
	_stripe(Vector2(0,y-122),size.x+160,244,Look.focus)
	for i in 26:
		var x := fposmod(i*197.0,size.x)
		var h := y-120+i*9
		draw_line(Vector2(x,h),Vector2(x+220,h),Color(Look.back,0.16),2)
	if portrait:
		draw_texture_rect(portrait,Rect2(size.x*0.61,y-212,395,395),false)
	_text(finish_text,Vector2(size.x*0.33,y),72,Color.WHITE,size.x*0.56)
	draw_set_transform(Vector2.ZERO)


func _text(words: String, at: Vector2, height: int, color: Color, limit: float, outline := Color.BLACK) -> void:
	var font: Font = Look.title_font if Look.title_font != null else ThemeDB.fallback_font
	var h := Look.scaled(height)
	h = mini(h, floori(h*limit/maxf(1,font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,h).x)))
	h = maxi(1,h)
	var start := at + Vector2(-limit*0.5,(font.get_ascent(h)-font.get_descent(h))*0.5)
	draw_string_outline(font,start,words,HORIZONTAL_ALIGNMENT_CENTER,limit,h,8,Color(Color.BLACK,color.a))
	draw_string_outline(font,start,words,HORIZONTAL_ALIGNMENT_CENTER,limit,h,4,Color(outline,color.a))
	draw_string(font,start,words,HORIZONTAL_ALIGNMENT_CENTER,limit,h,color)
