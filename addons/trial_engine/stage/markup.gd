@tool
extends RefCounted
## Marks inside a line of text: [a]target phrase[/a], [shout]named style[/shout], [size=1.4], [color=red]
## and [font=poster], each closed by [/...]. [[ is a plain [. Marks nest, and the inner one wins.

const SETTINGS := ["size", "color", "font"]
const STYLES := {
	big = { size = 1.4 },
	small = { size = 0.7 },
	shout = { size = 1.5 },
	whisper = { size = 0.75, color = "#938da3" },
	noise = { size = 0.9, color = "#d946ef" },  # what the crowd shouts over a debate
}
const BUILT_IN := {
	style = ["default", "big", "small", "shout", "whisper", "noise"],
	motion = ["default", "slide", "dash", "zoom", "spring", "spin", "drop", "rush", "still"],
	font = [],
}

static var _pattern := RegEx.create_from_string("\\[\\[|\\[(/?)([a-z0-9_]+)(?:=([^\\]]+))?\\]")


## { text, spans, errors }. Each span is { tag, from, to } with either `style` or `target`, outermost first.
## `styles` are the game's own, which may replace the built-in ones.
static func parse(source: String, styles := {}) -> Dictionary:
	var text := ""
	var spans: Array[Dictionary] = []
	var open: Array[Dictionary] = []
	var errors: Array[String] = []
	var at := 0
	for found in _pattern.search_all(source):
		text += source.substr(at, found.get_start() - at)
		at = found.get_end()
		var tag := found.get_string(2)
		if found.get_string() == "[[":
			text += "["
		elif found.get_string(1) == "/":
			if open.is_empty() or open[-1].tag != tag:
				errors.append("[/%s] does not close the mark before it" % tag)
				continue
			open.pop_back().to = text.length()
		else:
			var span := { tag = tag, from = text.length(), to = -1 }
			var setting := found.get_string(3)
			if tag in SETTINGS:
				if setting == "":
					errors.append("[%s] needs a value, such as [%s=...]" % [tag, tag])
				span.style = { tag: setting.to_float() if tag == "size" else setting }
			elif styles.has(tag) or STYLES.has(tag):
				span.style = styles.get(tag, STYLES.get(tag))
			else:
				span.target = tag
			spans.append(span)
			open.append(span)
	text += source.substr(at)
	for span in open:
		errors.append("[%s] is never closed" % span.tag)
		span.to = text.length()
	return { text = text, spans = spans, errors = errors }


## The same text with marks turned into BBCode for a RichTextLabel. `size` is the normal font size,
## and `fonts` maps names to Font files.
static func to_bbcode(source: String, styles: Dictionary, size: int, fonts := {}) -> String:
	var parsed := parse(source, styles)
	var text: String = parsed.text
	var cuts := [0, text.length()]
	for span: Dictionary in parsed.spans:
		cuts.append_array([span.from, span.to])
	cuts.sort()
	var out := ""
	for i in cuts.size() - 1:
		if cuts[i] == cuts[i + 1]:
			continue
		var scale := 1.0
		var look := {}
		for span: Dictionary in parsed.spans:
			if span.has("style") and cuts[i] >= span.from and cuts[i] < span.to:
				scale *= span.style.get("size", 1.0)
				look.merge(span.style, true)
		var piece := text.substr(cuts[i], cuts[i + 1] - cuts[i]).replace("[", "[lb]")
		if scale != 1.0:
			piece = "[font_size=%d]%s[/font_size]" % [roundi(size * scale), piece]
		if look.has("color"):
			piece = "[color=%s]%s[/color]" % [look.color, piece]
		if fonts.has(look.get("font", "")):
			piece = "[font=%s]%s[/font]" % [fonts[look.font], piece]
		out += piece
	return out
