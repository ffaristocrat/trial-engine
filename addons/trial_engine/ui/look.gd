extends RefCounted
## The look that all the engine's screens share. A game changes it in theme.toml, or replaces whole screens.

const Options := preload("options.gd")
const ActionButton := preload("action_button.gd")

const COLORS := { back = "#10111b", accent = "#ffce38", text = "#ffffff", dim = "#bfbfd9", panel = "#101120f5",
		button = "#242638", button_text = "#ffffff", outline = "#000000", health = "#f25966", focus = "#66ccff" }

static var back := Color(COLORS.back)
static var accent := Color(COLORS.accent)
static var text_color := Color(COLORS.text)
static var dim := Color(COLORS.dim)
static var panel_color := Color(COLORS.panel)
static var outline_color := Color(COLORS.outline)
static var health := Color(COLORS.health)
static var focus := Color(COLORS.focus)
static var corner := 3
static var border := 0
static var title_font: Font  # null for the main one

static var transitions := true
static var graphics := true
static var response := 0.16
static var button_height := 48
static var button_size := 20
static var title_size := 56
static var dialogue_fov := 17

static var _first_font: Font  # Godot's own, before any game changed it


## Takes on a game's look. It becomes the default for everything on screen, including scenes of the game's own.
static func use(content: RefCounted) -> void:
	var theme: Dictionary = content.theme()
	var ui: Dictionary = theme.get("interface", {})
	transitions = ui.get("transitions", true)
	graphics = ui.get("graphics", true)
	response = ui.get("response_ms", 160) / 1000.0 if ui.get("motion", true) else 0.0
	button_height = ui.get("button_height", 48)
	button_size = ui.get("button_size", 20)
	dialogue_fov = ui.get("dialogue_fov", 17)
	title_size = ui.get("title_size", 56)
	var colors := {}
	for name: String in COLORS:
		colors[name] = Color.from_string(theme.get("color", {}).get(name, COLORS[name]), Color(COLORS[name]))
	back = colors.back
	accent = colors.accent
	text_color = colors.text
	dim = colors.dim
	panel_color = colors.panel
	outline_color = colors.outline
	health = colors.health
	focus = colors.focus
	corner = theme.get("shape", {}).get("corner", 3)
	border = theme.get("shape", {}).get("border", 0)
	var out := ThemeDB.get_default_theme()
	_use_fonts(content, theme.get("font", {}), out)
	for type: String in ["Button", "OptionButton"]:
		out.set_stylebox("normal", type, _surface(colors.button))
		out.set_stylebox("hover", type, _surface(colors.button.lerp(accent, 0.22)))
		out.set_stylebox("pressed", type, _surface(colors.button.darkened(0.35)))
		out.set_stylebox("disabled", type, _box(Color(colors.button, colors.button.a * 0.45), 12))
		out.set_stylebox("hover_pressed", type, out.get_stylebox("pressed", type))
		var ring := _box(Color(accent, 0.09), 12)
		ring.border_color = accent
		ring.set_border_width_all(2)
		out.set_stylebox("focus", type, ring)
		for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			out.set_color(state, type, colors.button_text)
		out.set_color("font_disabled_color", type, Color(colors.button_text, 0.45))
		if graphics:
			ring.bg_color = accent
			ring.border_color = back
			ring.set_border_width_all(1)
			out.set_color("font_focus_color", type, back)
			out.set_color("font_hover_color", type, back)
			out.set_color("font_pressed_color", type, back)
			out.set_color("font_hover_pressed_color", type, back)
			out.set_stylebox("hover", type, _surface(accent.lightened(0.16)))
			out.set_stylebox("pressed", type, _surface(accent.lerp(back, 0.16)))
			out.set_stylebox("hover_pressed", type, out.get_stylebox("pressed", type))
	out.set_color("font_color", "Label", text_color)
	out.set_color("default_color", "RichTextLabel", text_color)
	var base: String = content.asset(theme.get("base", ""))
	if base != "":
		out.merge_with(load(base))


static func _use_fonts(content: RefCounted, names: Dictionary, theme: Theme) -> void:
	if _first_font == null:
		_first_font = ThemeDB.fallback_font
	var fonts := {}
	for name: String in ["main", "title"]:
		var path: String = content.asset(names.get(name, ""))
		fonts[name] = load(path) if path != "" else null
	var main: Font = fonts.main if fonts.main != null else _first_font
	var others: Array[Font] = []
	for name: String in names.get("others", []):
		var path: String = content.asset(name)
		if path != "":
			others.append(load(path))
	if others.size() > 0:
		main = main.duplicate()
		main.fallbacks = others
	if fonts.title != null and others.size() > 0:
		fonts.title = fonts.title.duplicate()
		fonts.title.fallbacks = others
	title_font = fonts.title
	if title_font == null and fonts.main == null and graphics:
		var display := FontVariation.new()
		display.base_font = main
		display.variation_embolden = 0.65
		display.variation_transform = Transform2D(Vector2(0.94, 0), Vector2(-0.10, 1), Vector2.ZERO)
		title_font = display
	ThemeDB.fallback_font = main
	theme.default_font = main


