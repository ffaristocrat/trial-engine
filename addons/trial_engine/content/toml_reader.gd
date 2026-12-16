@tool
extends RefCounted
## Reads TOML 1.0, except dates, which must be written as text. Stops at the first mistake,
## and remembers the line of every key so that later checks can point at it.

enum { COMMENT = 1, LONG, BASIC, LITERAL, PUNCT, WORD, OTHER, TEXT }

static var _pattern := RegEx.create_from_string(
		"(#.*)|(\"\"\"|''')|(\"(?:[^\"\\\\]|\\\\.)*\")|('[^']*')|([\\[\\]{}=,])|([A-Za-z0-9_+\\-.:]+)|(\\S)")

## The first mistake, or "" if there is none.
var error := ""
var error_line := 0
var error_column := 0
## "/segment/opening/next" -> line number
var lines := {}

var _source: PackedStringArray
var _next := 0  # index of the next line to read
var _line := 0  # number of the current line
var _kinds := PackedInt32Array()  # the tokens on this line
var _texts := PackedStringArray()
var _columns := PackedInt32Array()
var _at := 0  # the token being read
var _closed := {}  # values that cannot be added to later
var _headers := {}  # [section] -> its line
var _lists := {}  # [[section]] paths


func parse(text: String) -> Dictionary:
	error = ""
	lines = {}
	_source = text.replace("\r\n", "\n").split("\n")
	_next = 0
	_closed = {}
	_headers = {}
	_lists = {}
	var root := {}
	var table := root
	var path := ""
	while error == "" and _next_line():
		if _is_punct("["):
			var found := _header(root)
			if error != "":
				return {}
			table = found[0]
			path = found[1]
		else:
			_pair(table, path)
		if error == "" and _at < _kinds.size():
			_fail("unexpected '%s' after the value" % _texts[_at])
	return root if error == "" else {}


func _fail(message: String, line := 0, column := 0) -> void:
	if error != "":
		return
	error = message
	error_line = line if line else _line
	if column:
		error_column = column
	else:
		error_column = _columns[mini(_at, _columns.size() - 1)] if _columns.size() else 1


func _is_punct(text: String) -> bool:
	return _at < _kinds.size() and _kinds[_at] == PUNCT and _texts[_at] == text


func _add_token(kind: int, text: String, column: int) -> void:
	_kinds.append(kind)
	_texts.append(text)
	_columns.append(column)


## Splits the next line that is not blank into tokens. A triple-quoted text may take in more lines.
func _next_line() -> bool:
	while _next < _source.size():
		var rest := _source[_next]
		_next += 1
		_line = _next
		_kinds.clear()
		_texts.clear()
		_columns.clear()
		_at = 0
		var again := true
		while again:
			again = false
			for found in _pattern.search_all(rest):
				var kind := 1
				while found.get_start(kind) < 0:
					kind += 1
				if kind == COMMENT:
					break
				var column := found.get_start(kind) + 1
				if kind != LONG:
					_add_token(kind, found.get_string(kind), column)
					continue
				var quote := found.get_string(kind)
				var opened := _line
				var body := rest.substr(found.get_end(kind))
				# A line break straight after the opening quotes is not part of the text.
				if body != "" and not body.contains(quote):
					body += "\n"
				while not body.contains(quote):
					if _next >= _source.size():
						_fail("%s text is never closed" % quote, opened, column)
						return false
					body += _source[_next] + "\n"
					_next += 1
				var end := body.find(quote)
				var text := body.left(end)
				if quote == "\"\"\"":
					text = RegEx.create_from_string("\\\\[ \\t]*\\n\\s*").sub(text, "", true)
					text = _unescape(text)
				_add_token(TEXT, text, column)
				rest = body.substr(end + 3).trim_suffix("\n")
				again = true
				break
		if _kinds.size() > 0:
			return true
	return false


func _unescape(text: String) -> String:
	var out := ""
	var from := 0
	for found in RegEx.create_from_string("\\\\(u[0-9a-fA-F]{4}|U[0-9a-fA-F]{8}|.)").search_all(text):
		out += text.substr(from, found.get_start() - from)
		from = found.get_end()
		var code := found.get_string(1)
		if code.length() > 1:
			out += char(code.substr(1).hex_to_int())
		elif code in ["\"", "\\"]:
			out += code
		elif { b = "\b", t = "\t", n = "\n", f = "\f", r = "\r" }.has(code):
			out += { b = "\b", t = "\t", n = "\n", f = "\f", r = "\r" }[code]
		else:
			_fail("'\\%s' is not a TOML escape; write '\\\\' for a plain '\\'" % code)
	return out + text.substr(from)


func _key() -> PackedStringArray:
	var out: PackedStringArray = []
	while _at < _kinds.size():
		var text := _texts[_at]
		if _kinds[_at] == WORD:
			if text.contains(":"):
				_fail("use '=' instead of ':'")
				return []
			_at += 1
			var parts := text.split(".")
			if text.ends_with("."):
				out.append_array(parts.slice(0, -1))
				continue
			if text.begins_with("."):
				parts = parts.slice(1)
			out.append_array(parts)
		elif _kinds[_at] in [BASIC, LITERAL]:
			out.append(text.substr(1, text.length() - 2))
			_at += 1
		else:
			break
		if _at < _kinds.size() and _kinds[_at] == WORD and _texts[_at].begins_with("."):
			continue
		break
	if out.is_empty() or out.has(""):
		_fail("a name is expected here")
	return out


