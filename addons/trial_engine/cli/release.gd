extends SceneTree
## Lists what is left to do before releasing the game, and exits with 1 if there is anything:
##   godot --headless --path . -s addons/trial_engine/cli/release.gd

const Content := preload("../content/content.gd")
const Checks := preload("../content/checks.gd")
const Release := preload("../content/release.gd")


func _initialize() -> void:
	var content := Content.new()
	content.open()
	var checks := Checks.new(content)
	checks.run()
	var left := 0
	for point in Release.list(content, checks):
		print("%s  %s" % ["done " if point.done else "TO DO", point.text])
		left += int(not point.done)
	quit(1 if left > 0 else 0)
