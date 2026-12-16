extends SceneTree
## Checks a game from the command line, and exits with 1 if it has mistakes:
##   godot --headless --path . -s addons/trial_engine/cli/check.gd
##   godot --headless --path . -s addons/trial_engine/cli/check.gd -- res://other/game.toml

const Content := preload("../content/content.gd")
const Checks := preload("../content/checks.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var content := Content.new()
	content.open(args[0] if args.size() > 0 else "")
	var checks := Checks.new(content)
	checks.run()
	for problem in checks.problems:
		print(Checks.describe(problem))
	var errors := checks.errors().size()
	print("%d files, %d mistakes, %d missing pictures, sounds or scenes" % [content.files.size(), errors, checks.problems.size() - errors])
	if checks.bot != null:
		print("%d situations, endings: %s" % [checks.bot.situations, ", ".join(checks.bot.endings.keys())])
	quit(1 if errors > 0 else 0)
