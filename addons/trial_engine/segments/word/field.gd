extends Control
## The spotlight and all shot coordinates share this 1280 by 720 stage.
const Portraits := preload("../../stage/portraits.gd")
const Look := preload("../../ui/look.gd")
const INK := Color("050e21")
const RADIUS := 41.0
const COLORS := [Color("10dded"),Color("fba822"),Color("b878ff"),Color("32efac"),Color("ff5288")]
var game: Control
var solved := false
var miss_at := Vector2.ZERO
var miss_left := 0.0
var _linger: float
var message := ""
var message_time := 0.0
var _age := 0.0
var _spent := 0.0
var _beam := 0.0
var _radius := 0.0
var _maximum: float
var _wave_width: float
var _wave_period: float
var _calm := false
var _victory := 0.0
var _hits: Array[Dictionary] = []
var _shader := ShaderMaterial.new()
var _font: Font
var _question := ""
var _prompt := TextParagraph.new()
var _title := ""
var _correct := ""


func setup(owner_game: Control) -> void:
	game = owner_game
	size = Vector2(1280,720)
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	_font = Look.title_font if Look.title_font else get_theme_default_font()
	_question = game.Markup.parse(game.config.word).text
	_prompt.width = 748
	_prompt.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	for px in range(Look.scaled(36),11,-1):
		_prompt.clear()
		_prompt.add_string(_question,_font,px)
		if _prompt.get_size().y <= 98:
			break
	_title = game.ctx.content.term("word_title").to_upper()
	_correct = game.ctx.content.term("word_solved").to_upper()
	_linger = clampf(game.ctx.setting("letter_fade"),0,2)
	_maximum = clampf(game.ctx.setting("lens_radius"),90,900)
	_wave_width = clampf(game.ctx.setting("wave_width"),40,640)
	_wave_period = maxf(1,game.ctx.setting("wave_period"))
	var who: String = game.ctx.player()
	var status: String = game.ctx.state().data.status.get(who,"")
	var backdrop := TextureRect.new()
	backdrop.texture = Portraits.new(game.ctx.content).picture(who,"insight",status)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	backdrop.size = size
	_shader.shader = preload("search.gdshader")
	var ratio := backdrop.texture.get_size().aspect()
	_shader.set_shader_parameter("aspect",ratio/size.aspect())
	_shader.set_shader_parameter("light_color",Look.focus)
	_shader.set_shader_parameter("half_width",_wave_width/2)
	backdrop.material = _shader
	add_child(backdrop)
	backdrop.show_behind_parent = true


func advance(delta: float, focusing: bool, calm: bool) -> void:
	_age += delta
	message_time = maxf(0,message_time-delta)
	_calm = calm
	# A sweep traverses the board, then leaves the field dark between passes.
	var lead := 0.0 if game._can_transition() else 0.85
	var phase := fmod(maxf(0,_age-lead),_wave_period)
	var travel := minf(4.8,_wave_period*0.75)
	_beam = lerpf(-_wave_width,size.x+_wave_width,phase/travel) if not calm else -_wave_width
	if focusing:
		_spent += delta
		# Fast initial growth, followed by diminishing returns on longer holds.
		var charge := _maximum * (1-exp(-_spent*0.94))
		_radius = _maximum if calm else maxf(_radius,charge)
	else:
		_spent = 0
		_radius = 0 if calm else move_toward(_radius,0,delta*_maximum*2.3)
	# Only the glyph retains a brief impression. The portrait stays masked.
	miss_left = maxf(0,miss_left-delta)
	for orb: Dictionary in game.flying:
		var light := light_at(orb.center)
		orb.glow = maxf(light,orb.glow-delta/_linger) if _linger > 0 else light
	if solved:
		_victory += delta
	for hit in _hits.duplicate():
		hit.t += delta
		if hit.t > 0.54:
			_hits.erase(hit)
	_shader.set_shader_parameter("radius",_radius)
	_shader.set_shader_parameter("sweep",_beam)
	queue_redraw()


