extends Segment
## Turns coins into random gifts: any gift with `machine = true`.

const Look := preload("../../ui/look.gd")

var _ctx: SegmentContext
var _price := 0
var _coins := Look.label("", 22)
var _result := Look.label("", 26)
var _try: Button


func begin(config: Dictionary, ctx: SegmentContext) -> void:
	_ctx = ctx
	_price = config.gift_machine
	add_child(Look.backdrop())
	var list := Look.column(16)
	list.add_child(Look.label(ctx.content.term("gift_machine"), 36, Look.accent))
	list.add_child(_coins)
	list.add_child(_result)
	_try = Look.button("%s (%d)" % [ctx.content.term("try_once"), _price], try_once)
	list.add_child(_try)
	list.add_child(Look.button(ctx.content.term("leave"), func() -> void: finished.emit("done", {})))
	for child in list.get_children():
		if child is Label:
			child.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Look.centre(self, list)
	_show_coins()
	Look.focus_first(list)


func prizes() -> Array:
	return _ctx.content.names("gift").filter(func(name: String) -> bool:
		return _ctx.content.get_named("gift", name).get("machine", false))


func try_once() -> void:
	if _coins_left() < _price or prizes().is_empty():
		return
	var prize: String = prizes().pick_random()
	_ctx.apply({ coins = -_price, give = prize })
	# Saved at once, so that loading cannot be used to try again.
	_ctx.checkpoint({ tried = true })
	_result.text = _ctx.content.term("you_got") % _ctx.content.get_named("gift", prize).name
	_show_coins()


func _coins_left() -> int:
	return _ctx.state().belongings("coins").get("amount", 0)


func _show_coins() -> void:
	_coins.text = "%s: %d" % [_ctx.content.term("coins"), _coins_left()]
	_try.disabled = _coins_left() < _price
	if _try.disabled:
		_try.text = _ctx.content.term("too_few_coins")
