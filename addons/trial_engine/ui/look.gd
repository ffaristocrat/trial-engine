extends RefCounted
## The look that all the engine's screens share. A game changes it in theme.toml, or replaces whole screens.
##
## The built-in look is spot-colour print: flat inks on a near-black sheet, square corners, 2 px rules, one
## 7-degree slant, halftone dots for tone, and rubber stamps for marks. No gradients and no soft shadows.

const Options := preload("options.gd")
const ActionButton := preload("action_button.gd")
const TextStyle := preload("../trial/text_style.gd")
const Markup := preload("../stage/markup.gd")

const COLORS := { back = "#0f0d16", accent = "#ffd23f", text = "#f6f0e4", dim = "#938da3", panel = "#0f0d16eb",
		button = "#211d2c", button_text = "#f6f0e4", outline = "#0f0d16", health = "#ff2a7f", focus = "#2fd5ec" }
## The one slant, in radians: strips, cut-ins and title cards rise to the right by it, and the ends of
## tabs, tickets and shutters lean by it.
const SLANT := 0.12217305  # 7 degrees
const LEAN := 0.12278456  # tan(SLANT): how far a leaning edge moves sideways for each pixel up
const RULE := 2  # pixels; the thin lines of the print kit

static var back := Color(COLORS.back)
static var accent := Color(COLORS.accent)
static var text_color := Color(COLORS.text)
static var dim := Color(COLORS.dim)
static var panel_color := Color(COLORS.panel)
static var button_color := Color(COLORS.button)
static var outline_color := Color(COLORS.outline)
static var health := Color(COLORS.health)
static var focus := Color(COLORS.focus)
## From styles.toml, so that cut-ins and the reticle match the statements.
static var target := Color(TextStyle.DEFAULTS.target_color)
static var support := Color(TextStyle.DEFAULTS.support_color)
static var noise := Color(Markup.STYLES.noise.color)
static var corner := 0
static var border := 2
static var title_font: Font  # null for the main one
static var heavy_font: Font  # bold numerals for counters

static var transitions := true
static var graphics := true
static var response := 0.16
static var button_height := 48
static var button_size := 20
static var title_size := 56
static var dialogue_fov := 17
static var pick_fov := 42
static var aim_distance := 4.2

static var _first_font: Font  # Godot's own, before any game changed it
static var _meshes := {}  # halftone fields already worked out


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
	pick_fov = ui.get("pick_fov", 42)
	aim_distance = ui.get("aim_distance", 4.2)
	title_size = ui.get("title_size", 56)
	var colors := {}
	for name: String in COLORS:
		colors[name] = Color.from_string(theme.get("color", {}).get(name, COLORS[name]), Color(COLORS[name]))
	back = colors.back
	accent = colors.accent
	text_color = colors.text
	dim = colors.dim
	panel_color = colors.panel
	button_color = colors.button
	outline_color = colors.outline
	health = colors.health
	focus = colors.focus
	var styles := TextStyle.new(content)
	var said := styles.look([])
	target = TextStyle.color(said.target_color)
	support = TextStyle.color(said.support_color)
	var noisy: Variant = styles.named().get("noise", {})
	noise = TextStyle.color(noisy.get("color", Markup.STYLES.noise.color) if noisy is Dictionary else Markup.STYLES.noise.color)
	corner = theme.get("shape", {}).get("corner", 0)
	border = theme.get("shape", {}).get("border", 2)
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
		ring.set_border_width_all(maxi(border, RULE))
		out.set_stylebox("focus", type, ring)
		for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			out.set_color(state, type, colors.button_text)
		out.set_color("font_disabled_color", type, Color(colors.button_text, 0.45))
		if graphics:
			# Whatever is chosen is printed in yellow, with ink type.
			ring.bg_color = accent
			ring.border_color = outline_color
			ring.set_border_width_all(border)
			for state: String in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
				out.set_color(state, type, back)
			out.set_stylebox("hover", type, _surface(accent))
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
		# A heavy face at the slant, made from the built-in font.
		var display := FontVariation.new()
		display.base_font = main
		display.variation_embolden = 0.7
		display.variation_transform = Transform2D(Vector2(0.94, 0), Vector2(-LEAN, 1), Vector2.ZERO)
		title_font = display
	var heavy := FontVariation.new()
	heavy.base_font = fonts.title if fonts.title != null else main
	heavy.variation_embolden = 0.9 if fonts.title == null else 0.0
	heavy_font = heavy
	ThemeDB.fallback_font = main
	theme.default_font = main


static func _surface(color: Color) -> StyleBoxFlat:
	var box := _box(color, 12)
	if graphics:
		box.content_margin_left = 19
		box.content_margin_right = 19
	return box


