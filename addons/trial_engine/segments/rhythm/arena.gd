extends Control
## One performer floats across the gallery. The music drives lateral motion,
## while progress through each opponent health segment drives the camera.
const Look := preload("../../ui/look.gd")
const Portraits := preload("../../stage/portraits.gd")
const Hall := preload("hall.gd")

var hall := Hall.new()
var performer: Texture2D
var level := 0
var beat := 0.0
var finale := false
var impact := 0.0
var climb := 0.0
var fever := false
var _stages := 1
var _travel := 0.0
var _center := 0.0


func setup(ctx: SegmentContext, data: Dictionary) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	var special: String = ctx.content.asset(data.get("attack", ""), ctx.graph)
	var path: String = ctx.content.asset(data.get("performer", ""), ctx.graph)
	if special != "":
		performer = load(special)
	elif path != "":
		# Older games without a solo illustration use the sheet's standing pose.
		var still := AtlasTexture.new()
		still.atlas = load(path)
		still.region = Rect2(Vector2.ZERO, still.atlas.get_size()*0.5)
		performer = still
	else:
		performer = Portraits.new(ctx.content).picture(data.opponent, "rhythm", ctx.state().data.status.get(data.opponent, ""))
	var panels: Array[Texture2D] = []
	for entry: Dictionary in data.stage:
		var file: String = ctx.content.asset(entry.get("backdrop", ""), ctx.graph)
		panels.append(load(file) if file != "" else null)
	_stages = panels.size()
	add_child(hall)
	hall.build(panels)


func enter(index: int) -> void:
	level = index
	climb = 0.0
	impact = 0.0
	finale = false
	_center = 0.0
	beat = 0.0
	_travel = 1.0 if _stages == 1 else float(level)/(_stages-1)
	hall.travel(_travel)
	queue_redraw()


func advance(delta: float, position: float, intermission: float, hot: bool, health: float) -> void:
	beat = position
	fever = hot
	impact = maxf(0.0, impact - delta*4.5)
	climb = smoothstep(0.0,1.0,1.0-intermission/0.7) if intermission > 0 and moving() else 0.0
	if level < _stages-1 and moving():
		var earned := clampf((1.0-health)*_stages-level,0,1)
		var goal := (level + lerpf(earned*0.75,1.0,climb))/(_stages-1)
		_travel = lerpf(_travel,goal,1.0-exp(-delta*5.0))
		hall.travel(lerpf(_travel,float(level+1)/(_stages-1),climb))
	_center = move_toward(_center,1.0 if finale else 0.0,delta*4.0) if moving() else float(finale)
	queue_redraw()


func moving() -> bool:
	return not Look.Options.now.calm and Look.response > 0


func _draw() -> void:
	if not performer:
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color(Look.back,0.2))
	var active := moving()
	var count := maxf(0,beat)
	var interval := 8.0 if level == 0 else 4.0
	var leg := floori(count/interval)
	var side := float((level+leg)%2)
	var shift := smoothstep(interval-1.5,interval,fmod(count,interval))
	side = lerpf(side,1.0-side,shift) if active else 1.0
	if level < _stages-1:
		side = lerpf(side,float((level+1)%2),climb)
	var x := lerpf(0.25,0.75,side)
	if active:
		x += 0.026*sin(count*PI/2)
	x = lerpf(x,0.5,smoothstep(0,1,_center))
	var pulse := pow(1.0-fposmod(beat,1.0),3) if active else 0.0
	var height := minf(size.y*(0.79+minf(level,2)*0.035),size.x*0.51*performer.get_height()/performer.get_width())
	var width := height*performer.get_width()/performer.get_height()
	var foot := Vector2(x*size.x,size.y*0.92)
	if Look.graphics:
		var tint := Look.accent if fever else Look.focus
		draw_set_transform(foot,0,Vector2(1,0.14))
		draw_circle(Vector2.ZERO,150,Color(Look.back,0.65))
		draw_arc(Vector2.ZERO,150+pulse*10,0,TAU,72,tint,5,true)
	var kick := impact if active else 0.0
	var sway := sin(count*PI/2)*0.035 if active else 0.0
	var center := foot-Vector2(0,height*0.5+8+pulse*6)
	center.x += signf(x-0.5)*kick*14
	draw_set_transform(center,sway+kick*0.065)
	draw_texture_rect(performer,Rect2(-width/2,-height/2,width,height),false,Color.WHITE*(1.0+kick*0.25))
	draw_set_transform(Vector2.ZERO)
