extends Node
## Plays what the data names. A sound that does not exist is simply silent.

const KINDS := ["ogg", "wav", "mp3"]

var _content: RefCounted
var _players := {}


func _init(content: RefCounted) -> void:
	_content = content


func play(name: String) -> void:
	_start("sound", "audio/%s" % name)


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