## A flat box with square corners. Its rule is ink, so that it stays crisp over pictures.
static func _box(color: Color, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_content_margin_all(margin)
	box.content_margin_top = margin * 0.5
	box.content_margin_bottom = margin * 0.5
	box.set_corner_radius_all(corner)
	box.set_border_width_all(border)
	box.border_color = outline_color
	return box


## Ink or paper, whichever reads better on `stock`.
static func on(stock: Color) -> Color:
	return back if _contrast(stock, back) >= _contrast(stock, text_color) else text_color


static func _contrast(a: Color, b: Color) -> float:
	var one := a.srgb_to_linear().get_luminance() + 0.05
	var other := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(one, other) / minf(one, other)


## A speaker's own colour from character.toml, for their name tab. Yellow for anyone without one.
static func speaker_ink(content: RefCounted, who: String, from := "") -> Color:
	if who == "":
		return accent
	return Color.from_string(str(content.get_named("character", who, from).get("color", "")), accent)


## An ink by its name in the palette, for parts that choose a colour by what it means.
static func ink(name: String) -> Color:
	match name:
		"accent":
			return accent
		"text":
			return text_color
		"dim":
			return dim
		"health":
			return health
		"focus":
			return focus
		"target":
			return target
		"support":
			return support
		"noise":
			return noise
		"button":
			return button_color
	return back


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


## Small labels that must remain legible over a moving 3D scene: ink with a yellow rule, or a yellow tab.
static func chip(words: Label, solid := false) -> void:
	if not graphics:
		outline(words, 8)
		return
	if solid:
		tab(words, accent)
		return
	var box := _box(panel_color, 12)
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	box.set_border_width_all(0)
	box.border_width_left = RULE
	box.border_color = accent
	words.add_theme_stylebox_override("normal", box)
	words.add_theme_constant_override("outline_size", 0)
	words.add_theme_color_override("font_color", text_color)


## A tab leaning at the slant, printed in `stock`, its words in ink or paper, whichever reads.
static func tab(words: Label, stock: Color) -> void:
	if not graphics:
		words.add_theme_color_override("font_color", stock)
		outline(words, 8)
		return
	var box := StyleBoxFlat.new()
	box.bg_color = stock
	box.skew = Vector2(LEAN, 0)
	box.content_margin_left = 18
	box.content_margin_right = 22
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	box.set_border_width_all(border)
	box.border_color = outline_color
	words.add_theme_stylebox_override("normal", box)
	words.add_theme_constant_override("outline_size", 0)
	words.add_theme_color_override("font_color", on(stock))
	words.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


## A strip of `stock` with ink keylines, its words in the title font, tilted up to the slant. Still: it is
## what players who chose less movement see instead of a cut-in.
static func strip(words: Label, stock: Color) -> void:
	if not graphics:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = stock
	box.border_width_top = RULE * 2
	box.border_width_bottom = RULE * 2
	box.border_color = outline_color
	box.content_margin_left = 64
	box.content_margin_right = 64
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	words.add_theme_stylebox_override("normal", box)
	words.add_theme_constant_override("outline_size", 0)
	words.add_theme_color_override("font_color", on(stock))
	if title_font != null:
		words.add_theme_font_override("font", title_font)
	words.rotation = -SLANT
	if not words.resized.is_connected(_turn_about_middle.bind(words)):
		words.resized.connect(_turn_about_middle.bind(words))
	_turn_about_middle(words)


static func _turn_about_middle(words: Control) -> void:
	words.pivot_offset = words.size / 2.0


## A clue's name on a paper label: paper stock, ink type, an ink keyline.
static func paper_label(words: Label, stock := text_color) -> void:
	if not graphics:
		outline(words, 8)
		return
	var box := StyleBoxFlat.new()
	box.bg_color = stock
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	box.set_border_width_all(border)
	box.border_color = outline_color
	words.add_theme_stylebox_override("normal", box)
	words.add_theme_constant_override("outline_size", 0)
	words.add_theme_color_override("font_color", on(stock))


## A clue's entry in a list, on a paper label: paper stock and ink type until it is chosen.
static func paper_button(entry: Button) -> void:
	if not graphics:
		return
	entry.add_theme_stylebox_override("normal", _surface(text_color))
	entry.add_theme_color_override("font_color", on(text_color))
	if entry is ActionButton:
		entry.ink = back


## Stamps `words` across the right-hand end of `on_top`, as a rubber stamp in `color`.
static func stamp_on(on_top: Control, words: String, color := health, size := 17) -> Control:
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_top.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	var font: Font = title_font if title_font != null else ThemeDB.fallback_font
	var reach: Vector2 = _stamp_parts(font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, size).outer
	mark.offset_left = -reach.x * 2.0 - 16
	mark.offset_right = -16
	mark.offset_top = -reach.y
	mark.offset_bottom = reach.y
	mark.draw.connect(func() -> void: stamp(mark, mark.size / 2.0, words, color, size))
	return mark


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


## Turns a button into a tab at the slant, and keeps the open page distinct from keyboard focus.
static func select_tab(page: Button, selected: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		# The open page is a paper tab; yellow stays for whatever has the focus.
		var stock := text_color if selected else button_color
		if state.contains("pressed"):
			stock = stock.lerp(back, 0.16)
		elif state == "hover" and not selected:
			stock = button_color.lerp(accent, 0.3)
		var box := _surface(stock)
		if graphics:
			box.skew = Vector2(LEAN, 0)
		page.add_theme_stylebox_override(state, box)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		if selected:
			page.add_theme_color_override(state, back)
		else:
			page.remove_theme_color_override(state)
	if page is ActionButton:
		page.ink = back if selected else accent
		page.queue_redraw()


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


## Ink stock with a paper keyline.
static func panel(color := panel_color, margin := 22) -> PanelContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_content_margin_all(margin)
	box.set_corner_radius_all(corner)
	box.set_border_width_all(border)
	box.border_color = text_color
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


## The printed sheet behind menus. `side` is where a title screen's menu sits.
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


## Halftone dots for tone, where a gradient would otherwise go. Dots grow from `from` to `to`, as parts
## of a full dot, along `toward`. Alternate rows are offset, as in a print screen. The dots are worked out
## once and drawn as one mesh, so a field of thousands costs little on every frame.
static func halftone(item: CanvasItem, area: Rect2, color: Color, step := 10.0, from := 0.0, to := 1.0,
		toward := Vector2.RIGHT) -> void:
	var key := "%s|%s|%s|%s|%s" % [area, step, from, to, toward]
	if not _meshes.has(key):
		var along := toward.normalized()
		var reach := absf(along.x) * area.size.x + absf(along.y) * area.size.y
		var start := area.get_center() - along * reach / 2.0
		var dots := PackedVector3Array()
		var row := 0
		var y := area.position.y + step / 2.0
		while y < area.end.y:
			var x := area.position.x + (step if row % 2 else step / 2.0)
			while x < area.end.x:
				var t := clampf((Vector2(x, y) - start).dot(along) / maxf(reach, 1.0), 0.0, 1.0)
				dots.append(Vector3(x, y, step * 0.6 * lerpf(from, to, t)))
				x += step
			y += step * 0.5
			row += 1
		_keep(key, dot_mesh(dots))
	if _meshes[key] != null:
		item.draw_mesh(_meshes[key], null, Transform2D.IDENTITY, color)


## Round dots, each (x, y, radius), as one mesh to draw with `draw_mesh` in any colour. Null if none
## is big enough to see.
static func dot_mesh(dots: PackedVector3Array) -> ArrayMesh:
	var points := PackedVector2Array()
	for dot: Vector3 in dots:
		if dot.z < 0.7:
			continue
		var middle := Vector2(dot.x, dot.y)
		var sides := clampi(roundi(dot.z * 1.6), 6, 14)
		for i in sides:
			points.append(middle)
			points.append(middle + Vector2.from_angle(TAU * i / sides) * dot.z)
			points.append(middle + Vector2.from_angle(TAU * (i + 1) / sides) * dot.z)
	if points.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Keeps a dot field for next time. Sizes change with the window, so old ones are let go now and then.
static func _keep(key: String, mesh: ArrayMesh) -> void:
	if _meshes.size() > 48:
		_meshes.clear()
	_meshes[key] = mesh


## A rubber stamp: words in a double frame, tilted up to the slant, where the ink did not quite take
## everywhere. `base` is the drawing transform the caller is using; it is put back afterwards.
static func stamp(item: CanvasItem, center: Vector2, words: String, color: Color, size := 40,
		base := Transform2D.IDENTITY) -> void:
	var font: Font = title_font if title_font != null else ThemeDB.fallback_font
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var parts := _stamp_parts(width, size)
	item.draw_set_transform_matrix(base * Transform2D(-SLANT, center))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(words)
	_worn_frame(item, Rect2(-parts.outer, parts.outer * 2.0), color, parts.thick, rng)
	_worn_frame(item, Rect2(-parts.inner, parts.inner * 2.0), color, parts.thin, rng)
	item.draw_string(font, Vector2(-width / 2.0, size * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	item.draw_set_transform_matrix(base)


## The half-sizes of a stamp's two frames, round words `width` wide in type `size` high, and their weights.
static func _stamp_parts(width: float, size: int) -> Dictionary:
	var thick := maxf(3.0, size * 0.1)
	var thin := maxf(RULE, size * 0.045)
	var gap := maxf(3.0, size * 0.16)
	var inner := Vector2(width / 2.0 + gap * 1.5, size * 0.38 + gap)
	var outer := inner + Vector2.ONE * (thin / 2.0 + maxf(2.0, size * 0.07) + thick / 2.0)
	return { inner = inner, outer = outer, thick = thick, thin = thin }


static func _worn_frame(item: CanvasItem, box: Rect2, color: Color, width: float, rng: RandomNumberGenerator) -> void:
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		var from: Vector2 = corners[i]
		var to: Vector2 = corners[(i + 1) % 4]
		var length := from.distance_to(to)
		var at := -width / 2.0
		while at < length + width / 2.0:
			var piece := rng.randf_range(length * 0.12, length * 0.4)
			var way := (to - from) / maxf(length, 1.0)
			item.draw_line(from + way * at, from + way * minf(at + piece, length + width / 2.0), color, width * rng.randf_range(0.75, 1.0))
			at += piece + (rng.randf_range(width * 0.3, width * 1.1) if rng.randf() < 0.4 else 0.0)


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
