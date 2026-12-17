@tool
extends RefCounted
## What is left to do before a game can be given to other people.

const Checks := preload("checks.gd")
const Translating := preload("translation.gd")


## [{ done, text }], the most important first.
static func list(content: RefCounted, checks: Checks) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var say := func(done: bool, yes: String, no: String) -> void: out.append({ done = done, text = yes if done else no })
	var mistakes := checks.errors().size()
	say.call(mistakes == 0, "The story has no mistakes", "The story has mistakes: %d. Run cli/check.gd to see them" % mistakes)
	say.call(checks.missing.is_empty(), "No picture, sound or scene is missing",
			"Missing pictures, sounds or scenes: %d. Run cli/check.gd -- --missing to list them" % checks.missing.size())
	var warnings := checks.problems.size() - mistakes
	say.call(warnings == 0, "There are no warnings", "There are warnings: %d" % warnings)
	say.call(content.game.get("game", "") != "new_game", "Saves have a folder of their own",
			"'game' in game.toml is still \"new_game\". Choose another now: changing it later loses players' saves")
	say.call(ProjectSettings.get_setting("application/config/name", "") not in ["", "New Game"], "The project has a name",
			"The project is still called \"New Game\". Change it in Project Settings > Application > Config")
	say.call(str(ProjectSettings.get_setting("application/config/icon", "")) != "", "There is an icon",
			"There is no icon. Choose one in Project Settings > Application > Config")
	var credited: bool = content.credits().size() > 0 and not str(content.credits()).contains("\"Your name\"")
	say.call(credited, "The credits name who made it",
			"credits.toml still says \"Your name\"" if content.credits().size() > 0 else "There is no credits.toml to say who made the game")
	var untitled := []
	if checks.bot != null:
		untitled = checks.bot.endings.keys().filter(func(ending: String) -> bool: return not content.strings.has(ending))
	say.call(untitled.is_empty(), "Every ending has a title", "Endings without a title in strings.toml: %s" % ", ".join(untitled))
	var presets := ConfigFile.new()
	presets.load("res://export_presets.cfg")
	say.call(presets.get_sections().size() > 0, "There are export presets", "There are no export presets. Add one in Project > Export")
	for language: String in Translating.files(content):
		var count := Translating.count(Translating.read(Translating.files(content)[language]))
		say.call(count.done == count.total, "The translation '%s' is complete" % language,
				"The translation '%s' has %d of %d texts; the rest stay in the original language" % [language, count.done, count.total])
	return out
