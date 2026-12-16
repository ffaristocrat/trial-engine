@tool
extends RefCounted
## Conditions such as "chapter >= 2 and not flag.lied". They can read state but never change it.
## From loosest to tightest: or, and, not, comparison, value.

const COMPARE := [">=", "<=", "==", "!=", "<", ">"]

static var _pattern := RegEx.create_from_string("[a-zA-Z_][a-zA-Z0-9_.]*|[0-9]+|>=|<=|==|!=|[()<>]|\\S")
static var _parsed := {}


## { error, names, tree }. `names` lists what the condition reads, such as "flag.lied".
static func parse(source: String) -> Dictionary:
	if not _parsed.has(source):
		var work := { tokens = [], at = 0, error = "", names = [] }
		for found in _pattern.search_all(source):
			work.tokens.append(found.get_string())
		var tree: Array = _either(work)
		if work.error == "" and work.at < work.tokens.size():
			work.error = "unexpected '%s'" % work.tokens[work.at]
		_parsed[source] = { error = work.error, names = work.names, tree = tree }
	return _parsed[source]


## `look` gives the value of a name.
static func holds(source: String, look: Callable) -> bool:
	var parsed := parse(source)
	return parsed.error == "" and _truth(_value(parsed.tree, look))


static func _truth(value: Variant) -> bool:
	return value != null and bool(value)


static func _value(tree: Array, look: Callable) -> Variant:
	match tree[0]:
		"number":
			return tree[1]
		"name":
			return look.call(tree[1])
		"or":
			return _truth(_value(tree[1], look)) or _truth(_value(tree[2], look))
		"and":
			return _truth(_value(tree[1], look)) and _truth(_value(tree[2], look))
		"not":
			return not _truth(_value(tree[1], look))
	var a := int(_value(tree[1], look))
	var b := int(_value(tree[2], look))
	match tree[0]:
		">=": return a >= b
		"<=": return a <= b
		"==": return a == b
		"!=": return a != b
		"<": return a < b
	return a > b


static func _peek(work: Dictionary) -> String:
	return work.tokens[work.at] if work.at < work.tokens.size() else ""


static func _either(work: Dictionary) -> Array:
	var tree := _both(work)
	while _peek(work) == "or":
		work.at += 1
		tree = ["or", tree, _both(work)]
	return tree


static func _both(work: Dictionary) -> Array:
	var tree := _negated(work)
	while _peek(work) == "and":
		work.at += 1
		tree = ["and", tree, _negated(work)]
	return tree


static func _negated(work: Dictionary) -> Array:
	if _peek(work) == "not":
		work.at += 1
		return ["not", _negated(work)]
	var tree := _single(work)
	var sign := _peek(work)
	if sign in COMPARE:
		work.at += 1
		return [sign, tree, _single(work)]
	return tree


static func _single(work: Dictionary) -> Array:
	var token := _peek(work)
	work.at += 1
	if token == "(":
		var tree := _either(work)
		if _peek(work) != ")" and work.error == "":
			work.error = "a ')' is missing"
		work.at += 1
		return tree
	if token.is_valid_int():
		return ["number", token.to_int()]
	if token == "true" or token == "false":
		return ["number", 1 if token == "true" else 0]
	if token.is_valid_ascii_identifier() or (token.contains(".") and token.replace(".", "_").is_valid_ascii_identifier()):
		if not token in ["and", "or", "not"]:
			if not token in work.names:
				work.names.append(token)
			return ["name", token]
	if work.error == "":
		work.error = "a value is missing" if token == "" else "'%s' is not expected here" % token
	return ["number", 0]
