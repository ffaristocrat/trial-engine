extends "../../trial/question.gd"
## Points at a place in a picture. The picture is a Godot scene whose named nodes are the places, so
## nobody types coordinates. Without it, the places are listed instead.

const Reticle := preload("../../trial/reticle.gd")

var _picture: Control
var _reticle: Reticle


func build(into: Control) -> void:
	var path: String = ctx.content.asset(config.get("picture", ""), ctx.graph)
	if path == "":
		var entries: Array = config.answers.keys().map(func(place: String) -> Array: return [place.capitalize(), submit.bind(place)])
		entries.append([ctx.content.term("somewhere_else"), submit.bind("")])
		list_buttons(into, entries)
		return
	_picture = load(path).instantiate()
	var frame := CenterContainer.new()
	into.add_child(Look.fill(frame))
	frame.add_child(_picture)
	# The picture only marks where things are; clicks are read here.
	for part: Control in [_picture] + _picture.find_children("*", "Control", true, false):
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle = Reticle.new()
	add_child(Look.fill(_reticle))
	_reticle.at = get_viewport_rect().size / 2.0


## The named place under a point on the screen, or "". Later nodes lie on top of earlier ones.
func place_at(point: Vector2) -> String:
	var places := _picture.find_children("*", "Control", true, false)
	places.reverse()
	for place: Control in places:
		if place.name in config.answers and place.get_global_rect().has_point(point):
			return place.name
	for place: Control in places:
		if place.get_global_rect().has_point(point):
			return place.name
	return ""


func tick(delta: float) -> void:
	if _reticle != null:
		_reticle.advance(delta, size)


func _unhandled_input(event: InputEvent) -> void:
	if _reticle == null or _over:
		return
	if event is InputEventMouseMotion:
		_reticle.at = event.position
	elif event.is_action_pressed("trial_fire") and not event is InputEventJoypadMotion and not event.is_echo():
		get_viewport().set_input_as_handled()
		_reticle.recoil = 1.0
		submit(place_at(_reticle.at))
