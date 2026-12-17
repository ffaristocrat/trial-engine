extends Segment
## Plays a video, or a Godot scene that ends by emitting `finished`. Shows a card if the file is missing.

const Look := preload("../../ui/look.gd")
const Markup := preload("../../stage/markup.gd")

var _subtitles: Array = []
var _time := 0.0
var _playing := false
var _over := false
var _video: VideoStreamPlayer
var _line: Label


func begin(config: Dictionary, ctx: SegmentContext) -> void:
	_subtitles = config.get("subtitles", [])
	var path: String = ctx.content.asset(config.movie, ctx.graph)
	if path == "":
		add_child(Look.backdrop(Color.BLACK))
		var card := Look.column()
		card.add_child(Look.label("%s: %s" % [ctx.content.term("missing_movie"), config.movie], 22))
		card.add_child(Look.button(ctx.content.term("next"), _finish))
		Look.centre(self, card)
		Look.focus_first(card)
		return
	var movie: Resource = load(path)
	if movie is PackedScene:
		var scene: Node = movie.instantiate()
		add_child(scene)
		if scene is Control:
			scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if scene.has_signal("finished"):
			scene.connect("finished", _finish)
	else:
		add_child(Look.backdrop(Color.BLACK))
		_video = VideoStreamPlayer.new()
		_video.stream = movie
		_video.expand = true
		_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var frame := AspectRatioContainer.new()
		frame.ratio = 16.0 / 9.0
		add_child(Look.fill(frame))
		frame.add_child(_video)
		_video.finished.connect(_finish)
		_video.play()
	_playing = true
	_line = Look.label("", 26)
	_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 40)
	_line.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.add_theme_color_override("font_outline_color", Color.BLACK)
	_line.add_theme_constant_override("outline_size", 10)
	add_child(_line)


func _process(delta: float) -> void:
	if not _playing:
		return
	_time = _video.stream_position if _video != null else _time + delta
	var showing := ""
	for subtitle: Dictionary in _subtitles:
		if _time >= subtitle.at and _time < subtitle.get("until", INF):
			showing = Markup.parse(subtitle.text).text
	_line.text = showing


func _unhandled_input(event: InputEvent) -> void:
	if _playing and Look.is_advance(event):
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if not _over:
		_over = true
		finished.emit("done", {})
