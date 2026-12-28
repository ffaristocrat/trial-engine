@tool
extends RefCounted
## What has happened so far. Every change goes through `apply`, so that saves, retries and the route
## bot all see the same state. Everything is kept in one dictionary of plain values, ready to save.

const Conditions := preload("../content/conditions.gd")

const EFFECTS := ["give", "take", "set", "clear", "bond", "coins", "count", "set_count", "status", "unlock", "protagonist", "time"]
const ABSENT := ["dead", "unknown"]
const SHARED_BY_DEFAULT := ["clues", "gifts", "coins"]

var data := {}
## Set by the route bot on the state it hands to a segment's rules, and shared by every copy of it:
## { names, also, shield, hit, hit_name, strays }. `names` and `also` hold what can still be asked about from
## here on. `hit` becomes the id of the first open change that something asks about, unless it is in
## `shield`, with the name asked in `hit_name`, and `strays` collects what is asked without being expected. Rules that read the story through `holds`, `look`
## and `has_item`, and change it through `apply`, need to know none of this.
var watch: Variant = null

var _content: RefCounted

## Changes that can be left open, by id: { effects or play, changes, reads, adds, own, whose, chapter }.
## `changes` and `reads` are names as sets, `adds` those it does nothing to but add to, `own` those that each
## protagonist has for themselves, `whose` the player the change was offered to, if that matters, and
## `chapter` the chapter it was offered in, if that matters, or -1.
static var _open := {}


func _init(content: RefCounted) -> void:
	_content = content
	data = {
		protagonist = content.game.get("protagonist", ""),
		pov = "",  # whoever is played for this segment only
		chapter = 0,
		night = false,
		flags = {}, visited = {}, status = {}, unlocked = {},
		counts = {},  # numbers the story keeps, such as a clock
		difficulty = "normal",
		health = -1,  # -1 is full; only trials use it
		music = "",  # in audio/; what plays until something else is named
		met = {},  # characters who have spoken
		read = {},  # clues looked at in the handbook; the others are stamped new
		shared = {},  # kept when the protagonist changes
		own = {},  # protagonist -> what only they have
	}


func copy() -> RefCounted:
	var other: RefCounted = get_script().new(_content)
	other.data = data.duplicate(true)
	other.watch = watch
	return other


## Whoever the player is now.
func player() -> String:
	return data.pov if data.pov != "" else data.protagonist


## One kind of belonging: clues, gifts, coins, bonds, skills or level.
func belongings(kind: String) -> Dictionary:
	var shared: Array = _content.game.get("progress", {}).get("shared", SHARED_BY_DEFAULT)
	var holder: Dictionary = data.shared if kind in shared else data.own.get_or_add(player(), {})
	return holder.get_or_add(kind, {})


## Which of a character's bond events have been seen. They belong together with the bond itself.
func bond_events(character: String) -> Dictionary:
	return belongings("bonds").get_or_add("#events", {}).get_or_add(character, {})


## The next bond event that can happen with a character, or {} if there is none yet.
func next_bond_event(character: String, graph: String) -> Dictionary:
	for event: Dictionary in _content.get_named("character", character).get("bond", {}).get("event", []):
		if not bond_events(character).has(event.id):
			# They happen in order, so one that is not open yet holds back the rest.
			return event if not event.has("when") or holds(event.when, graph) else {}
	return {}


## The skills in use now.
func equipped() -> Array:
	return belongings("skills").get("#equipped", [])


## What equipped skills may cost together. It grows by a step with each trial finished.
func skill_points() -> int:
	var points: Dictionary = _content.game.get("progress", {}).get("skill_points", {})
	return points.get("start", 6) + points.get("per_trial", 2) * belongings("level").get("amount", 0)


## "dead", "unknown", or "" for someone who is here as usual. The first two are not met in rooms, and a
## marked picture takes their place in court.
func absence(character: String) -> String:
	var status: String = data.status.get(character, "")
	return status if status in ABSENT else ""


