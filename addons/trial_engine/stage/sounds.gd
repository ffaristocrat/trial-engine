extends Node
## Plays what the data names. A sound that does not exist is simply silent.

const Tones := preload("tones.gd")

const KINDS := ["ogg", "wav", "mp3"]

var _content: RefCounted
var _players := {}


func _init(content: RefCounted) -> void:
	_content = content


func play(name: String) -> void:
	_start("sound", "audio/%s" % name)


## A short effect. The engine has a made-up one for each, until audio/<name> exists.
func effect(name: String) -> void:
	_start("effect", "audio/%s" % name)
	if not _players.effect.playing and Tones.TONES.has(name):
		_players.effect.stream = Tones.get_tone(name)
		_players.effect.play()


func voice(character: String, name: String) -> void:
	var folder: String = _content.get_named("character", character).get("voice", "voice")
	_start("voice", "characters/%s/%s/%s" % [character, folder, name])


## An empty name stops the music.
func music(name: String) -> void:
	_start("music", "audio/%s" % name)


func _start(channel: String, name: String) -> void:
	if not _players.has(channel):
		_players[channel] = AudioStreamPlayer.new()
		add_child(_players[channel])
	var player: AudioStreamPlayer = _players[channel]
	player.stop()
	for kind: String in KINDS:
		var path: String = _content.asset("%s.%s" % [name, kind])
		if path != "":
			player.stream = load(path)
			player.play()
			return
