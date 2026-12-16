extends RefCounted
## Looks to compare in the aiming test. Each list's names are what the tuning panel shows.

## Typefaces already on this Mac, so nothing is copied into the repository. They only show the
## kind of lettering; the one chosen needs an openly licensed match before it can ship.
const FONTS := [
	["Plain (Godot)", ""],
	["Heavy", "Arial Black"],
	["Condensed", "Avenir Next Condensed"],
	["Poster", "Impact"],
	["Geometric", "Futura"],
	["Rounded", "Arial Rounded MT Bold"],
	["Slab", "Rockwell"],
	["Typewriter", "American Typewriter"],
	["Serif", "Georgia"],
	["Marker", "Marker Felt"],
]

const SIZES := ["All the same", "Big phrase", "Key words", "Growing", "Shrinking", "Uneven"]

## name, text, marked phrase, outline. The speaker's colour replaces CLEAR.
const COLORS := [
	["White + gold", Color.WHITE, Color(1.0, 0.75, 0.15), Color.BLACK],
	["White + cyan", Color.WHITE, Color(0.25, 0.9, 1.0), Color(0.02, 0.05, 0.2)],
	["White + red", Color.WHITE, Color(1.0, 0.25, 0.25), Color.BLACK],
	["Cream + orange", Color(1.0, 0.94, 0.8), Color(1.0, 0.5, 0.1), Color(0.2, 0.06, 0.02)],
	["Pale blue + pink", Color(0.8, 0.9, 1.0), Color(1.0, 0.35, 0.7), Color(0.1, 0.03, 0.2)],
	["Black + red", Color(0.05, 0.05, 0.08), Color(0.8, 0.0, 0.05), Color.WHITE],
	["Speaker + gold", Color.TRANSPARENT, Color(1.0, 0.8, 0.2), Color.BLACK],
	["Speaker + white", Color.TRANSPARENT, Color.WHITE, Color.BLACK],
]

## A strip behind each line of text.
const STRIPS := [
	["None", Color.TRANSPARENT],
	["Dark", Color(0.02, 0.02, 0.05, 0.75)],
	["Light", Color(0.95, 0.95, 0.92, 0.85)],
	["Red", Color(0.6, 0.03, 0.08, 0.85)],
	["Blue", Color(0.05, 0.15, 0.5, 0.85)],
]

## name, wall, floor
const ROOMS := [
	["Night blue", Color(0.25, 0.27, 0.4), Color(0.3, 0.23, 0.22)],
	["Dark red", Color(0.42, 0.12, 0.14), Color(0.2, 0.15, 0.15)],
	["Green", Color(0.12, 0.32, 0.26), Color(0.25, 0.2, 0.15)],
	["Purple", Color(0.34, 0.17, 0.44), Color(0.16, 0.14, 0.22)],
	["Wood", Color(0.45, 0.3, 0.18), Color(0.25, 0.16, 0.1)],
	["Pale", Color(0.75, 0.76, 0.8), Color(0.5, 0.48, 0.46)],
	["Near black", Color(0.06, 0.06, 0.08), Color(0.1, 0.1, 0.12)],
]

## Text styles that marks can name: [shout]...[/shout]. A style may set size, color and font.
const TEXT_STYLES := {
	big = { size = 1.4 },
	small = { size = 0.7 },
	shout = { size = 1.5, font = "Poster" },
	whisper = { size = 0.75, font = "Serif", color = "#a9b8d8" },
	cold = { color = "#7fd8ff" },
}

const SMALL_WORDS := ["a", "an", "and", "at", "but", "by", "for", "from", "had", "i", "if", "in", "is", "it",
		"my", "of", "on", "or", "so", "that", "the", "then", "to", "was", "were", "when", "with", "you"]


static func names(list: Array) -> Array:
	return list.map(func(entry: Variant) -> String: return entry[0] if entry is Array else str(entry))


static var _loaded := {}


static func font(index: int) -> Font:
	if FONTS[index][1] == "":
		return ThemeDB.fallback_font
	if _loaded.has(index):
		return _loaded[index]
	var found := SystemFont.new()
	found.font_names = [FONTS[index][1]]
	found.font_weight = 700
	_loaded[index] = found
	return found


static func font_named(title: String) -> Font:
	for i in FONTS.size():
		if FONTS[i][0].to_lower() == title.to_lower():
			return font(i)
	push_warning("No lettering is called '%s'" % title)
	return font(0)


## A colour name such as "red", or a code such as "#ff8800".
static func color(code: String) -> Color:
	var found := Color.from_string(code, Color.TRANSPARENT)
	if found == Color.TRANSPARENT:
		push_warning("No colour is called '%s'" % code)
		return Color.WHITE
	return found


## How big one word is next to the normal size. `amount` is 0 for no difference, 1 for a clear one.
static func word_scale(mode: int, amount: float, word: String, place: float, marked: bool) -> float:
	var bare := word.to_lower().strip_edges().rstrip(".,!?").lstrip("\"")
	var change := 0.0
	match mode:
		1:
			change = 0.4 if marked else -0.1
		2:
			change = -0.25 if bare in SMALL_WORDS else 0.2 + (0.15 if marked else 0.0)
		3:
			change = lerpf(-0.3, 0.45, place)
		4:
			change = lerpf(0.45, -0.3, place)
		5:
			# Looks random, but a word keeps its size each time it is shown.
			change = (hash(bare) % 100) / 100.0 * 0.7 - 0.3
	return maxf(1.0 + change * amount, 0.4)


## A rough count from the spelling: groups of vowels, less a silent final e or ed. English only.
static func syllables(text: String) -> int:
	var total := 0
	var word := RegEx.create_from_string("[a-z']+|[0-9]")
	var vowels := RegEx.create_from_string("[aeiouy]+")
	for found in word.search_all(text.to_lower()):
		var letters := found.get_string().replace("'", "")
		var count := vowels.search_all(letters).size()
		if count > 1 and letters.ends_with("e") and not letters.ends_with("le") and not letters.ends_with("ee"):
			count -= 1
		elif count > 1 and letters.ends_with("ed") and not (letters.ends_with("ted") or letters.ends_with("ded") or letters.ends_with("eed")):
			count -= 1
		total += maxi(count, 1)
	return total
