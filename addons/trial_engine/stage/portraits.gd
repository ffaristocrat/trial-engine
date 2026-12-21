extends RefCounted
## Finds a character's picture for a pose, or draws a stand-in.

const Look := preload("../ui/look.gd")

const KINDS := ["png", "webp", "svg", "jpg"]
const FRAMED := 256  # pixels along a marked picture
const HOOK := 40.0  # radius of the question mark's hook, and how far down it sits
const HOOK_HEIGHT := 92.0
const WIDTH := 220
const HEIGHT := 460

static var _marked := {}

var _content: RefCounted
var _drawn := {}


func _init(content: RefCounted) -> void:
	_content = content


## A set of sprites named after the character's status, such as `injured`, is used while it lasts.
func picture(character: String, pose: String, status := "") -> Texture2D:
	var path: String = _content.find("character", character, _content.root + "/game.toml")
	var sprites: Dictionary = _content.data(path).get("sprites", {})
	for folder: String in _folders(sprites, status if sprites.has(status) else "default"):
		for name: String in [pose, "default"]:
			for kind: String in KINDS:
				var file := "%s/%s/%s.%s" % [path.get_base_dir(), folder, name, kind]
				if ResourceLoader.exists(file):
					return load(file)
	if not _drawn.has(character):
		_drawn[character] = _draw(Color.from_string(_content.data(path).get("color", ""), Color.from_hsv(hash(character) % 100 / 100.0, 0.4, 0.7)))
	return _drawn[character]


## The picture drawn for exactly this pose, from the status's set or a set it falls back to, or null. Unlike
## `picture`, a set's default does not stand in for it.
func own(character: String, pose: String, status := "") -> Texture2D:
	var path: String = _content.find("character", character, _content.root + "/game.toml")
	var sprites: Dictionary = _content.data(path).get("sprites", {})
	for folder: String in _folders(sprites, status if sprites.has(status) else "default"):
		for kind: String in KINDS:
			var file := "%s/%s/%s.%s" % [path.get_base_dir(), folder, pose, kind]
			if ResourceLoader.exists(file):
				return load(file)
	return null


## Each scrum slot can be supplied relative to character.toml, or as a pose. A status set without that pose uses
## the set it falls back to, so an injured set with only a full figure keeps the regular scrum profiles.
func scrum_art(character: String, slot: String, status := "") -> Texture2D:
	var home: String = _content.find("character", character, _content.root + "/game.toml")
	var file: String = _content.asset(_content.data(home).get("scrum", {}).get(slot, ""), home)
	if file != "":
		return load(file)
	if slot in ["dead", "unknown"]:
		return marked(character, slot)
	return own(character, "counter" if slot == "counter" else "scrum_" + slot, status)


## The picture that stands in for someone who is "dead" or "unknown". A character's own [picture] is used
## as it is. Otherwise their portrait is framed and greyed, with a mark over it: the game's own from [mark]
## in styles.toml, or else a red cross or a question mark.
func marked(character: String, absence: String) -> Texture2D:
	var home: String = _content.find("character", character, _content.root + "/game.toml")
	var own: String = _content.asset(_content.data(home).get("picture", {}).get(absence, ""), home)
	if own != "":
		return load(own)
	var portrait := picture(character, "default", absence)
	var mark: String = _content.asset(_content.styles().get("mark", {}).get(absence, ""))
	var key := "|".join([_content.root, character, portrait.resource_path, absence, mark])
	if not _marked.has(key):
		_marked[key] = _frame(portrait.get_image(), absence, (load(mark) as Texture2D).get_image() if mark != "" else null)
	return _marked[key]


static func _frame(portrait: Image, absence: String, mark: Image) -> Texture2D:
	const EDGE := 14
	# Head and shoulders: a square from the top of the picture.
	var side := mini(portrait.get_width(), portrait.get_height())
	var face := _prepare(portrait, Rect2i((portrait.get_width() - side) / 2, 0, side, side))
	var over: Image = _prepare(mark, Rect2i(Vector2i.ZERO, mark.get_size())) if mark != null else null
	var ink := Look.back
	var paper := Look.text_color
	var out := Image.create(FRAMED, FRAMED, false, Image.FORMAT_RGBA8)
	for y in FRAMED:
		for x in FRAMED:
			var edge := mini(mini(x, y), mini(FRAMED - 1 - x, FRAMED - 1 - y))
			if edge < EDGE:
				out.set_pixel(x, y, ink if edge < EDGE - 4 else paper)
				continue
			var seen := _halftone(face, x, y, ink, paper)
			if over != null:
				seen = seen.blend(over.get_pixel(x, y))
			elif absence == "dead":
				# A pink cross, stamped from corner to corner.
				if mini(absi(x - y), absi(x + y - FRAMED)) < 15 + _wear(x, y, 5) * 4 and edge > EDGE + 8 and _wear(x, y, 3) > 0.16:
					seen = Look.health
			else:
				var off := _question_mark(Vector2(x, y) - Vector2(FRAMED / 2.0, HOOK_HEIGHT))
				if off < 21.0 and _wear(x, y, 3) > 0.14:
					seen = Look.accent if off < 14.0 else ink
			out.set_pixel(x, y, seen)
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


