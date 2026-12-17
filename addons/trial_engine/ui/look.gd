extends RefCounted
## The engine's plain default look, shared by its screens. A game replaces whole screens instead of this.

const BACK := Color(0.07, 0.075, 0.12)
const ACCENT := Color(1.0, 0.75, 0.15)


static func label(text: String, size := 22, color := Color.WHITE) -> Label:
	var out := Label.new()
	out.text = text
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	return out


static func button(text: String, pressed: Callable) -> Button:
	var out := Button.new()
	out.text = text
	out.custom_minimum_size = Vector2(340, 46)
	out.add_theme_font_size_override("font_size", 20)
	if pressed.is_valid():
		out.pressed.connect(pressed)
	return out


## Steps through the difficulties. `chosen` is told each new one.
static func difficulty_button(content: RefCounted, now: String, chosen: Callable) -> Button:
	var out := button("%s: %s" % [content.term("difficulty"), content.term(now)], Callable())
	out.set_meta("difficulty", now)
	out.pressed.connect(func() -> void:
		var names := ["gentle", "normal", "harsh"]
		var next: String = names[(names.find(out.get_meta("difficulty")) + 1) % 3]
		out.set_meta("difficulty", next)
		out.text = "%s: %s" % [content.term("difficulty"), content.term(next)]
		chosen.call(next))
	return out


static func panel(color := Color(0.04, 0.045, 0.08, 0.92), margin := 22) -> PanelContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_content_margin_all(margin)
	box.set_corner_radius_all(8)
	var out := PanelContainer.new()
	out.add_theme_stylebox_override("panel", box)
	return out


static func column(gap := 12) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.add_theme_constant_override("separation", gap)
	return out


static func fill(node: Control) -> Control:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return node


static func backdrop(color := BACK) -> ColorRect:
	var out := ColorRect.new()
	out.color = color
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill(out)
	return out


## Puts `content` in the middle of `parent`, scrolling if it is too tall.
static func centre(parent: Control, content: Control) -> void:
	var middle := CenterContainer.new()
	parent.add_child(fill(middle))
	middle.add_child(content)


## Gives the first button in a screen the focus, so that a gamepad or keyboard can use it.
static func focus_first(node: Node) -> bool:
	for child in node.get_children():
		if child is Button and child.is_visible_in_tree() and not child.disabled:
			child.grab_focus()
			return true
		if focus_first(child):
			return true
	return false


## True for the press that moves text along: click, tap, Enter, Space or the bottom face button.
static func is_advance(event: InputEvent) -> bool:
	if event.is_echo():
		return false
	if InputMap.has_action("trial_use") and event.is_action_pressed("trial_use"):
		return true
	return event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
