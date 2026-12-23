@tool
extends RefCounted
## What has happened so far. Every change goes through `apply`, so that saves, retries and the route
## bot all see the same state. Everything is kept in one dictionary of plain values, ready to save.

const Conditions := preload("../content/conditions.gd")

const EFFECTS := ["give", "take", "set", "clear", "bond", "coins", "count", "set_count", "status", "unlock", "protagonist", "time"]
const ABSENT := ["dead", "unknown"]
const SHARED_BY_DEFAULT := ["clues", "gifts", "coins"]

var data := {}

var _content: RefCounted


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
	return belongings("clues").has(name) or belongings("gifts").get(name, 0) > 0


func apply(effects: Dictionary) -> void:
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


## The value of a name in a condition, such as "flag.lied" or "bond.mira".
func look(name: String, graph: String) -> Variant:
	var of := name.get_slice(".", 1)
	match name.get_slice(".", 0):
		"flag": return data.flags.has(of)
		"has": return has_item(of)
		"bond": return belongings("bonds").get(of, 0)
		"count": return data.get("counts", {}).get(of, 0)
		"skill": return belongings("skills").has(of)
		"visited": return data.visited.has(graph + "/" + of)
		"chapter": return data.chapter
		"time": return data.night if of == "night" else not data.night
	return null


static func _list(value: Variant) -> Array:
	return value if value is Array else [value]