## The portrait as halftone: ink dots on paper, larger where it is darker, on a screen turned 45 degrees.
static func _halftone(face: Image, x: int, y: int, ink: Color, paper: Color) -> Color:
	const CELL := 6.0
	var u := (x + y) * 0.70710678
	var v := (x - y) * 0.70710678
	var cell_u := (floorf(u / CELL) + 0.5) * CELL
	var cell_v := (floorf(v / CELL) + 0.5) * CELL
	var at := Vector2i(clampi(roundi((cell_u + cell_v) * 0.70710678), 0, FRAMED - 1), clampi(roundi((cell_u - cell_v) * 0.70710678), 0, FRAMED - 1))
	var color := face.get_pixel(at.x, at.y)
	var dark := 1.0 - lerpf(0.84, color.get_luminance(), color.a)
	var radius := CELL * 0.72 * sqrt(clampf(dark, 0.0, 1.0))
	return ink if Vector2(u - cell_u, v - cell_v).length() < radius else paper


## Where a rubber stamp's ink did not take: 0 to 1 for each block of `grain` pixels.
static func _wear(x: int, y: int, grain: int) -> float:
	var n := sin(float(x / grain) * 12.9898 + float(y / grain) * 78.233) * 43758.5453
	return n - floorf(n)


static func _prepare(from: Image, part: Rect2i) -> Image:
	var out := from.duplicate() as Image
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	out = out.get_region(part)
	out.resize(FRAMED, FRAMED)
	return out


## How far a point is from the line of a question mark whose hook is centred on the origin.
static func _question_mark(at: Vector2) -> float:
	# The hook is a circle without its lower left quarter.
	var hook := absf(at.length() - HOOK)
	if at.x < 0.0 and at.y > 0.0:
		hook = minf(at.distance_to(Vector2(-HOOK, 0)), at.distance_to(Vector2(0, HOOK)))
	var stem := at.distance_to(Vector2(0, clampf(at.y, HOOK, HOOK + 18.0)))
	var dot := at.distance_to(Vector2(0, HOOK + 60.0)) - 4.0
	return minf(hook, minf(stem, dot))


## The folder of a set of sprites, then those it falls back on.
static func _folders(sprites: Dictionary, set_name: String) -> Array:
	var out := []
	var left := sprites.size() + 1
	while set_name != "" and left > 0:
		left -= 1
		var sheet: Variant = sprites.get(set_name, "art/default" if set_name == "default" else "")
		out.append(sheet if sheet is String else sheet.get("dir", ""))
		set_name = sheet.get("fallback", "") if sheet is Dictionary else ""
	return out


## A plain cut-out person.
func _draw(color: Color) -> Texture2D:
	var image := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	var line := color.darkened(0.6)
	var skin := color.lerp(Color(1.0, 0.9, 0.8), 0.75)
	for y in HEIGHT:
		# Shoulders narrow towards the bottom, with rounded corners at the top.
		var half := lerpf(82.0, 58.0, clampf((y - 160.0) / 300.0, 0.0, 1.0))
		for x in WIDTH:
			var p := Vector2(x + 0.5, y + 0.5)
			var head := p.distance_to(Vector2(110, 84)) - 64.0
			var side := absf(p.x - 110.0) - half + 30.0
			var above := 190.0 - p.y
			var body := side - 30.0 if above <= 0.0 else Vector2(maxf(side, 0.0), above).length() - 30.0
			if head < 0.0:
				var eyes := minf(p.distance_to(Vector2(88, 88)), p.distance_to(Vector2(132, 88)))
				image.set_pixel(x, y, line if head > -5.0 or eyes < 7.0 or y < 56 else skin)
			elif body < 0.0:
				image.set_pixel(x, y, line if body > -5.0 else color)
	return ImageTexture.create_from_image(image)
