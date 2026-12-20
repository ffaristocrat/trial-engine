extends Control
## Finds out how late the player hears sounds: they tap along, and the usual difference is the delay.

signal done(seconds: float)

const Look := preload("look.gd")
const Sounds := preload("../stage/sounds.gd")

const EVERY := 0.6
const TAPS := 12

var _content: RefCounted
var _sounds: Sounds
var _time := 0.0
var _next := EVERY
var _offs: Array[float] = []
var _count := Look.label("", 40, Look.accent)


func setup(content: RefCounted) -> void:
	_content = content


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Look.fill(self)
	add_child(Look.backdrop())
	Look.plate(self)
	_sounds = Sounds.new(_content)
	add_child(_sounds)
	var list := Look.column(24)
	for label: Label in [Look.label(_content.term("tap_along"), 26), _count]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(label)
	Look.centre(self, list)
	_show()


func _process(delta: float) -> void:
	_time += delta
	if _time >= _next:
		_next += EVERY
		_sounds.effect("beat")


## A tap at `_time`. The delay is how far it is from the nearest beat.
func tap() -> void:
	var off := fposmod(_time + EVERY / 2.0, EVERY) - EVERY / 2.0
	_offs.append(off)
	_show()
	if _offs.size() >= TAPS:
		done.emit(result())


## The middle of all the taps, so that one wild tap does not matter.
func result() -> float:
	var sorted := _offs.duplicate()
	sorted.sort()
	return clampf(sorted[sorted.size() / 2], 0.0, 0.3) if sorted.size() > 0 else 0.0


func _show() -> void:
	_count.text = "%d / %d" % [_offs.size(), TAPS]


func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		if event.is_action("trial_pause"):
			done.emit(-1.0)
		else:
			tap()