## A clue as it stands now: the last of its versions whose condition holds.
func clue_now(clue: String, graph: String) -> Dictionary:
	var out: Dictionary = _content.get_named("clue", clue).duplicate()
	for version: Dictionary in out.get("versions", []):
		if holds(version.when, graph):
			out.merge(version, true)
	return out


func has_item(name: String) -> bool:
	if watch != null:
		_asked("has." + name)
	return _has(name)


func _has(name: String) -> bool:
	return belongings("clues").has(name) or belongings("gifts").get(name, 0) > 0


func apply(effects: Dictionary) -> void:
	if watch != null and watch.hit == "" and data.has("maybe"):
		# A change that is still open cannot simply be made after this one: which came first may matter.
		var added := _added_by(effects)
		for name in names_of(effects):
			_find_open(name, true, added.has(name))
	for name: String in _list(effects.get("give", [])):
		if _content.get_named("gift", name).is_empty():
			belongings("clues")[name] = true
		else:
			belongings("gifts")[name] = belongings("gifts").get(name, 0) + 1
	for name: String in _list(effects.get("take", [])):
		belongings("clues").erase(name)
		if belongings("gifts").has(name):
			belongings("gifts")[name] -= 1
			if belongings("gifts")[name] <= 0:
				belongings("gifts").erase(name)
	for name: String in _list(effects.get("set", [])):
		data.flags[name] = true
	for name: String in _list(effects.get("clear", [])):
		data.flags.erase(name)
	# A save from before counts existed has none yet.
	var counts: Dictionary = data.get_or_add("counts", {})
	for name: String in effects.get("count", {}):
		counts[name] = counts.get(name, 0) + effects.count[name]
	for name: String in effects.get("set_count", {}):
		counts[name] = effects.set_count[name]
	for name: String in effects.get("bond", {}):
		belongings("bonds")[name] = belongings("bonds").get(name, 0) + effects.bond[name]
	if effects.has("coins"):
		belongings("coins").amount = maxi(belongings("coins").get("amount", 0) + effects.coins, 0)
	for name: String in effects.get("status", {}):
		data.status[name] = effects.status[name]
	for name: String in _list(effects.get("unlock", [])):
		data.unlocked[name] = true
	if effects.has("time"):
		data.night = effects.time == "night"
	if effects.has("protagonist"):
		data.protagonist = effects.protagonist


## Whether a condition holds. `graph` is the path of the running graph, for visited.x.
func holds(condition: String, graph: String) -> bool:
	return Conditions.holds(condition, look.bind(graph))


## The same, for a condition on which nothing depends that could be asked about later. The route bot is not
## told, so it need not tell apart the situations in which the answer differs.
func holds_unseen(condition: String, graph: String) -> bool:
	return Conditions.holds(condition, peek.bind(graph))


## For rules: whether the condition holds on which some changes may be made that are about to be given to
## `offer_change`. Each of `offered` is what that takes: [id, changes, reads]. If the condition asks about
## what those changes do, they count as not made yet. That suits a scene that can be played until it has
## been played: once it has, playing it again or not comes to the same, so the route bot need not try both.
func holds_before(condition: String, graph: String, offered: Array) -> bool:
	if watch == null:
		return holds(condition, graph)
	var shielded := []
	for change: Array in offered:
		var id: String = change[0]
		if "chapter" in change[2]:
			id += "#%d" % data.chapter
		if _is_own(change[1] + change[2]):
			id += "@" + player()
		if not watch.shield.has(id):
			watch.shield[id] = true
			shielded.append(id)
	var out := holds(condition, graph)
	for id: String in shielded:
		watch.shield.erase(id)
	return out


## The value of a name in a condition, such as "flag.lied" or "bond.mira".
func look(name: String, graph: String) -> Variant:
	if name.begins_with("has."):
		return has_item(name.get_slice(".", 1))
	if watch != null:
		var known := seen_as(name, graph)
		if known != "":
			_asked(known)
	return peek(name, graph)