func impact(center: Vector2, letter: String, slot: int, right: bool) -> void:
	if right:
		message_time = 0
	_hits.append({center = center, letter = letter, slot = slot, right = right, t = 0.0})


func _type(line: String, center: Vector2, pixels: int, color: Color, width: float, stroke := 0) -> void:
	var px := mini(pixels,int(pixels*width/maxf(1,_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x)))
	px = maxi(8,px)
	var pos := center + Vector2(-width/2,(_font.get_ascent(px)-_font.get_descent(px))/2)
	if stroke:
		draw_string_outline(_font,pos,line,HORIZONTAL_ALIGNMENT_CENTER,width,px,stroke,Color(INK,color.a))
	draw_string(_font,pos,line,HORIZONTAL_ALIGNMENT_CENTER,width,px,color)


func _slot(i: int) -> Vector2:
	var step := minf(62,900.0/maxi(game.shown.size(),1))
	return Vector2(640 + (i-(game.shown.size()-1)*0.5)*step,52)


func _strip() -> void:
	var step := minf(62,900.0/maxi(game.shown.size(),1))
	for i in game.shown.size():
		var p := _slot(i)
		var next: bool = i == game.typed.length()
		var hidden: bool = game.shown[i] == "_"
		var color: Color = Look.accent if next else Look.focus
		var tile := Rect2(p.x-step*0.45,21,step*0.9,62)
		draw_rect(tile,INK)
		draw_rect(tile,Color(color,0.24 if next or not hidden else 0.05))
		draw_rect(tile,Color(color,0.46 if hidden and not next else 1.0),false,2)
		draw_rect(Rect2(tile.position.x,80,tile.size.x,4),color)
		_type("?" if hidden else game.shown[i],p,42,color if hidden else Color.WHITE,step*0.83)
		if next:
			draw_colored_polygon(PackedVector2Array([p+Vector2(-9,37),p+Vector2(9,37),p+Vector2(0,45)]),color)


func light_at(p: Vector2) -> float:
	var wave := 1-smoothstep(_wave_width*0.12,_wave_width*0.5,absf(p.x-_beam))
	var circle := 1-smoothstep(maxf(0,_radius-16),_radius,p.distance_to(size/2)) if _radius > 0 else 0.0
	return maxf(wave,circle)


func _orb(orb: Dictionary, hot: bool) -> void:
	var p: Vector2 = orb.center
	var reveal := 1.0 if _calm else smoothstep(0.0,0.62,orb.glow)
	var color: Color = COLORS[orb.index%COLORS.size()]
	var rim := Color("51789c").lerp(color,0.19+0.81*reveal)
	var r := RADIUS
	if not _calm:
		r *= 1+minf(orb.flash,0)*3
	if r < 3:
		return
	draw_circle(p+Vector2(0,5),r+2,Color(INK,0.8))
	for i in 4:
		draw_circle(p,r+4+i*4,Color(rim,0.06*reveal))
	draw_circle(p,r,rim,true,-1,true)
	draw_circle(p,r-2,INK,true,-1,true)
	for i in 12:
		var f := i/12.0
		draw_circle(p-Vector2(5,9)*f,(r-3)*(1-0.6*f),INK.lerp(rim,0.12+0.58*f),true,-1,true)
	draw_arc(p,r-7,3.6,5.1,24,Color(Color.WHITE,0.65),2,true)
	draw_arc(p,r-5,0.6,1.8,18,rim,3,true)
	draw_circle(p+Vector2(-0.52,-0.56)*r,3,Color.WHITE)
	if reveal > 0.02 and r > 24:
		_type(orb.letter,p,52,Color(Color.WHITE,reveal),59,8)
	if hot or orb.flash > 0:
		if game.reticle.reload > 0:
			draw_arc(p,r+10,-PI/2,TAU*(1-game.reticle.reload)-PI/2,48,Color.WHITE,2,true)
		for i in 4:
			draw_arc(p,r+6,i*PI/2+0.2,i*PI/2+1.35,14,Look.accent,4,true)


