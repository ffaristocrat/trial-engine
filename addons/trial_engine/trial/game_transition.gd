extends Control
## Runs above a suspended game: a minigame's title card as it starts, and the cut-in when it is solved.
## All drawing is in the same 1280 x 720 space. Both are bands at the house slant, in flat inks with paper
## speed lines and halftone tone. They never run for players who asked for less movement: those get the
## game's banner instead, which is still.
signal cleared

const Look := preload("../ui/look.gd")
const Portraits := preload("../stage/portraits.gd")
const Sounds := preload("../stage/sounds.gd")
## Each minigame's term for its title, and its inks by name in the palette. A second ink is the other side.
const TITLES := {
	crossfire = ["crossfire_title", ["target", "health"]],
	debate = ["debate_title", ["target"]],
	duel = ["duel_title", ["health"]],
	team_debate = ["team_debate_title", ["focus", "health"]],
	blocks = ["blocks_title", ["noise"]],
	drive = ["drive_title", ["focus"]],
	word = ["word_title", ["accent"]],
	rhythm = ["rhythm_title", ["health", "accent"]],
	reconstruct = ["comic_title", ["accent"]],
}
## The ink of a solution's cut-in, by what it meant: rebut, agree, lie. Anything else is solved, in yellow.
const MEANINGS := { weak = "target", support = "support", lie = "noise" }
const BAND := 240.0  # a third of the screen

var elapsed := 0.0
var duration := 1.58
var mode: String
var caption: String
var meaning := ""
var closing := false
var title: String
var subtitle: String
var inks: Array[Color] = []  # the first is the card's own; a second is the other side
var face: Texture2D
var logo: Texture2D
var font: Font
var custom_font := false


func setup(ctx: SegmentContext, game: String, won: bool, result: String, means := "") -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	z_index = 200
	closing = won
	mode = game
	caption = result
	meaning = means
	custom_font = ctx.content.theme().get("font", {}).has("title")
	font = Look.title_font if Look.title_font else get_theme_default_font()
	for name: String in TITLES[game][1]:
		inks.append(Look.ink(name))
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


## The ink of the cut-in band.
func band_ink() -> Color:
	return Look.ink(MEANINGS.get(meaning, "accent"))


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
			path = "res://addons/trial_engine/ui/logos/%s.%s" % [game, "svg" if game == "crossfire" else "png"]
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
	draw_rect(Rect2(0,0,1280,720), Color(Look.back, strength * (0.49 if closing else 0.76)))
	if closing:
		_solve(scale_to_view, arrive, leave)
		# Meet the next screen's shutter in solid ink instead of flashing the old HUD.
		if mode != "reconstruct" and elapsed > duration - 0.2:
			draw_set_transform(Vector2.ZERO,0,scale_to_view)
			draw_rect(Rect2(0,0,1280,720), Color(Look.back, smoothstep(duration-0.20,duration-0.05,elapsed)))
	else:
		_opening(scale_to_view, arrive, leave)


## A band at the slant through `center`, `height` high, in one ink or split between two. Drawn in band
## space: x along the band, y across it. Leaves that transform in place.
func _band(view: Vector2, center: Vector2, height: float, colors: Array[Color], squash := 1.0) -> void:
	draw_set_transform(center * view, -Look.SLANT, view * Vector2(1, squash))
	var half := height / 2.0
	if colors.size() > 1:
		draw_rect(Rect2(-1100, -half, 2200, half), colors[0])
		draw_rect(Rect2(-1100, 0, 2200, half), colors[1])
		draw_rect(Rect2(-1100, -Look.RULE / 2.0, 2200, Look.RULE), Look.text_color)
	else:
		draw_rect(Rect2(-1100, -half, 2200, height), colors[0])
	# Tone at the edges in halftone dots, then ink keylines.
	for edge: int in [-1, 1]:
		var strip := Rect2(-1100, -half if edge < 0 else half - 44, 2200, 44)
		Look.halftone(self, strip, Color(Look.back, 0.55), 11.0, 0.0 if edge > 0 else 0.85, 0.85 if edge > 0 else 0.0, Vector2.DOWN)
		draw_rect(Rect2(-1100, edge * half - 3, 2200, 6), Look.back)


