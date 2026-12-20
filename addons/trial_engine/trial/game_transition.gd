extends Control
## Runs above a suspended game. All drawing is in the same 1280 x 720 space.
signal cleared

const Look := preload("../ui/look.gd")
const Portraits := preload("../stage/portraits.gd")
const Sounds := preload("../stage/sounds.gd")
const INK := Color("07081a")
const TITLES := {
	debate = ["debate_title", "ff497e"],
	duel = ["duel_title", "ff7044"],
	team_debate = ["team_debate_title", "27d8ff"],
	blocks = ["blocks_title", "50f7c7"],
	drive = ["drive_title", "45e6ff"],
	word = ["word_title", "9c8bff"],
	rhythm = ["rhythm_title", "ff58bf"],
	reconstruct = ["comic_title", "ffcd51"],
}

var elapsed := 0.0
var duration := 1.58
var mode: String
var caption: String
var closing := false
var title: String
var subtitle: String
var accent: Color
var face: Texture2D
var logo: Texture2D
var font: Font
var custom_font := false


func setup(ctx: SegmentContext, game: String, won: bool, result: String) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	z_index = 200
	closing = won
	mode = game
	caption = result
	custom_font = ctx.content.theme().get("font", {}).has("title")
	font = Look.title_font if Look.title_font else get_theme_default_font()
	accent = Color(TITLES[game][1])
	var audio := Sounds.new(ctx.content)
	add_child(audio)
	if closing:
		duration = 1.27 if caption != "" else 1.12
		title = ctx.content.term("game_got_it")
		var art := Portraits.new(ctx.content)
		if ctx.player() != "":
			face = art.scrum_art(ctx.player(), "counter")
			if not face:
				face = art.picture(ctx.player(), "default")
		audio.effect("game_solve")
	else:
		title = ctx.content.term(TITLES[game][0])
		logo = title_art(ctx.content, game)
		subtitle = ctx.content.term("game_start").replace("{game}", title).replace("{cue}", ctx.content.term(game + "_cue"))
		audio.effect("game_start")


## An explicit path wins, including localized art. A renamed game without
## matching art keeps its own title in the animated text treatment.
static func title_art(content: RefCounted, game: String) -> Texture2D:
	var overrides: Dictionary = content.theme().get("minigame_logos", {})
	var path := ""
	if overrides.has(game):
		path = content.asset(overrides[game])
	else:
		var key: String = TITLES[game][0]
		if content.term(key) == content.default_strings.get(key, ""):
			path = "res://addons/trial_engine/ui/logos/%s.png" % game
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return load(path) as Texture2D


func _input(event: InputEvent) -> void:
	if elapsed > 0.22 and (event.is_action_pressed("ui_accept") or event.is_action_pressed("trial_fire")):
		elapsed = maxf(elapsed, duration - 0.14)
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= duration:
		set_process_input(false)
		hide()
		queue_free()
		cleared.emit()
	else:
		queue_redraw()


func _draw() -> void:
	var scale_to_view := size / Vector2(1280,720)
	draw_set_transform(Vector2.ZERO, 0, scale_to_view)
	var arrive := 1.0 - pow(1.0 - clampf(elapsed / 0.22, 0, 1), 3)
	var leave := pow(clampf(1.0 - (duration - elapsed) / 0.2, 0, 1), 3)
	var strength := float(arrive - leave)
	draw_rect(Rect2(0,0,1280,720), Color(INK, strength * (0.49 if closing else 0.76)))
	if closing:
		_solve(scale_to_view, arrive, leave)
		# Meet the next screen's shutter in solid ink instead of flashing the old HUD.
		if mode != "reconstruct" and elapsed > duration - 0.2:
			draw_set_transform(Vector2.ZERO,0,scale_to_view)
			draw_rect(Rect2(0,0,1280,720), Color(Look.back, smoothstep(duration-0.20,duration-0.05,elapsed)))
	else:
		_opening(scale_to_view, arrive, leave)


