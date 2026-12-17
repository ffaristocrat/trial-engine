extends "question.gd"
## Picks a person from everyone's portraits.

const Portraits := preload("../stage/portraits.gd")


func build(into: Control) -> void:
	var portraits := Portraits.new(ctx.content)
	var grid := HFlowContainer.new()
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	into.add_child(grid)
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.offset_left = 80
	grid.offset_right = -80
	for who: String in people():
		var button := Look.button("", choose.bind(who))
		button.set_meta("answer", who)
		button.custom_minimum_size = Vector2(170, 230)
		var face := TextureRect.new()
		face.texture = portraits.picture(who, "default", ctx.state().data.status.get(who, ""))
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(Look.fill(face))
		face.offset_top = 8
		face.offset_bottom = -38
		var name := Look.label(ctx.content.get_named("character", who).get("name", who), 16)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_child(name)
		name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name.offset_top = -32
		button.focus_entered.connect(point_at.bind(who))
		button.mouse_entered.connect(point_at.bind(who))
		grid.add_child(button)


## Everyone with a seat in the trial, the dead included: a question may well be about them.
func people() -> Array:
	var out: Array = ctx.content.names("character").filter(func(name: String) -> bool:
		return ctx.content.get_named("character", name).has("seat"))
	for answer: String in config.get("answers", {}):
		if not answer in out:
			out.append(answer)
	out.sort_custom(func(a: String, b: String) -> bool:
		return ctx.content.get_named("character", a).get("seat", 99) < ctx.content.get_named("character", b).get("seat", 99))
	return out


## The camera turns to whoever is being considered.
func point_at(who: String) -> void:
	if court != null and not _over:
		court.speak(who, "default", "steady")


func choose(who: String) -> void:
	submit(who)