## Paper speed lines along the band, streaming the same way as the band moves in.
func _speed_lines(height: float, count: int, seed_from: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_from
	for i in count:
		var y := rng.randf_range(-height * 0.42, height * 0.42)
		var length := rng.randf_range(60, 420)
		var x := fmod(rng.randf() * 2400 + elapsed * rng.randf_range(900, 1700), 2400) - 1200
		draw_rect(Rect2(-x, y, length, rng.randf_range(1.5, 4.0)), Color(Look.text_color, rng.randf_range(0.5, 0.95)))


func _opening(view: Vector2, arrive: float, leave: float) -> void:
	var t := elapsed / duration
	# The band runs in from the right while the logo arrives; both leave to the left.
	var slide := (1 - arrive - leave) * 1490
	var slam := sin(PI * smoothstep(0.12,0.38,elapsed))
	var flare := 1.0 - smoothstep(0.17,0.55,elapsed)
	var zoom := 1.0 + 0.055 * t + 0.12 * slam
	var center := Vector2(640, 328)
	_band(view, center + Vector2(slide * 0.6, 0), BAND, inks)
	_speed_lines(BAND, 34, 143)
	if logo:
		# Allow for overshoot, keep the whole silhouette and reserve space for the cue.
		var dimensions := logo.get_size()
		var fit := minf(1030.0 / dimensions.x, 410.0 / dimensions.y)
		var extent := dimensions * fit
		var pivot := Vector2(640 + slide, 328)
		draw_set_transform(pivot * view, -0.035 * slam, view * zoom)
		var bounds := Rect2(-extent/2,extent)
		# A hard ink drop, as if printed a little off register.
		draw_texture_rect(logo, Rect2(bounds.position + Vector2(10,12),extent), false, Look.back)
		draw_texture_rect(logo, bounds, false)
		center.y = 328 + extent.y * 0.54 + 47
	else:
		_lettering(view, center + Vector2(slide,-32), zoom, flare)
		center.y = 545
	# Stagger the announcement so the whole wordmark reads before and after it.
	var ribbon := smoothstep(0.19,0.37,elapsed) - smoothstep(duration-0.42,duration-0.25,elapsed)
	if ribbon < 0.08 or subtitle.is_empty():
		return
	draw_set_transform(center * view, -Look.SLANT, view * Vector2(1,ribbon))
	draw_rect(Rect2(-660,-24,1320,48),Look.back)
	for side: int in [-1,1]:
		var tint: Color = inks[1] if inks.size() > 1 and side == 1 else inks[0]
		draw_rect(Rect2(-660, side * 24 - (Look.RULE if side > 0 else 0), 1320, Look.RULE), tint)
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
	_center("  ".join(subtitle.to_upper().split("")),30,880,Look.text_color)


## Live type for a minigame without title art: paper letters with an ink outline and a drop in the
## minigame's ink.
func _lettering(view: Vector2, center: Vector2, zoom: float, flare: float) -> void:
	var words := title.to_upper()
	var width := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,172).x
	var stretch := Vector2(minf(1.1,1090 / maxf(width,1)),1)
	var xform := Transform2D(-Look.SLANT,stretch * zoom,0.0,center)
	draw_set_transform_matrix(Transform2D.IDENTITY.scaled(view) * xform)
	var at := Vector2(-width/2,51)
	var drop: Color = inks[1] if inks.size() > 1 else Look.back
	draw_string_outline(font,at + Vector2(12,12),words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,18,drop)
	draw_string(font,at + Vector2(12,12),words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,drop)
	draw_string_outline(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,18,Look.back)
	draw_string(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,172,Look.text_color.lerp(inks[0], flare * 0.5))


func _center(words: String, pixels: int, limit: int, color: Color) -> void:
	var width := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	pixels = clampi(floori(pixels * limit / maxf(width,1)),1,pixels)
	draw_string(font,Vector2(-limit*0.5,pixels*0.34),words,HORIZONTAL_ALIGNMENT_CENTER,limit,pixels,color)