static func _surface(color: Color) -> StyleBoxFlat:
	var box := _box(color, 12)
	if graphics:
		box.content_margin_left = 19
		box.content_margin_right = 19
		box.shadow_color = Color(outline_color, 0.42)
		box.shadow_offset = Vector2(0, 3)
		box.shadow_size = 1
	return box


static func _box(color: Color, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_content_margin_all(margin)
	box.content_margin_top = margin * 0.5
	box.content_margin_bottom = margin * 0.5
	box.set_corner_radius_all(corner)
	box.set_border_width_all(border)
	box.border_color = accent
	return box


## A text size after the player's own choice.
static func scaled(size: int) -> int:
	return roundi(size * Options.now.text_size)


## Gives everything already on screen the text size the player has just chosen.
static func resize(node: Node) -> void:
	if node.has_meta("text_size"):
		for part: String in ["normal_font_size", "italics_font_size"] if node is RichTextLabel else ["font_size"]:
			node.add_theme_font_size_override(part, scaled(node.get_meta("text_size")))
	for child in node.get_children():
		resize(child)


static func label(text: String, size := 22, color := text_color) -> Label:
	var out := Label.new()
	out.text = text
	out.set_meta("text_size", size)
	out.add_theme_font_size_override("font_size", scaled(size))
	out.add_theme_color_override("font_color", color)
	return out


## Small labels that must remain legible over a moving 3D scene.
static func chip(words: Label, solid := false) -> void:
	if not graphics:
		outline(words, 8)
		return
	var box := _box(accent if solid else panel_color, 12)
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	box.set_corner_radius_all(mini(3, corner))
	box.border_width_left = 4
	words.add_theme_stylebox_override("normal", box)
	words.add_theme_constant_override("outline_size", 0)
	words.add_theme_color_override("font_color", back if solid else text_color)


## A heading, in the game's title font.
static func title(text: String, size := 36) -> Label:
	var out := label(text, size, accent)
	if title_font != null:
		out.add_theme_font_override("font", title_font)
	return out


## Makes text readable over any picture.
static func outline(label: Label, width: int) -> void:
	label.add_theme_color_override("font_outline_color", outline_color)
	label.add_theme_constant_override("outline_size", width)


static func button(text: String, pressed: Callable) -> Button:
	var out: Button
	if graphics:
		var action := ActionButton.new()
		action.ink = accent
		action.active_ink = back
		action.duration = response
		out = action
	else:
		out = Button.new()
	out.text = text
	out.custom_minimum_size = Vector2(340, button_height)
	out.set_meta("text_size", button_size)
	out.add_theme_font_size_override("font_size", scaled(button_size))
	if pressed.is_valid():
		out.pressed.connect(pressed)
	return out


## Keep the active page distinct from keyboard focus as it moves into the list.
static func select_tab(tab: Button, selected: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		if selected:
			var box := _surface(accent)
			if state.contains("pressed"):
				box.bg_color = accent.lerp(back, 0.16)
			tab.add_theme_stylebox_override(state, box)
		else:
			tab.remove_theme_stylebox_override(state)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		if selected:
			tab.add_theme_color_override(state, back)
		else:
			tab.remove_theme_color_override(state)
	if tab is ActionButton:
		tab.ink = back if selected else accent
		tab.queue_redraw()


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


static func panel(color := panel_color, margin := 22) -> PanelContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_content_margin_all(margin)
	box.set_corner_radius_all(corner)
	box.set_border_width_all(border)
	box.border_color = accent
	if graphics and margin > 0:
		box.border_width_top = maxi(border, 3)
		box.shadow_color = Color(outline_color, 0.45)
		box.shadow_size = 10
		box.shadow_offset = Vector2(0, 5)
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


static func plate(parent: Control, side := "", picture := false) -> void:
	if graphics:
		var art := preload("plate.gd").new()
		art.side = side
		art.picture = picture
		parent.add_child(fill(art))


static func reveal(node: Control, delay := 0.0) -> void:
	if Options.now.calm or response == 0:
		return
	node.modulate.a = 0.0
	node.create_tween().tween_property(node, "modulate:a", 1.0, response).set_delay(delay)


static func backdrop(color := back) -> ColorRect:
	var out := ColorRect.new()
	out.color = color
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill(out)
	return out


## Puts `content` in the middle of `parent`, scrolling if it is too tall.
static func centre(parent: Control, content: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	parent.add_child(fill(scroll))
	var middle := CenterContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(middle)
	middle.add_child(content)
	return scroll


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