func _opening(view: Vector2, arrive: float, leave: float) -> void:
	var t := elapsed / duration
	var center := Vector2(640,360)
	var rng := RandomNumberGenerator.new()
	rng.seed = 143
	for i in 98:
		var ray := Vector2.from_angle(i * TAU / 98)
		var start := center + ray * (180 + fmod(rng.randf() * 600 + t * 370,600))
		draw_line(start, start + ray * 350, Color(accent, rng.randf_range(0.03,0.33) * (arrive - leave)), rng.randf_range(1,4), true)
	# Ease the playfield back in while the logo accelerates off the left edge.
	var slide := (1 - arrive - leave) * 1490
	var slam := sin(PI * smoothstep(0.12,0.38,elapsed))
	var flare := 1.0 - smoothstep(0.17,0.55,elapsed)
	var zoom := 1.0 + 0.055 * t + 0.12 * slam
	if logo:
		# Allow for overshoot, keep the whole silhouette and reserve space for the cue.
		var dimensions := logo.get_size()
		var fit := minf(1030.0 / dimensions.x, 410.0 / dimensions.y)
		var extent := dimensions * fit
		var pivot := Vector2(640 + slide, 328)
		# A short burst from behind the silhouette on impact.
		var pulse := smoothstep(0.13, 0.57, elapsed)
		if pulse > 0 and pulse < 1:
			for i in 32:
				var ray := Vector2.from_angle(TAU * i / 32)
				var offset := ray * Vector2(460,152)
				var origin := pivot + offset * (0.74 + pulse * 0.62)
				var reach := ray * rng.randf_range(32,118) * (1.0 - pulse)
				draw_line(origin, origin + reach, Color(accent, sin(PI*pulse)), 4, true)
		draw_set_transform(pivot * view, -0.035 * slam, view * zoom)
		var bounds := Rect2(-extent/2,extent)
		draw_texture_rect(logo, Rect2(bounds.position + Vector2(0,14),extent), false, Color(INK,0.74))
		draw_texture_rect(logo, bounds, false)
		center.y = 328 + extent.y * 0.54 + 47
	else:
		_lettering(view, center + Vector2(slide,-32), zoom, flare)
		center.y = 545
	# Stagger the announcement so the whole wordmark reads before and after it.
	var ribbon := smoothstep(0.19,0.37,elapsed) - smoothstep(duration-0.42,duration-0.25,elapsed)
	if ribbon < 0.08 or subtitle.is_empty():
		return
	draw_set_transform(center * view,0,view * Vector2(1,ribbon))
	draw_rect(Rect2(-660,-24,1320,48),Color(INK,0.94))
	for side: int in [-1,1]:
		var tint := Color("ff497e") if mode == "team_debate" and side == -1 else accent
		draw_line(Vector2(-650,side*24),Vector2(650,side*24),tint,2)
		for j in 10:
			var x := side * (462 + j * 19)
			var alpha := 0.6 + 0.4 * cos(elapsed * 11 + j * 0.55)
			var color := Color(tint,alpha)
			match mode:
				"drive":
					draw_rect(Rect2(x,-16 if j%2 else 0,16,16),color)
				"rhythm":
					var h := 3 + 13 * absf(sin(j * 1.8 + elapsed * 6))
					draw_rect(Rect2(x,-h,10,2*h),color)
				"reconstruct", "blocks":
					draw_rect(Rect2(x,-6,12,12),color,mode == "reconstruct",2)
				"word", "debate":
					draw_circle(Vector2(x,0),6,color,mode == "debate",-1 if mode == "debate" else 2,true)
				_:
					draw_line(Vector2(x,14),Vector2(x+side*12,-14),color,6,true)
	_center("  ".join(subtitle.to_upper().split("")),30,880,Color.WHITE)


func _lettering(view: Vector2, center: Vector2, zoom: float, flare: float) -> void:
	var words := title.to_upper()
	var width := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,172).x
	var stretch := Vector2(minf(1.1,1090 / maxf(width,1)),1)
	var xform := Transform2D(-0.085,stretch * zoom,0.20,center)
	draw_set_transform_matrix(Transform2D.IDENTITY.scaled(view) * xform)
	var at := Vector2(-width/2,51)
	# Speed trails and a colored rim around the type.
	for i in 3:
		draw_string_outline(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,44-i*10,Color(accent,0.10+flare*0.11))
	draw_string_outline(font,at + Vector2(-12,11),words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,19,accent)
	draw_string_outline(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,18,INK)
	draw_string_outline(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,5,accent)
	draw_string(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,accent.lerp(Color.WHITE,0.58 + 0.42 * flare))


func _center(words: String, pixels: int, limit: int, color: Color) -> void:
	var width := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	pixels = clampi(floori(pixels * limit / maxf(width,1)),1,pixels)
	draw_string(font,Vector2(-limit*0.5,pixels*0.34),words,HORIZONTAL_ALIGNMENT_CENTER,limit,pixels,color)


