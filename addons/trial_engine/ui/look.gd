extends RefCounted
## The look that all the engine's screens share. A game changes it in theme.toml, or replaces whole screens.

const Options := preload("options.gd")

const COLORS := { back = "#12131f", accent = "#ffbf26", text = "#ffffff", dim = "#bfbfd9", panel = "#0a0b14eb",
		button = "#262a3d", button_text = "#ffffff", outline = "#000000", health = "#f25966", focus = "#66ccff" }

static var back := Color(COLORS.back)
static var accent := Color(COLORS.accent)
static var text_color := Color(COLORS.text)
static var dim := Color(COLORS.dim)
static var panel_color := Color(COLORS.panel)
static var outline_color := Color(COLORS.outline)
static var health := Color(COLORS.health)
static var focus := Color(COLORS.focus)
static var corner := 8
static var border := 0
static var title_font: Font  # null for the main one

static var _first_font: Font  # Godot's own, before any game changed it


## Takes on a game's look. It becomes the default for everything on screen, including scenes of the game's own.
static func use(content: RefCounted) -> void:
	var theme: Dictionary = content.theme()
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
	corner = theme.get("shape", {}).get("corner", 8)
	border = theme.get("shape", {}).get("border", 0)
	var out := ThemeDB.get_default_theme()
	_use_fonts(content, theme.get("font", {}), out)
	for type: String in ["Button", "OptionButton"]:
		out.set_stylebox("normal", type, _box(colors.button, 12))
		out.set_stylebox("hover", type, _box(colors.button.lightened(0.12), 12))
		out.set_stylebox("pressed", type, _box(colors.button.darkened(0.2), 12))
		out.set_stylebox("disabled", type, _box(Color(colors.button, colors.button.a * 0.45), 12))
		var ring := _box(Color.TRANSPARENT, 12)
		ring.set_border_width_all(3)
		ring.border_color = accent
		ring.draw_center = false
		out.set_stylebox("focus", type, ring)
		for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			out.set_color(state, type, colors.button_text)
		out.set_color("font_disabled_color", type, Color(colors.button_text, 0.45))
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
	ThemeDB.fallback_font = main
	theme.default_font = main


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
	var out := Button.new()
	out.text = text
	out.custom_minimum_size = Vector2(340, 46)
	out.set_meta("text_size", 20)
	out.add_theme_font_size_override("font_size", scaled(20))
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


static func panel(color := panel_color, margin := 22) -> PanelContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_content_margin_all(margin)
	box.set_corner_radius_all(corner)
	box.set_border_width_all(border)
	box.border_color = accent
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


static func backdrop(color := back) -> ColorRect:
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