## The cut-in: a band at the slant in the meaning's ink, paper speed lines, the protagonist's portrait on
## the right breaking out of the top edge, and the caption on the left.
func _solve(view: Vector2, arrive: float, leave: float) -> void:
	var shift := (1 - arrive - leave) * 1400
	var impact := 1.0 - smoothstep(0.13,0.39,elapsed)
	var middle := Vector2(640 + shift, 372)
	var stock := band_ink()
	_band(view, middle, BAND, [stock])
	_speed_lines(BAND, 46, 320)
	var half := BAND / 2.0
	if face:
		# In band space: the bottom of the picture is cut by the band's lower edge, the head stands above it.
		var source := face.get_size()
		var w := 560.0 + elapsed * 30 + 40 * impact
		var tall := minf(BAND + 230, source.y * w / source.x)
		var from_top := minf(source.y * 0.04, source.y - tall * source.x / w)
		var picture := Rect2(330 - w / 2 + 64 * (1 - arrive), half - tall, w, tall)
		var part := Rect2(0, from_top, source.x, tall * source.x / w)
		draw_texture_rect_region(face, Rect2(picture.position + Vector2(14, 10), picture.size), part, Look.back)
		draw_texture_rect_region(face, picture, part)
		# The band's lower keyline runs over the cut.
		draw_rect(Rect2(-1100, half - 3, 2200, 6), Look.back)
	var punch := 1 + 0.14 * impact
	var rebuttal := mode in ["debate","duel"] and caption != ""
	var words := Vector2(-300 if face else 0, 0)
	draw_set_transform(middle * view + (words * punch).rotated(-Look.SLANT) * view, -Look.SLANT, view * punch)
	var type := Look.on(stock)
	if rebuttal:
		# Preserve the authored rebuttal, support or lie instead of a second victory beat.
		var parts := caption.to_upper().split(" ",false)
		var split := floori(parts.size() * 0.5)
		if parts.size() > 1:
			draw_set_transform(middle * view + ((words + Vector2(0, -52)) * punch).rotated(-Look.SLANT) * view, -Look.SLANT, view * punch)
			_center(" ".join(parts.slice(0,split)),100,560,type)
			draw_set_transform(middle * view + ((words + Vector2(24, 58)) * punch).rotated(-Look.SLANT) * view, -Look.SLANT, view * punch)
			_center(" ".join(parts.slice(split)),100,560,type)
		else:
			_center(caption.to_upper(),130,560,type)
	elif title == "GOT IT!" and not custom_font:
		draw_set_transform(middle * view + (words * punch).rotated(-Look.SLANT) * view, -Look.SLANT, view * punch * 0.62)
		_brush(type)
	else:
		_center(title,130,560 if face else 1050,type)

	if mode == "rhythm" and caption != "":
		draw_set_transform(Vector2(640 + shift,611)*view,0,view)
		draw_rect(Rect2(-650,-35,1300,70),Look.back)
		draw_rect(Rect2(-650,-35,1300,Look.RULE),Look.accent)
		_center(caption,48,1160,Look.text_color)


# Hand-letter the default exclamation. Custom copy and fonts use the same
# impact animation with the game's own typography.
func _brush(ink: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 320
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
			path.append(Vector2(stroke[i],stroke[i+1] - 28))
		var width := 32.0 if path.size() > 3 else 25.0
		draw_polyline(path,ink,width,true)
		for i in range(1,path.size()):
			var a := path[i-1]
			var b := path[i]
			var normal := (b-a).normalized().orthogonal()
			for j in 12:
				var edge := normal * width * rng.randf_range(-0.66,0.66)
				draw_line(a+edge,b+edge+(b-a)*rng.randf_range(0.0,0.16),ink,rng.randf_range(1,4),true)
	draw_circle(Vector2(257,121),17,ink)
	for i in 36:
		var spot := Vector2(-204,16) if i%2 else Vector2(251,111)
		draw_circle(spot+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(20,77),rng.randf_range(1,5),ink)
