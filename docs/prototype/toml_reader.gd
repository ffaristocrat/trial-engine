@tool
extends RefCounted
## Reads TOML 1.0 without dates. Returns its first error, and remembers the line of every key.
## Prototype: it matched Python's tomllib on every sample file.
var error := ""                   # "line:col message"
var line_of := {}                 # "/segment/opening/next" -> line number
static var _re := RegEx.create_from_string("(#.*)|(\"\"\"|''')|(\"(?:[^\"\\\\]|\\\\.)*\")|('[^']*')|([\\[\\]{}=,])|([A-Za-z0-9_+\\-.:]+)|(\\S)")
enum { COMMENT = 1, LONG, BASIC, LITERAL, PUNCT, WORD, OTHER, TEXT }
var _lines: PackedStringArray
var _i := 0                       # next line to read
var _line := 0                    # current line number
var _k := PackedInt32Array()      # kinds, texts and columns of the tokens on this line
var _s := PackedStringArray()
var _c := PackedInt32Array()
var _t := 0
var _closed := {}                 # values that can't be added to later
var _heads := {}
var _lists := {}

func parse(text: String) -> Dictionary:
	error = ""; line_of = {}; _lines = text.split("\n"); _i = 0; _closed = {}; _heads = {}; _lists = {}
	var root := {}
	var table := root
	var path := ""
	while error.is_empty() and _next_line():
		if _k[0] == PUNCT and _s[0] == "[":
			var r := _header(root)
			if not error.is_empty(): return {}
			table = r[0]; path = r[1]
		else:
			_pair(table, path)
		if error.is_empty() and _t < _k.size(): _fail("unexpected '%s' after the value" % _s[_t])
	return root if error.is_empty() else {}

func _fail(msg: String, line := 0, col := 0) -> void:
	if error.is_empty(): error = "%d:%d %s" % [line if line else _line, col if col else (_c[mini(_t, _c.size() - 1)] if _c.size() else 1), msg]

func _next_line() -> bool:
	while _i < _lines.size():
		var src := _lines[_i]
		_i += 1; _line = _i
		_k.clear(); _s.clear(); _c.clear(); _t = 0
		var again := true
		while again:
			again = false
			for m in _re.search_all(src):
				var g := 1
				while m.get_start(g) < 0: g += 1
				if g == COMMENT: break
				if g == LONG:
					var q := m.get_string(g)
					var body := src.substr(m.get_end(g))
					if body.is_empty(): body = "" ; _k.append(TEXT); _c.append(m.get_start(g) + 1)
					else: _k.append(TEXT); _c.append(m.get_start(g) + 1); body += "\n" if not body.contains(q) else ""
					var start := _line
					while not body.contains(q):
						if _i >= _lines.size(): _fail("%s text is never closed" % q, start); return false
						body += _lines[_i] + "\n"; _i += 1
					var e := body.find(q)
					_s.append(body.left(e)); src = body.substr(e + 3).trim_suffix("\n"); again = true
					break
				_k.append(g); _s.append(m.get_string(g)); _c.append(m.get_start(g) + 1)
		if _k.size() > 0: return true
	return false

func _key() -> PackedStringArray:
	var out: PackedStringArray = []
	while _t < _k.size():
		var k := _k[_t]; var s := _s[_t]
		if k == WORD:
			if s.contains(":"): _fail("use '=' instead of ':'"); return []
			var parts := s.split(".")
			_t += 1
			if s.ends_with("."): out.append_array(parts.slice(0, -1)); continue
			if s.begins_with("."): parts = parts.slice(1)
			out.append_array(parts)
		elif k == BASIC or k == LITERAL: out.append(s.substr(1, s.length() - 2)); _t += 1
		else: break
		if _t < _k.size() and _k[_t] == WORD and _s[_t].begins_with("."): continue
		break
	if out.is_empty() or out.has(""): _fail("a name is expected here")
	return out

