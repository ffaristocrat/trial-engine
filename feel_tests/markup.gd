extends RefCounted
## Reads the marks inside a line of text:
##   [a]...[/a]                  a target phrase; any name that is not a style
##   [big]...[/big]              a named text style
##   [size=1.4] [color=red] [font=poster]    one setting, closed by [/size] and so on
##   [[                          a plain [
## Marks can be nested. Where two set the same thing, the inner one wins.

const SETTINGS := ["size", "color", "font"]


## Gives the plain text, its spans ({ from, to, style } in order, outermost first; a target's span has
## `target` instead of `style`) and any errors.
static func parse(source: String, styles: Dictionary) -> Dictionary:
	var text := ""
	var spans: Array[Dictionary] = []
	var open: Array[Dictionary] = []
	var errors: Array[String] = []
	var at := 0
	for found in RegEx.create_from_string("\\[\\[|\\[(/?)([a-z0-9_]+)(?:=([^\\]]+))?\\]").search_all(source):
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
			elif styles.has(tag):
				span.style = styles[tag]
			else:
				span.target = tag
			spans.append(span)
			open.append(span)
	text += source.substr(at)
	for span in open:
		errors.append("[%s] is never closed" % span.tag)
		span.to = text.length()
	return { text = text, spans = spans, errors = errors }
