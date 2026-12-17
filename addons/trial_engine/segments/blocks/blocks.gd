extends "../../trial/question.gd"
## Uncovers a picture. Clearing a group of two or more blocks of a kind turns every block beside it into
## the next kind, so each move sets up others. A block on its own can be broken, but that costs time.

const Board := preload("board.gd")

const SINGLE_COST := 4.0  # seconds

var board := Board.new()

var _kinds := 4


func start() -> void:
	super()
	time_left = ctx.setting("time_limit")
	var keys := Look.label(ctx.content.term("keys_blocks"), 15)
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys.add_theme_color_override("font_outline_color", Color.BLACK)
	keys.add_theme_constant_override("outline_size", 8)
	add_child(keys)
	keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	keys.offset_top = -34


func build(into: Control) -> void:
	_kinds = int(ctx.setting("kinds"))
	board.columns = config.get("columns", 12)
	board.rows = config.get("rows", 7)
	for i in board.columns * board.rows:
		board.cells.append(randi() % _kinds)
	var path: String = ctx.content.asset(config.get("picture", ""), ctx.graph)
	if path != "":
		board.picture = load(path)
	into.add_child(Look.fill(board))
	board.offset_left = 60
	board.offset_right = -60
	board.offset_bottom = -14
	_mark(Vector2i(board.columns / 2, board.rows / 2))


func cleared() -> float:
	return float(board.cells.count(-1)) / board.cells.size()


## The blocks of one kind joined to this one, itself included.
func group_at(at: Vector2i) -> Array:
	var kind := _kind(at)
	if kind < 0:
		return []
	var out := [at]
	for cell: Vector2i in out:  # grows as it goes
		for side: Vector2i in _beside(cell):
			if _kind(side) == kind and not side in out:
				out.append(side)
	return out


func clear(at: Vector2i) -> void:
	if _over:
		return
	var group := group_at(at)
	if group.is_empty():
		return
	if group.size() == 1:
		sounds.effect("block")
		time_left = maxf(time_left - SINGLE_COST, 0.1)
	else:
		sounds.effect("hit")
	var changed := []
	for cell: Vector2i in group:
		_change(cell, -1)
		for side: Vector2i in _beside(cell):
			if not side in group and not side in changed:
				changed.append(side)
	for cell: Vector2i in changed:
		if _kind(cell) >= 0:
			_change(cell, (_kind(cell) + 1) % _kinds)
	_mark(at)
	if cleared() >= ctx.setting("enough"):
		_reveal()


func tick(delta: float) -> void:
	run_clock(delta)


func _reveal() -> void:
	board.cells.fill(-1)
	board.marked = Vector2i(-1, -1)
	board.group = []
	board.queue_redraw()
	sounds.effect("win")
	if config.has("found"):
		_prompt.text = Markup.parse(config.found).text
	finish("solved", 2.2)


func _kind(at: Vector2i) -> int:
	return board.cells[at.y * board.columns + at.x]


func _change(at: Vector2i, kind: int) -> void:
	board.cells[at.y * board.columns + at.x] = kind


func _beside(at: Vector2i) -> Array:
	return [at + Vector2i.LEFT, at + Vector2i.RIGHT, at + Vector2i.UP, at + Vector2i.DOWN].filter(func(cell: Vector2i) -> bool:
		return cell.x >= 0 and cell.y >= 0 and cell.x < board.columns and cell.y < board.rows)


func _mark(at: Vector2i) -> void:
	board.marked = at
	board.group = group_at(at) if at.x >= 0 else []
	board.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _over:
		return
	if event is InputEventMouseMotion:
		_mark(board.cell_at(event.position))
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_mark(board.cell_at(event.position))
		if board.marked.x >= 0:
			clear(board.marked)
		get_viewport().set_input_as_handled()
		return
	var step := Vector2i.ZERO
	for way: Array in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
		if event.is_action_pressed(way[0], true):
			step = way[1]
	if step != Vector2i.ZERO:
		var from := board.marked if board.marked.x >= 0 else Vector2i.ZERO
		_mark(Vector2i(posmod(from.x + step.x, board.columns), posmod(from.y + step.y, board.rows)))
	elif event.is_action_pressed("ui_accept") and board.marked.x >= 0:
		clear(board.marked)
	else:
		return
	get_viewport().set_input_as_handled()
