extends SceneTree
## Brings the translation files in the game's translations/ folder up to date with the story.
##   godot --headless --path . -s addons/trial_engine/cli/translate.gd            every language there is
##   godot --headless --path . -s addons/trial_engine/cli/translate.gd -- fr ja   these, created if new

const Content := preload("../content/content.gd")
const Translating := preload("../content/translation.gd")


func _initialize() -> void:
	var content := Content.new()
	content.open()
	if not content.problems.is_empty():
		for problem in content.problems:
			print("%s:%d  %s" % [problem.file, problem.line, problem.message])
		quit(1)
		return
	print("template.pot: %d texts" % Translating.write_template(content))
	var wanted := Array(OS.get_cmdline_user_args())
	for language: String in wanted if wanted.size() > 0 else Translating.files(content).keys():
		var done := Translating.update(content, language)
		print("%s.po: %d of %d done, %d to check, %d no longer used" % [language, done.done, done.total, done.unsure, done.old])
	quit()
