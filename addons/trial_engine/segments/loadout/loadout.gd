extends Segment
## Picks the skills to use. Each has a cost, and together they may not cost more than the player's skill points.

const Look := preload("../../ui/look.gd")

var _ctx: SegmentContext
var _points := Look.label("", 22)
var _list := Look.column(10)


func begin(_config: Dictionary, ctx: SegmentContext) -> void:
	_ctx = ctx
	add_child(Look.backdrop())
	Look.plate(self)
	var whole := Look.column(16)
	whole.add_child(Look.title(ctx.content.term("skills"), 36))
	Look.chip(_points)
	whole.add_child(_points)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	whole.add_child(scroll)
	var ready := Look.button(ctx.content.term("start_trial"), func() -> void: finished.emit("done", {}))
	whole.add_child(ready)
	add_child(Look.fill(whole))
	whole.offset_left = 160
	whole.offset_right = -160
	whole.offset_top = 40
	whole.offset_bottom = -40
	_show()
	ready.grab_focus()


## Skills the player has, and those they could learn.
func on_offer() -> Array:
	var owned: Dictionary = _ctx.state().belongings("skills")
	return _ctx.content.names("skill").filter(func(name: String) -> bool:
		return owned.has(name) or _ctx.content.get_named("skill", name).has("price"))


func cost_in_use() -> int:
	var total := 0
	for name: String in _ctx.state().equipped():
		total += _skill(name).cost
	return total


## "" if a skill can be used now, or why not.
func why_not(name: String) -> String:
	for other: String in _ctx.state().equipped():
		if other in _skill(name).get("excludes", []) or name in _skill(other).get("excludes", []):
			return "%s: %s" % [_ctx.content.term("excludes"), _skill(other).name]
	if cost_in_use() + _skill(name).cost > _ctx.state().skill_points():
		return _ctx.content.term("too_costly")
	return ""


func toggle(name: String) -> void:
	var skills: Dictionary = _ctx.state().belongings("skills")
	var used: Array = skills.get("#equipped", []).duplicate()
	if name in used:
		used.erase(name)
	elif why_not(name) == "":
		used.append(name)
	skills["#equipped"] = used
	_show()


func can_buy(name: String) -> bool:
	var price: Dictionary = _skill(name).get("price", {})
	return price.keys().all(func(kind: String) -> bool:
		return _ctx.state().belongings(kind).get("amount", 0) >= price[kind])


func buy(name: String) -> void:
	if not can_buy(name) or _ctx.state().belongings("skills").has(name):
		return
	var price: Dictionary = _skill(name).price
	for kind: String in price:
		_ctx.state().belongings(kind).amount -= price[kind]
	_ctx.state().belongings("skills")[name] = true
	_show()


func _skill(name: String) -> Dictionary:
	return _ctx.content.get_named("skill", name)


func _show() -> void:
	var state: RefCounted = _ctx.state()
	var content := _ctx.content
	_points.text = "%s: %d / %d     %s: %d" % [content.term("skill_points"), cost_in_use(), state.skill_points(),
			content.term("bond_points"), state.belongings("bond_points").get("amount", 0)]
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for name: String in on_offer():
		var skill := _skill(name)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var words := Look.column(2)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_child(Look.label("%s  (%d)" % [skill.name, skill.cost], 22, Look.accent if name in state.equipped() else Look.text_color))
		var description := Look.label(skill.get("text", ""), 18, Look.dim)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(description)
		row.add_child(words)
		var button: Button
		if not state.belongings("skills").has(name):
			var price := ", ".join(skill.price.keys().map(func(kind: String) -> String: return "%d %s" % [skill.price[kind], content.term(kind)]))
			button = Look.button("%s: %s" % [content.term("buy"), price], buy.bind(name))
			button.disabled = not can_buy(name)
		elif name in state.equipped():
			button = Look.button(content.term("unequip"), toggle.bind(name))
		else:
			var reason := why_not(name)
			button = Look.button(content.term("equip") if reason == "" else reason, toggle.bind(name))
			button.disabled = reason != ""
		row.add_child(button)
		var card := Look.panel(Look.panel_color, 16)
		card.add_child(row)
		_list.add_child(card)
	if _list.get_child_count() == 0:
		_list.add_child(Look.label(content.term("nothing_yet"), 20))
