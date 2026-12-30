extends Window
## A window over the game for whoever is testing. While it is open, the game under it gets no input.

signal closed

const Look := preload("../ui/look.gd")

## How much of the game's screen it covers.
var cover := Vector2(0.9, 0.88)


func _init() -> void:
	exclusive = true
	transient = true
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	close_requested.connect(func() -> void: closed.emit())


## Opens in the middle of the game, over `parent`.
func open_over(parent: Node) -> void:
	parent.add_child(self)
	var room := parent.get_viewport().get_visible_rect().size
	popup_centered(Vector2i(room * cover))


## The sheet that everything is laid out on, one part below another.
func sheet() -> VBoxContainer:
	add_child(Look.backdrop())
	var out := Look.column(10)
	add_child(Look.fill(out))
	out.offset_left = 18
	out.offset_top = 14
	out.offset_right = -18
	out.offset_bottom = -14
	return out


static func small_button(text: String, pressed: Callable, width := 150) -> Button:
	var out := Button.new()
	out.text = text
	out.custom_minimum_size = Vector2(width, 38)
	out.add_theme_font_size_override("font_size", 17)
	out.pressed.connect(pressed)
	return out


## Godot's own empty box cannot be made out on a dark sheet.
static func show_boxes(on: Control) -> void:
	var box := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	box.fill_rect(Rect2i(1, 1, 14, 14), Look.dim)
	box.fill_rect(Rect2i(3, 3, 10, 10), Color(Look.back, 1.0))
	for state: String in ["unchecked", "unchecked_disabled"]:
		on.add_theme_icon_override(state, ImageTexture.create_from_image(box))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		closed.emit()
