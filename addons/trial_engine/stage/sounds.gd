extends Node
## Plays what the data names. A sound that does not exist is simply silent.

const Options := preload("../ui/options.gd")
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


## Says a line, and gives how many seconds it lasts: 0 if there is no such file or voices are off, so
## that the text keeps its own timing. People who talk over each other need a `lane` each.
func voice(character: String, name: String, lane := 0) -> float:
	var folder: String = _content.get_named("character", character).get("voice", "voice")
	var stream := _start("voice%d" % lane if lane > 0 else "voice", "characters/%s/%s/%s" % [character, folder, name])
	return stream.get_length() if stream != null and Options.now.voices > 0.0 else 0.0


## How many seconds a voice lasts, without saying it: 0 if there is no such file or voices are off.
func voice_length(character: String, name: String) -> float:
	var folder: String = _content.get_named("character", character).get("voice", "voice")
	for kind: String in KINDS:
		var path: String = _content.asset("characters/%s/%s/%s.%s" % [character, folder, name, kind])
		if path != "":
			return load(path).get_length() if Options.now.voices > 0.0 else 0.0
	return 0.0


## Bring the voice under the pointer forward without restarting its clip.
func mix_lane(lane: int, gain_db: float, delta: float) -> void:
	var key := "voice%d" % lane if lane > 0 else "voice"
	if _players.has(key):
		var player: AudioStreamPlayer = _players[key]
		player.volume_db = move_toward(player.volume_db, gain_db, delta * 90.0)


func hush_lane(lane: int) -> void:
	var key := "voice%d" % lane if lane > 0 else "voice"
	if _players.has(key):
		_players[key].stop()


## Stops every voice, as when a line is skipped.
func hush() -> void:
	for channel: String in _players:
		if channel.begins_with("voice"):
			_players[channel].stop()


func _start(channel: String, name: String) -> AudioStream:
	if not _players.has(channel):
		_players[channel] = AudioStreamPlayer.new()
		_players[channel].bus = "Voices" if channel.begins_with("voice") else "Sounds"
		add_child(_players[channel])
	var player: AudioStreamPlayer = _players[channel]
	player.stop()
	for kind: String in KINDS:
		var path: String = _content.asset("%s.%s" % [name, kind])
		if path != "":
			player.stream = load(path)
			player.play()
			return player.stream
	return null
