extends Node2D
## Paint behind the 3D statements, keeping their projection and hit tests intact.
const Portraits := preload("../../stage/portraits.gd")
const Look := preload("../../ui/look.gd")
const INK := Color("0c0b1b")
var faces := []
var backdrop: Texture2D
var balance := 0.5
var goal := 0.5
var pulse := 0.0
var age := 0.0
var active := false
var opening := false
var won := false
var moving := true


func install(game: Control, data: Dictionary) -> void:
	var canvas := SubViewport.new()
	canvas.size = Vector2i(1280,720)
	canvas.disable_3d = true
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	game.add_child(canvas)
	canvas.add_child(self)
	var surface := MeshInstance3D.new()
	surface.mesh = QuadMesh.new()
	surface.mesh.size = Vector2(2,2)
	surface.custom_aabb = AABB(Vector3(-2,-2,-2),Vector3(4,4,4))
	var mat := ShaderMaterial.new()
	mat.shader = preload("split.gdshader")
	mat.render_priority = 6
	mat.set_shader_parameter("painting",canvas.get_texture())
	surface.material_override = mat
	game._camera.add_child(surface)
	surface.position.z = -1
	var portraits := Portraits.new(game.ctx.content)
	var file: String = game.ctx.content.asset(data.get("backdrop",""),game.ctx.graph)
	if file != "":
		backdrop = load(file)
	for who: String in [data.opponent,game.ctx.player()]:
		var side := "right" if faces.is_empty() else "left"
		var status: String = game.ctx.state().data.status.get(who,"")
		var normal := portraits.picture(who,"default",status)
		var idle := portraits.scrum_art(who,side,status)
		var talk := portraits.scrum_art(who,side+"_speaking",status)
		var override: String = game.ctx.content.asset(data.get("challenger" if faces.is_empty() else "defender",""),game.ctx.graph)
		if override != "":
			idle = load(override)
			talk = idle
		faces.append([idle if idle else normal,talk if talk else (idle if idle else normal)])


func clash(amount: float) -> void:
	goal = clampf(goal+amount,0.33,0.67)
	pulse = signf(amount)


func _process(delta: float) -> void:
	moving = not Look.Options.now.calm and Look.response > 0
	age += delta if moving else 0.0
	balance = lerpf(balance,goal,1-exp(-delta*10)) if moving else goal
	pulse = move_toward(pulse,0,delta*3.2) if moving else 0.0
	queue_redraw()


func _draw() -> void:
	var seam := 1280*balance+32*pulse
	var slope := 44.0
	draw_rect(Rect2(0,0,1280,720),INK)
	for i in 2:
		var side := -1 if i == 0 else 1
		var color := Look.health if i == 0 else Look.focus
		var width := seam if i == 0 else 1280-seam
		var mid := Vector2(seam+side*width/2,360)
		var region := PackedVector2Array([Vector2(seam+slope,0),Vector2(640+side*640,0),Vector2(640+side*640,720),Vector2(seam-slope,720)])
		if backdrop:
			var uv := PackedVector2Array()
			for v in region:
				uv.append((v-mid)/Vector2(1500,840)+Vector2(0.5+side*0.12,0.5))
			draw_polygon(region,PackedColorArray([Color("9994ac")]),uv,backdrop)
		draw_colored_polygon(region,Color(color.darkened(0.55),0.54))
		var speaking := (active or opening) if i == 0 else pulse < 0 or won
		var tex: Texture2D = faces[i][int(speaking)]
		var height := 660+sin(age*2.4+i*PI)*5+absf(pulse)*42
		if opening or won:
			height += 100
		var extent := tex.get_size()*height/tex.get_height()
		var center := Vector2(mid.x+side*(52+maxf(0,side*-pulse)*50),height*0.5+102)
		var origin := center-extent*0.5
		var square := PackedVector2Array([origin,origin+Vector2(extent.x,0),origin+extent,origin+Vector2(0,extent.y)])
		for part in Geometry2D.intersect_polygons(region,square):
			var uv := PackedVector2Array()
			for v in part:
				var coord := (v-origin)/extent
				if tex is AtlasTexture:
					coord = (tex.region.position + coord*tex.region.size)/tex.atlas.get_size()
				uv.append(coord)
			draw_polygon(part,PackedColorArray([Color.WHITE if speaking else Color("bdbacf")]),uv,tex.atlas if tex is AtlasTexture else tex)
		draw_colored_polygon(region,Color(color,0.12))
	if Look.graphics:
		for j in 54:
			var dir := Vector2.RIGHT.rotated(j*2.4)
			var start := 0.68+fmod(age*0.52+j*0.732,0.46)
			var ray := dir*Vector2(720,440)
			draw_line(Vector2(640,360)+ray*start,Vector2(640,360)+ray*(start+0.18),Color(Color.WHITE,0.13),1+j%3,true)
	draw_set_transform(Vector2(seam,360),atan(slope/360))
	draw_line(Vector2(0,-370),Vector2(0,370),INK,14,true)
	draw_line(Vector2(0,-370),Vector2(0,370),Look.accent,3,true)
	for j in range(-10,11):
		var y := j*40+fmod(age*23,40)
		draw_polyline(PackedVector2Array([Vector2(0,y-19),Vector2(10,y),Vector2(0,y+19),Vector2(-10,y),Vector2(0,y-19)]),Look.accent,2,true)
	draw_set_transform(Vector2.ZERO)