## The same, without the route bot being told.
func peek(name: String, graph := "") -> Variant:
	var of := name.get_slice(".", 1)
	match name.get_slice(".", 0):
		"flag": return data.flags.has(of)
		"has": return _has(of)
		"bond": return belongings("bonds").get(of, 0)
		"count": return data.get("counts", {}).get(of, 0)
		"skill": return belongings("skills").has(of)
		"visited": return data.visited.has(graph + "/" + of)
		"chapter": return data.chapter
		"time": return data.night if of == "night" else not data.night
	return null


## What the route bot calls a name that a condition reads, or "" for one that never changes while it plays.
## visited.x depends on the graph, and the time of day is one thing whichever way it is asked.
static func seen_as(name: String, graph: String) -> String:
	match name.get_slice(".", 0):
		"flag", "has", "bond", "count", "chapter": return name
		"visited": return "visited:%s/%s" % [graph, name.get_slice(".", 1)]
		"time": return "time.night"
	return ""


## The names that effects change, as conditions would read them. What no condition can read is left out.
static func names_of(effects: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	for key: String in ["give", "take"]:
		if effects.has(key):
			for name: String in _list(effects[key]):
				out.append("has." + name)
	for key: String in ["set", "clear"]:
		if effects.has(key):
			for name: String in _list(effects[key]):
				out.append("flag." + name)
	if effects.get("bond") is Dictionary:
		for name: String in effects.bond:
			out.append("bond." + name)
	for key: String in ["count", "set_count"]:
		if effects.get(key) is Dictionary:
			for name: String in effects[key]:
				out.append("count." + name)
	if effects.has("time"):
		out.append("time.night")
	if effects.has("protagonist"):
		out.append("protagonist")
	return out


## Whether effects change anything that can still be asked about. Always true unless the route bot watches.
func shows(effects: Dictionary) -> bool:
	return watch == null or _watched(Array(names_of(effects)))


## For rules: a change the player may or may not make here, whatever else happens. While the route bot
## watches, the change is left open until something asks about it, which saves trying every combination of
## such changes. True if that was done; if not, the caller has to try the change both ways itself.
## `same` is the one given to `results`.
func offer(effects: Dictionary, same: Callable) -> bool:
	if watch == null:
		return false
	var id := _know(JSON.stringify(effects, "", true), { effects = effects, adds = _added_by(effects), chapter = -1 }, Array(names_of(effects)), [])
	if data.get("decided", {}).has(id):
		return true  # the route bot is trying this one both ways itself
	var open: Dictionary = data.get("maybe", {})
	for other: String in open:
		if other != id:
			for name: String in _open[id].changes:
				if _touches(_open[other], name, false, _open[id].adds.has(name)):
					return false  # two open changes to one thing: the order would be lost
	var made := copy()
	made.watch = null
	made.apply(effects)
	var after: String = same.call(made)
	if open.has(id):
		# Still open from earlier. One more makes no difference if making it twice reads like making it once.
		made.apply(effects)
		return same.call(made) == after
	if same.call(self) == after:
		# Nothing that can still be asked about changes, so it may as well have been made.
		data = made.data
		return true
	data.get_or_add("maybe", {})[id] = true
	return true


## The same for a change that is more than effects, such as a scene that may be played. `play` takes a
## state and `same`, and gives every state that making the change can lead to. `changes` lists the names it
## can change and `reads` those it can ask about, as State.seen_as gives them. It must depend on nothing
## else, since it is made later, when something asks. `once` says that making it twice is never different
## from making it once.
func offer_change(id: String, play: Callable, changes: Array, reads: Array, once: bool) -> bool:
	if watch == null:
		return false
	var chapter := -1
	if "chapter" in reads:
		# The chapter it may be played in is this one, whenever it is asked about.
		chapter = data.chapter
		id += "#%d" % chapter
		reads = reads.filter(func(name: String) -> bool: return name != "chapter")
	id = _know(id, { play = play, adds = {}, chapter = chapter }, changes, reads)
	if data.get("decided", {}).has(id):
		return true
	if not _watched(changes):
		return true  # nothing could tell whether it was made
	if data.get("maybe", {}).has(id):
		return once
	data.get_or_add("maybe", {})[id] = true
	return true


## For rules, once everything a segment offers has been looked at: a change that the route bot tried as not
## made so far can still be made afterwards.
func reopen() -> void:
	var decided: Dictionary = data.get("decided", {})
	for id: String in decided:
		if decided[id] == "not":
			data.get_or_add("maybe", {})[id] = true


## For the route bot: what is known about a change that was left open.
static func open_change(id: String) -> Dictionary:
	return _open[id]


## For the route bot: an open change of its own making, or with {}, one that it is done with.
static func keep_open(id: String, change: Dictionary) -> void:
	if change.is_empty():
		_open.erase(id)
	else:
		_open[id] = change


## Whether a topic has been picked, or a segment left. `key` is "graph/segment", with "/number" for a topic.
func has_visited(key: String, topic := false) -> bool:
	if watch != null:
		_asked(("pick:" if topic else "visited:") + key)
	return data.visited.has(key)


func visit(key: String, topic := false) -> void:
	if watch != null and watch.hit == "" and data.has("maybe"):
		_find_open(("pick:" if topic else "visited:") + key, true, false)
	data.visited[key] = true


func _know(id: String, change: Dictionary, changes: Array, reads: Array) -> String:
	change.changes = {}
	change.reads = {}
	change.own = {}
	for name: String in changes:
		change.changes[name] = true
	for name: String in reads:
		change.reads[name] = true
	for name: String in changes + reads:
		if _is_own([name]):
			change.own[name] = true
	change.whose = "" if change.own.is_empty() else player()
	if change.whose != "":
		id += "@" + change.whose
	_open[id] = change
	return id


## Whether any of some names is kept by each protagonist for themselves.
func _is_own(names: Array) -> bool:
	var shared: Array = _content.game.get("progress", {}).get("shared", SHARED_BY_DEFAULT)
	for name: String in names:
		if (name.begins_with("bond.") and not "bonds" in shared) or (name.begins_with("has.") and not ("clues" in shared and "gifts" in shared)):
			return true
	return false


func _watched(names: Array) -> bool:
	for name: String in names:
		if watch.names.has(name) or watch.also.has(name):
			return true
	return false


## For rules: true once something has asked about a change that is still open. The route bot will then try
## the segment again with that change decided, so nothing more need be worked out this time.
func interrupted() -> bool:
	return watch != null and watch.hit != ""


func _asked(name: String) -> void:
	if not watch.names.has(name) and not watch.also.has(name):
		watch.strays[name] = true
	if watch.hit == "" and data.has("maybe"):
		_find_open(name, false, false)


func _find_open(name: String, writing: bool, adding: bool) -> void:
	for id: String in data.maybe:
		if not watch.shield.has(id) and _touches(_open[id], name, writing, adding):
			watch.hit = id
			watch.hit_name = name
			return


## Whether reading a name, writing it or adding to it gets in the way of a change that is still open.
func _touches(change: Dictionary, name: String, writing: bool, adding: bool) -> bool:
	if not change.changes.has(name) and not (writing and change.reads.has(name)):
		return false
	if adding and change.adds.has(name) and not change.reads.has(name):
		return false  # two additions come to the same in either order
	return change.whose == "" or change.whose == player() or not change.own.has(name)


## The names that effects do nothing to but add to.
static func _added_by(effects: Dictionary) -> Dictionary:
	var out := {}
	if effects.get("bond") is Dictionary:
		for name: String in effects.bond:
			out["bond." + name] = true
	if effects.get("count") is Dictionary:
		for name: String in effects.count:
			if not (effects.get("set_count") is Dictionary and effects.set_count.has(name)):
				out["count." + name] = true
	return out


static func _list(value: Variant) -> Array:
	return value if value is Array else [value]
