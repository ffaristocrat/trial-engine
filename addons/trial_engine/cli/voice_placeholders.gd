extends SceneTree
## Makes stand-in voice files with the Mac's `say` command, for every spoken line that names a `voice`
## and has no file yet. Each character gets a voice of their own, and a line's pose changes the speed.
##   godot --headless --path . -s addons/trial_engine/cli/voice_placeholders.gd
##   godot --headless --path . -s addons/trial_engine/cli/voice_placeholders.gd -- --again mira=Moira
## --again makes every file again. name=Voice picks a character's voice; `say -v '?'` lists them.
## Afterwards, run `godot --headless --path . --import` so that Godot knows the new files.

const Content := preload("../content/content.gd")
const Markup := preload("../stage/markup.gd")

## Handed out in this order to characters not named on the command line.
const VOICES := ["Samantha", "Daniel", "Karen", "Moira", "Ralph", "Tessa", "Rishi", "Fred",
		"Eddy (English (UK))", "Flo (English (US))", "Reed (English (UK))", "Shelley (English (US))"]
const WORDS_A_MINUTE := 185
## How much faster or slower a pose speaks.
const POSE_SPEED := { angry = 1.2, shout = 1.25, surprised = 1.12, smug = 1.05, sad = 0.85, think = 0.9 }
const KINDS := ["ogg", "wav", "mp3"]

var _content := Content.new()
var _voices := {}
var _again := false
var _made := 0
var _kept := 0
var _failed := 0


func _initialize() -> void:
	_content.open()
	if not _content.problems.is_empty():
		for problem in _content.problems:
			print("%s:%d  %s" % [problem.file, problem.line, problem.message])
		quit(1)
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--again":
			_again = true
		elif "=" in arg:
			_voices[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var characters := _content.names("character")
	characters.sort()
	var spare := VOICES.filter(func(voice: String) -> bool: return not voice in _voices.values())
	for who: String in characters:
		if not _voices.has(who):
			_voices[who] = spare.pop_front() if spare.size() > 0 else VOICES[_voices.size() % VOICES.size()]
	for path: String in _content.files:
		var data: Dictionary = _content.files[path].data
		match _content.files[path].kind:
			"scene":
				for line: Dictionary in data.get("lines", []):
					_line(line)
				for branch: Dictionary in data.get("branch", {}).values():
					for line: Dictionary in branch.get("lines", []):
						_line(line)
			"debate":
				for statement: Dictionary in data.get("statement", []):
					_line(statement)
			"team_debate":
				for clash: Dictionary in data.get("clash", []):
					_line(clash)
					for who: String in clash.get("answer_voice", {}):
						_say(who, "default", clash.get("answer", {}).get(who, ""), clash.answer_voice[who])
			"duel":
				for round: Array in data.get("rounds", []):
					for phrase: Variant in round:
						if phrase is Dictionary:
							_say(data.opponent, "default", phrase.text, phrase.get("voice", ""))
				_say(data.opponent, "default", data.final.text, data.final.get("voice", ""))
	print("%d made, %d already there, %d failed" % [_made, _kept, _failed])
	quit(1 if _failed > 0 else 0)


func _line(line: Dictionary) -> void:
	for who: String in line:
		if _content.names("character").has(who):
			var said: Variant = line[who]
			var pose: String = said.keys()[0] if said is Dictionary else "default"
			_say(who, pose, said[pose] if said is Dictionary else said, line.get("voice", ""))
			return


func _say(who: String, pose: String, source: String, name: String) -> void:
	if name == "":
		return
	var folder: String = _content.get_named("character", who).get("voice", "voice")
	var file := _content.root.path_join("characters/%s/%s/%s" % [who, folder, name])
	if not _again and KINDS.any(func(kind: String) -> bool: return FileAccess.file_exists("%s.%s" % [file, kind])):
		_kept += 1
		return
	var text: String = Markup.parse(source, _content.styles().get("style", {})).text
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(file.get_base_dir()))
	var speed := roundi(WORDS_A_MINUTE * POSE_SPEED.get(pose, 1.0))
	var output := []
	var code := OS.execute("say", ["-v", _voices[who], "-r", str(speed), "--file-format=WAVE",
			"--data-format=LEI16@22050", "-o", ProjectSettings.globalize_path(file + ".wav"), text], output, true)
	if code != 0:
		_failed += 1
		print("%s.wav: say failed: %s" % [file, "".join(output).strip_edges()])
		return
	_made += 1
	print("%s.wav  %s  \"%s\"" % [file, _voices[who], text])
