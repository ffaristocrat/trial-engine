extends SceneTree
## Checks the sample case, walks every route, then plants mistakes and makes sure each one is caught.
## Run from the repository root: godot --headless --path docs/prototype -s run_checks.gd

const Checks := preload("story_checks.gd")

## What went wrong, the file it is in, the text to replace, and what it becomes.
const MISTAKES := [
	["required clue removed", "chapter.toml", "\"chime_log\", \"library_key\"]", "\"chime_log\"]"],
	["typo in a route", "trial.toml", "= \"cover_story\"                #", "= \"cover_stroy\"                #"],
	["typo in a flag", "trial.toml", "not flag.knew_it_was_jammed", "not flag.knew_it_was_jamed"],
	["debate outcome not handled", "trial.toml", "on.sabotage = { to = \"questions\", set = \"knew_it_was_jammed\" }\n", ""],
	["loop with no way out", "trial.toml", "on.named_cass = \"reconstruction\"", "on.named_cass = \"wrong_person\""],
	["lie with a clue the debate lacks", "time_of_death.toml", "lie.chime_log =", "lie.chime_logs ="],
	["target not marked in the text", "time_of_death.toml", "The hands were [a]jammed with something[/a].", "The hands were jammed with something."],
	["segment name used twice", "trial.toml", "[segment.lie_exposed]", "[segment.opening]"],
	["file setting at the bottom", "trial.toml", "end = \"wrong_verdict\"", "end = \"wrong_verdict\"\nroom = \"courtroom_2\""],
	["comma forgotten between lines", "library_clock.toml", "nine exactly.\" },", "nine exactly.\" }"],
	["closing quote forgotten", "trial.toml", "\"Who stopped the clock?\"", "\"Who stopped the clock?"],
	["text without quotes", "trial.toml", "pov = \"jonas\"", "pov = jonas"],
	["colon instead of =", "trial.toml", "pov = \"jonas\"", "pov: \"jonas\""],
	["closing bracket forgotten", "library_clock.toml", "	{ give = \"stopped_clock\" },\n]", "	{ give = \"stopped_clock\" },"],
	["choice without its branch", "library_clock.toml", "\"leave_it\"]", "\"leave\"]"],
]

func _init() -> void:
	var c := Checks.new()
	c.read("res://sample")
	c.check()
	c.walk("campaign")
	print("%d files read, %d problems" % [c.files.size(), c.problems.size()])
	for p in c.problems: print("  ", p)
	for g in c.graphs:
		var total: int = c.files[c.graphs[g]].data.segment.size()
		var seen: int = c.reached.keys().filter(func(k): return k.begins_with(g + "/")).size()
		var endings := {}
		for e in c.routes[g].values(): endings[e] = endings.get(e, 0) + 1
		print("%s: %d of %d segments reached, %d routes %s" % [g, seen, total, c.routes[g].size(), endings])
	var missed := 0
	print("\nPlanted mistakes:")
	for m in MISTAKES:
		var b := Checks.new()
		b.read("res://sample", {m[1]: [m[2], m[3]]})
		var broken := b.problems.size() > 0
		if not broken:
			b.check()
			b.walk("campaign")
		if b.problems.is_empty(): missed += 1
		print("  %-34s %s" % [m[0], b.problems[0] if b.problems.size() > 0 else "NOT CAUGHT"])
	print("%d planted, %d missed" % [MISTAKES.size(), missed])
	quit(1 if missed > 0 or c.problems.size() > 0 else 0)
