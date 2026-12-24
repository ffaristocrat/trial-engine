extends SceneTree
## Checks a game from the command line, and exits with 1 if it has mistakes:
##   godot --headless --path . -s addons/trial_engine/cli/check.gd
##   godot --headless --path . -s addons/trial_engine/cli/check.gd -- res://other/game.toml
## Add `-- --missing` to list the pictures, sounds and scenes that do not exist yet.

const Content := preload("../content/content.gd")
const Checks := preload("../content/checks.gd")


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var list_missing := args.has("--missing")
	args.erase("--missing")
	var content := Content.new()
	content.open(args[0] if args.size() > 0 else "")
	var checks := Checks.new(content)
	checks.run()
	for problem in checks.problems:
		print(Checks.describe(problem))
	if list_missing:
		for path: String in checks.missing:
			var need: Dictionary = checks.missing[path]
			print("missing  %s  (uses: %d, first in %s:%d)" % [path, need.uses, need.file.trim_prefix(content.root + "/"), need.line])
	var errors := checks.errors().size()
	print("%d files, mistakes: %d, missing pictures, sounds or scenes: %d" % [content.files.size(), errors, checks.missing.size()])
	if checks.bot != null and not checks.bot.ran_out:
		print("%d situations, endings: %s" % [checks.bot.situations, ", ".join(checks.bot.endings.keys())])
	quit(1 if errors > 0 else 0)
