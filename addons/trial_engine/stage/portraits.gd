extends RefCounted
## Finds a character's picture for a pose, or draws a stand-in.

const KINDS := ["png", "webp", "svg", "jpg"]
const WIDTH := 220
const HEIGHT := 460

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
