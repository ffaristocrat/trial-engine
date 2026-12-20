@tool
extends RefCounted
## Works out how a statement looks and moves. Settings go from general to specific, and each level
## changes only what it names: the engine, the game, the debate, the character, the statement.
## Marks inside the text come last, in Statement.

const Markup := preload("../stage/markup.gd")
const Motion := preload("motion.gd")
const Options := preload("../ui/options.gd")

## Paper type with an ink outline and an ink drop; weak points in orange and agreement in cyan.
const DEFAULTS := { font = "", size = 1.0, color = "#f6f0e4", target_color = "#ff8a1f", support_color = "#2fd5ec",
		outline = "#0f0d16", drop = "#0f0d16", strip = "none" }
const TIMING := { average_line = 5.0, average_syllables = 15.0, length_effect = 0.8, shortest = 2.0 }

var _content: RefCounted
var _styles := {}
var _motions := {}
var _fonts := {}
var timing := {}


func _init(content: RefCounted) -> void:
	_content = content
	var own: Dictionary = content.styles()
	_styles = Markup.STYLES.merged(own.get("style", {}), true)
	_motions = own.get("motion", {})
	timing = own.get("timing", {}).merged(TIMING)
	for name: String in own.get("font", {}):
		var path: String = content.asset(own.font[name])
		if path != "":
			_fonts[name] = load(path)


func named() -> Dictionary:
	return _styles


func font(name: String) -> Font:
	return _fonts.get(name, ThemeDB.fallback_font)


static func color(code: String) -> Color:
	return Color.TRANSPARENT if code == "none" else Color.from_string(code, Color.WHITE)


## `levels` are `style` settings, the most general first; each is a name, a table, or null.
func look(levels: Array) -> Dictionary:
	var out := DEFAULTS.duplicate()
	for level: Variant in [_styles.get("default")] + levels:
		out.merge(_open(level, _styles), true)
	out.size *= Options.now.text_size
	return out


## The same for `motion`. `side` is where it comes from if nothing says.
func motion(levels: Array, side: String) -> Dictionary:
	var changes := {}
	for level: Variant in [_motions.get("default")] + levels:
		var opened := _open(level, _motions)
		if opened.has("use"):
			# Choosing a motion replaces the parts of an earlier one, but not its angle or speed.
			for part: String in ["enter", "travel", "exit"]:
				changes.erase(part)
		changes.merge(opened, true)
	var kind: String = changes.get("use", Motion.DEFAULTS.use)
	var out := Motion.DEFAULTS.merged(Motion.STYLES.get(kind, Motion.STYLES.slide), true)
	out.from = side
	out.merge(changes, true)
	if Options.now.calm:
		# It may still cross the room or come closer, but it arrives and leaves by fading.
		out.merge({ enter = "fade", exit = "fade", by_word = false, angle = 0.0 }, true)
	return out


## A name becomes that name's settings; a table with `use` starts from that name's.
func _open(level: Variant, known: Dictionary) -> Dictionary:
	if level == null:
		return {}
	if level is String:
		level = { use = level }
	var out := {}
	if level.has("use") and known.has(level.use) and known[level.use] != level:
		out = known[level.use].duplicate()
		# A motion made from parts replaces whatever motion was chosen before it.
		if known == _motions and not out.has("use") and level.use != "default":
			out = { use = "still" }.merged(out, true)
	if level.has("use") and not known.has(level.use):
		out.use = level.use
	var rest: Dictionary = level.duplicate()
	rest.erase("use")
	out.merge(rest, true)
	return out


## Seconds that a line stays, judged by its syllables against an average line.
func time_for(text: String) -> float:
	var length: float = syllables(text) / timing.average_syllables
	return maxf(timing.average_line * lerpf(1.0, length, timing.length_effect), timing.shortest)


## A rough count from English spelling: groups of vowels, less a silent final e or ed. For a script
## without those letters, half the number of characters.
static func syllables(text: String) -> float:
	var total := 0
	var vowels := RegEx.create_from_string("[aeiouyà-æè-ïò-öø-ýÿœ]+")
	for found in RegEx.create_from_string("[a-zß-öø-ÿœ']+|[0-9]").search_all(text.to_lower()):
		var letters := found.get_string().replace("'", "")
		var count := vowels.search_all(letters).size()
		if count > 1 and letters.ends_with("e") and not letters.ends_with("le") and not letters.ends_with("ee"):
			count -= 1
		elif count > 1 and letters.ends_with("ed") and not (letters.ends_with("ted") or letters.ends_with("ded") or letters.ends_with("eed")):
			count -= 1
		total += maxi(count, 1)
	return total if total > 0 else text.length() / 2.0