func _solve(view: Vector2, arrive: float, leave: float) -> void:
	var shift := (1 - arrive - leave) * 1400
	var impact := 1.0 - smoothstep(0.13,0.39,elapsed)
	draw_set_transform(Vector2(shift,0) * view,0,view)
	var rng := RandomNumberGenerator.new()
	rng.seed = 320
	for y in range(158,564,2):
		var bright := 1.0 - absf(y - 360) / 205
		var blue := Color("058bea").lerp(Color("9df9ff"),bright * 0.86)
		draw_rect(Rect2(0,y,1280,2),blue.darkened(rng.randf()*0.09))
	for i in 82:
		var x := fmod(rng.randf()*1700 + elapsed*940,1700) - 420
		draw_rect(Rect2(x,rng.randf_range(162,558),rng.randf_range(50,470),rng.randf_range(1,4)),Color(1,1,1,0.38))
	if face:
		var source := face.get_size()
		var w := 704.0 + elapsed * 43 + 55 * impact
		var h := minf(404, source.y * w / source.x)
		draw_texture_rect_region(face,Rect2(970 - w/2 + 64 * (1 - arrive),562-h,w,h),
				Rect2(0,minf(source.y*0.185,source.y - h * source.x / w),source.x,h * source.x / w))
	for y in [158,562]:
		draw_rect(Rect2(0,y-10,1280,20),INK)
		for i in 125:
			var p := Vector2(rng.randf_range(-150,1280),y + rng.randf_range(-20,20))
			draw_line(p,p + Vector2(rng.randf_range(10,300),rng.randf_range(-9,9)),INK,rng.randf_range(1,7),true)
			if p.x < 125 or p.x > 1090:
				draw_circle(p + Vector2(0,rng.randf_range(-57,57)),rng.randf_range(1,14),INK)
	var punch := 1 + 0.14 * impact
	var rebuttal := mode in ["debate","duel"] and caption != ""
	var center := Vector2(320 if face else 640,304 if rebuttal and caption.contains(" ") else 358)
	center.x += shift
	draw_set_transform(center*view,-0.13,view*punch)
	if rebuttal:
		# Preserve the authored rebuttal, support or lie instead of a second victory beat.
		var parts := caption.to_upper().split(" ",false)
		var split := floori(parts.size() * 0.5)
		if parts.size() > 1:
			_center(" ".join(parts.slice(0,split)),125,558,INK)
			draw_set_transform((center + Vector2(14,146))*view,-0.13,view*punch)
			_center(" ".join(parts.slice(split)),125,558,INK)
		else:
			_center(caption,150,558,INK)
	elif title == "GOT IT!" and not custom_font:
		_brush(rng)
	else:
		_center(title,152,568 if face else 1050,INK)

	if mode == "rhythm" and caption != "":
		draw_set_transform(Vector2(640 + shift,611)*view,0,view)
		draw_rect(Rect2(-650,-35,1300,70),INK)
		_center(caption,48,1160,Color.WHITE)


# Hand-letter the default exclamation. Custom copy and fonts use the same
# impact animation with the game's own typography.
func _brush(rng: RandomNumberGenerator) -> void:
	var strokes := [
		[-129,-94,-155,-125,-207,-121,-243,-82,-257,-18,-253,31,-220,62,-178,49,-146,3,-142,-23,-203,-13],
		[-48,-105,-85,-83,-103,-17,-98,30,-74,54,-35,41,-7,-26,-9,-78,-30,-109,-58,-111],
		[12,-92,87,-101,161,-94], [91,-106,67,35],
		[49,82,127,74], [88,83,66,180], [22,182,104,180],
		[146,57,250,39], [193,59,173,166],
		[293,26,265,115],
	]
	for stroke: Array in strokes:
		var path := PackedVector2Array()
		for i in range(0,stroke.size(),2):
			path.append(Vector2(stroke[i],stroke[i+1]))
		var width := 32.0 if path.size() > 3 else 25.0
		draw_polyline(path,INK,width,true)
		for i in range(1,path.size()):
			var a := path[i-1]
			var b := path[i]
			var normal := (b-a).normalized().orthogonal()
			for j in 12:
				var edge := normal * width * rng.randf_range(-0.66,0.66)
				draw_line(a+edge,b+edge+(b-a)*rng.randf_range(0.0,0.16),INK,rng.randf_range(1,4),true)
	draw_circle(Vector2(257,149),17,INK)
	for i in 36:
		var spot := Vector2(-204,44) if i%2 else Vector2(251,139)
		draw_circle(spot+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(20,77),rng.randf_range(1,5),INK)