## Reads [a.b] or [[a.b]] and gives the table it opens, and that table's path.
func _header(root: Dictionary) -> Array:
	var many := _texts.size() > 1 and _texts[1] == "[" and _columns[1] == _columns[0] + 1
	_at = 2 if many else 1
	var keys := _key()
	if error != "":
		return []
	for i in (2 if many else 1):
		if not _is_punct("]"):
			_fail("this [section] name needs a closing ']'")
			return []
		_at += 1
	var table := root
	var path := ""
	for i in keys.size() - 1:
		path += "/" + keys[i]
		if not table.has(keys[i]):
			table[keys[i]] = {}
			lines[path] = _line
		var inner: Variant = table[keys[i]]
		if _lists.has(path):
			path += "/" + str(inner.size() - 1)
			inner = inner[-1]
		if not inner is Dictionary or _closed.has(path):
			_fail("'%s' already has a value" % keys[i])
			return []
		table = inner
	var last := keys[-1]
	path += "/" + last
	if many:
		if not table.has(last):
			table[last] = []
			_lists[path] = true
			lines[path] = _line
		elif not _lists.has(path):
			_fail("'%s' already has a value" % last)
			return []
		table[last].append({})
		path += "/" + str(table[last].size() - 1)
		lines[path] = _line
		return [table[last][-1], path]
	if _headers.has(path):
		_fail("[%s] appears twice; the first is on line %d" % [".".join(keys), _headers[path]])
		return []
	if table.has(last) and (not table[last] is Dictionary or _closed.has(path)):
		_fail("'%s' already has a value" % last)
		return []
	if not table.has(last):
		table[last] = {}
	_headers[path] = _line
	lines[path] = _line
	return [table[last], path]


func _pair(table: Dictionary, path: String) -> void:
	var keys := _key()
	if error != "":
		return
	if not _is_punct("="):
		_fail("'=' is missing after '%s'" % ".".join(keys))
		return
	_at += 1
	for i in keys.size() - 1:
		path += "/" + keys[i]
		if not table.has(keys[i]):
			table[keys[i]] = {}
			lines[path] = _line
		elif not table[keys[i]] is Dictionary or _closed.has(path):
			_fail("'%s' already has a value" % keys[i])
			return
		table = table[keys[i]]
	path += "/" + keys[-1]
	if table.has(keys[-1]):
		_fail("'%s' is set twice; the first is on line %d" % [keys[-1], lines.get(path, 0)])
		return
	lines[path] = _line
	var value: Variant = _value(path)
	if value is Dictionary or value is Array:
		_closed[path] = true
	table[keys[-1]] = value


func _value(path: String) -> Variant:
	if _at >= _kinds.size():
		_fail("a value is missing")
		return null
	var text := _texts[_at]
	_at += 1
	match _kinds[_at - 1]:
		BASIC:
			text = text.substr(1, text.length() - 2)
			return _unescape(text) if text.contains("\\") else text
		LITERAL:
			return text.substr(1, text.length() - 2)
		TEXT:
			return text
		WORD:
			if text == "true" or text == "false":
				return text == "true"
			var number := text.replace("_", "")
			if number.is_valid_int():
				return number.to_int()
			if number.is_valid_float():
				return number.to_float()
			_at -= 1
			_fail("text needs quotes: \"%s\"" % text)
			return null
		PUNCT:
			if text == "[":
				return _array(path)
			if text == "{":
				return _inline_table(path)
	_at -= 1
	_fail("text is not closed on this line" if text in ["\"", "'"] else "unexpected '%s'" % text)
	return null


func _array(path: String) -> Array:
	var out := []
	var opened := _line
	while error == "":
		if not _skip_to_token(opened):
			return out
		if _is_punct("]"):
			_at += 1
			return out
		var item := path + "/" + str(out.size())
		lines[item] = _line
		var section := _line > opened and _at == 0 and _texts[0] == "[" and _texts.size() > 1 and _kinds[1] == WORD
		out.append(_value(item))
		if error != "":
			if section:
				error = ""
				_fail("the '[' opened here is never closed; a new [section] starts on line %d" % _line, opened, 1)
			return out
		var ended := _line
		if not _skip_to_token(opened):
			return out
		if _is_punct(","):
			_at += 1
		elif not _is_punct("]"):
			if _line > ended:
				_fail("a comma is missing at the end of this line", ended, maxi(_source[ended - 1].length(), 1))
			else:
				_fail("a comma is missing before this")
	return out


func _skip_to_token(opened: int) -> bool:
	while _at >= _kinds.size():
		if not _next_line():
			_fail("the '[' opened here is never closed", opened, 1)
			return false
	return true


func _inline_table(path: String) -> Dictionary:
	var out := {}
	if _is_punct("}"):
		_at += 1
		return out
	while error == "":
		if _at < _kinds.size():
			_pair(out, path)
		if error != "":
			return out
		if _at >= _kinds.size():
			_fail("'{' needs a '}' on the same line")
		elif _is_punct("}"):
			_at += 1
			return out
		elif not _is_punct(","):
			_fail("a comma is missing before this")
		_at += 1
	return out
