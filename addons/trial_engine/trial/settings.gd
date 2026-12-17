@tool
extends RefCounted
## Works out a setting: its value for the difficulty, then what equipped skills change.

const Options := preload("../ui/options.gd")

const DIFFICULTIES := ["gentle", "normal", "harsh"]


## Every setting of a segment type, with the ones all trial segments share.
static func all(content: RefCounted, type: String) -> Dictionary:
	var out: Dictionary = content.trial_settings.duplicate()
	out.merge(content.types.get(type, {}).get("definition", {}).get("settings", {}), true)
	return out


## `own` replaces the value for every difficulty, for data that names its own.
static func value(content: RefCounted, state: RefCounted, type: String, name: String, own: Variant = null) -> Variant:
	var found: Variant = own if own != null else all(content, type).get(name)
	if found is Dictionary:
		found = found.get(state.data.difficulty, found.get("normal"))
	for skill: String in state.equipped():
		var changes: Dictionary = content.get_named("skill", skill).get("change", {})
		for group: String in ["trial", type]:
			if changes.get(group, {}).has(name):
				found = change(found, changes[group][name])
	return Options.adjust(name, found)


## A change is a new value, or a table with `times`, `add` or both.
static func change(from: Variant, by: Variant) -> Variant:
	if not by is Dictionary:
		return by
	return from * by.get("times", 1) + by.get("add", 0)
