extends Node
## The music. It belongs to the story rather than to one segment, so it carries on from one to the next
## until something else is asked for. A change fades the old piece out under the new one.

const FADE := 1.2  # seconds
const SILENT := -50.0  # decibels

var playing := ""  # its name in audio/, or "" for none

var _content: RefCounted
var _now: AudioStreamPlayer


func use(content: RefCounted) -> void:
	_content = content


## An empty name, or one that does not exist yet, is silence.
func play(name: String) -> void:
	if name == playing:
		return
	playing = name
	if _now != null:
		var old := _now
		var out := create_tween()
		out.tween_property(old, "volume_db", SILENT, FADE)
		out.tween_callback(old.queue_free)
		_now = null
	var path := ""
	for kind: String in ["ogg", "wav", "mp3"]:
		path = _content.asset("audio/%s.%s" % [name, kind]) if path == "" and name != "" else path
	if path == "":
		return
	_now = AudioStreamPlayer.new()
	_now.bus = "Music"
	_now.stream = load(path)
	add_child(_now)
	# Music goes round again, whatever its import settings say.
	_now.finished.connect(_now.play)
	_now.volume_db = SILENT
	_now.play()
	create_tween().tween_property(_now, "volume_db", 0.0, FADE * 0.5)