func _header(root: Dictionary) -> Array:
	var many := _s.size() > 1 and _s[1] == "[" and _c[1] == _c[0] + 1
	_t = 2 if many else 1
	var keys := _key()
	if not error.is_empty(): return []
	for n in (2 if many else 1):
		if _t >= _k.size() or _s[_t] != "]": _fail("this [section] name needs a closing ']'"); return []
		_t += 1
	var t := root
	var path := ""
	for i in keys.size() - 1:
		path += "/" + keys[i]
		if not t.has(keys[i]): t[keys[i]] = {}; line_of[path] = _line
		var n = t[keys[i]]
		if _lists.has(path): path += "/" + str(n.size() - 1); n = n[-1]
		if not (n is Dictionary) or _closed.has(path): _fail("'%s' already has a value" % keys[i]); return []
		t = n
	var last := keys[-1]
	path += "/" + last
	if many:
		if not t.has(last): t[last] = []; _lists[path] = true; line_of[path] = _line
		elif not _lists.has(path): _fail("'%s' already has a value" % last); return []
		t[last].append({}); path += "/" + str(t[last].size() - 1)
		line_of[path] = _line
		return [t[last][-1], path]
	if _heads.has(path): _fail("[%s] appears twice; the first is on line %d" % [".".join(keys), _heads[path]]); return []
	if t.has(last) and (not (t[last] is Dictionary) or _closed.has(path)): _fail("'%s' already has a value" % last); return []
	if not t.has(last): t[last] = {}
	_heads[path] = _line; line_of[path] = _line
	return [t[last], path]

func _pair(table: Dictionary, path: String) -> void:
	var keys := _key()
	if not error.is_empty(): return
	if _t >= _k.size() or _s[_t] != "=" or _k[_t] != PUNCT: _fail("'=' is missing after '%s'" % ".".join(keys)); return
	_t += 1
	for i in keys.size() - 1:
		path += "/" + keys[i]
		if not table.has(keys[i]): table[keys[i]] = {}; line_of[path] = _line
		elif not (table[keys[i]] is Dictionary) or _closed.has(path): _fail("'%s' already has a value" % keys[i]); return
		table = table[keys[i]]
	path += "/" + keys[-1]
	if table.has(keys[-1]): _fail("'%s' is set twice; the first is on line %d" % [keys[-1], line_of[path]]); return
	line_of[path] = _line
	var v = _value(path)
	if v is Dictionary or v is Array: _closed[path] = true
	table[keys[-1]] = v

func _value(path: String) -> Variant:
	if _t >= _k.size(): _fail("a value is missing"); return null
	var s := _s[_t]
	_t += 1
	match _k[_t - 1]:
		BASIC: return s.substr(1, s.length() - 2) if not s.contains("\\") else JSON.parse_string(s)
		LITERAL: return s.substr(1, s.length() - 2)
		TEXT: return s
		WORD:
			if s == "true": return true
			if s == "false": return false
			var n := s.replace("_", "")
			if n.is_valid_int(): return n.to_int()
			if n.is_valid_float(): return n.to_float()
			_t -= 1; _fail("text needs quotes: \"%s\"" % s); return null
		PUNCT:
			if s == "[": return _array(path)
			if s == "{": return _inline(path)
	_t -= 1
	_fail("text is not closed on this line" if s == "\"" or s == "'" else "unexpected '%s'" % s)
	return null

func _array(path: String) -> Array:
	var out := []
	var opened := _line
	while error.is_empty():
		while _t >= _k.size():
			if not _next_line(): _fail("the '[' opened here is never closed", opened, 1); return out
		if _s[_t] == "]" and _k[_t] == PUNCT: _t += 1; return out
		var p := path + "/" + str(out.size())
		line_of[p] = _line
		var section := _line > opened and _t == 0 and _s[0] == "[" and _s.size() > 1 and _k[1] == WORD
		out.append(_value(p))
		if not error.is_empty():
			if section: error = ""; _fail("the '[' opened here is never closed; a new [section] starts on line %d" % _line, opened, 1)
			return out
		var ended := _line
		while _t >= _k.size():
			if not _next_line(): _fail("the '[' opened here is never closed", opened, 1); return out
		if _k[_t] == PUNCT and _s[_t] == ",": _t += 1
		elif _k[_t] != PUNCT or _s[_t] != "]":
			if _line > ended: _fail("a comma is missing at the end of this line", ended, _lines[ended - 1].length())
			else: _fail("a comma is missing before this")
	return out

func _inline(path: String) -> Dictionary:
	var out := {}
	if _t < _k.size() and _s[_t] == "}": _t += 1; return out
	while error.is_empty():
		if _t >= _k.size(): _fail("'{' needs a '}' on the same line"); return out
		_pair(out, path)
		if not error.is_empty(): return out
		if _t >= _k.size(): _fail("'{' needs a '}' on the same line"); return out
		if _s[_t] == "}": _t += 1; return out
		if _s[_t] != ",": _fail("a comma is missing before this"); return out
		_t += 1
	return out
