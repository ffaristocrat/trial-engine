extends RefCounted
## Conditions such as "chapter >= 2 and not flag.lied". They can only read state.
## Binds loosest to tightest: or, and, not, comparison, value.
static func names(src: String) -> PackedStringArray:
	var r: PackedStringArray = []
	for t in _tok(src):
		if not t in ["and", "or", "not", "true", "false", "(", ")"] and (t.unicode_at(0) > 64) and not t in r: r.append(t)
	return r
static func _tok(src: String) -> PackedStringArray:
	var re := RegEx.create_from_string("[a-z_][a-z0-9_.]*|[0-9]+|>=|<=|==|!=|[()<>]")
	var out: PackedStringArray = []
	for m in re.search_all(src): out.append(m.get_string())
	return out
static func eval(src: String, lookup: Callable) -> bool:
	var st := {t = _tok(src), i = 0}
	return bool(_or(st, lookup))
static func _peek(st) -> String: return st.t[st.i] if st.i < st.t.size() else ""
static func _or(st, l):
	var v = _and(st, l)
	while _peek(st) == "or": st.i += 1; var r = _and(st, l); v = bool(v) or bool(r)
	return v
static func _and(st, l):
	var v = _not(st, l)
	while _peek(st) == "and": st.i += 1; var r = _not(st, l); v = bool(v) and bool(r)
	return v
static func _not(st, l):
	if _peek(st) == "not": st.i += 1; return not bool(_not(st, l))
	return _cmp(st, l)
static func _cmp(st, l):
	var a = _val(st, l)
	var op := _peek(st)
	if op in [">=", "<=", "==", "!=", "<", ">"]:
		st.i += 1
		var b = _val(st, l)
		match op:
			">=": return a >= b
			"<=": return a <= b
			"==": return a == b
			"!=": return a != b
			"<": return a < b
			">": return a > b
	return a
static func _val(st, l):
	var t := _peek(st); st.i += 1
	if t == "(": var v = _or(st, l); st.i += 1; return v
	if t.is_valid_int(): return t.to_int()
	return l.call(t)