func _effects() -> void:
	for hit in _hits:
		var f: float = hit.t/0.54
		var hue: Color = Look.focus if hit.right else Look.health
		var p: Vector2 = hit.center
		draw_circle(p,48 if _calm else 42+f*65,Color(hue,1-f),false,5,true)
		if _calm:
			continue
		for i in 14:
			var dir := Vector2.from_angle(i*TAU/14)
			var end := p+dir*(44+f*(87 if i%2 else 140))
			draw_line(end,end-dir*(22*(1-f)),Color(hue,1-f),4,true)
		if hit.right:
			var u := smoothstep(0,0.72,f)
			var dest := _slot(hit.slot)
			var pos := p.lerp(dest,u)-Vector2(0,70*sin(u*PI))
			draw_line(pos,pos.lerp(p,0.16),Color(hue,0.7*(1-u)),6,true)
			_type(hit.letter,pos,48,Color(Color.WHITE,1-f),64,7)


func _draw() -> void:
	var pointer: Vector2 = game.pointer()
	draw_rect(Rect2(15,15,1250,690),Color(Look.focus,0.4),false,2)
	var target: Dictionary = game.aimed_at()
	for orb in game.flying:
		_orb(orb,target.has("orb") and target.orb.index == orb.index)
	_strip()
	draw_rect(Rect2(16,594,1248,111),Color(INK,0.92))
	draw_line(Vector2(16,594),Vector2(1264,594),Look.focus,2)
	_type(_title,Vector2(228,627),24,Look.accent,375)
	_type(game._keys.text,Vector2(228,667),Look.scaled(18),Look.text_color,382)
	draw_line(Vector2(438,612),Vector2(438,686),Look.focus,3)
	if message_time > 0:
		var lines := message.split("\n")
		for i in lines.size():
			_type(lines[i],Vector2(852,649+(i-(lines.size()-1)*0.5)*37),29,Look.health if i == 0 else Color.WHITE,748)
	else:
		_prompt.draw(get_canvas_item(),Vector2(478,649-_prompt.get_size().y/2),Color.WHITE)
	_effects()
	if not game._can_transition() and not _calm and _age < 0.85 and not solved and game.typed.is_empty() and _hits.is_empty():
		var alpha := 1-smoothstep(0.55,0.85,_age)
		var y := 355.0
		draw_rect(Rect2(0,y-58,1280,116),Color(INK,alpha*0.94))
		for dy in [-58,58]:
			draw_line(Vector2(0,y+dy),Vector2(1280,y+dy),Color(Look.focus,alpha),3)
		_type(_title,Vector2(640-370*pow(maxf(0,1-_age*4),3),y),70,Color(Look.accent,alpha),1024,8)
	if solved:
		if game._can_transition():
			return
		var t := 1.0 if _calm else smoothstep(0,0.38,_victory)
		draw_rect(Rect2(0,105,1280,488),Color(INK,0.86*t))
		var center := Vector2(640,350)
		draw_circle(center,180*t,Look.focus,false,9,true)
		draw_circle(center,195*t,Look.focus,false,2,true)
		draw_rect(Rect2(0,280,1280,140),INK)
		for y in [280,420]:
			draw_line(Vector2(640-640*t,y),Vector2(640+640*t,y),Look.focus,4)
		_type(_correct,center,92,Color(Look.focus,t),950,6)
	elif target.is_empty():
		for i in 4:
			var dir := Vector2.from_angle(i*PI/2)
			draw_line(pointer+dir*12,pointer+dir*26,Look.focus,3,true)
		draw_circle(pointer,18+game.reticle.recoil*9,INK,false,5,true)
		draw_arc(pointer,18+game.reticle.recoil*9,-PI/2,TAU*(1-game.reticle.reload)-PI/2,44,Color.WHITE,2,true)
	if miss_left > 0 and not solved:
		var f := miss_left/0.26
		var r := 24.0 if _calm else 44-23*f
		draw_circle(miss_at,r,Color(Look.dim,f),false,3,true)
