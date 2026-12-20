extends "../../trial/question.gd"
## Uncovers a picture. Clearing a group of two or more blocks of a kind turns every block beside it into
## the next kind, so each move sets up others. A block on its own can be broken, but that costs time.

const Board := preload("board.gd")

const SINGLE_COST := 4.0  # seconds

var board := Board.new()

var _kinds := 3
var _block_hint: Label
var _instructions: String


func start() -> void:
	super()
	time_left = ctx.setting("time_limit")
	_instructions = Controls.hint(ctx.content, "keys_blocks")
	var keys := Look.label(_instructions, 17)
	_block_hint = keys
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Look.chip(keys)
	add_child(keys)
	keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	keys.offset_top = -34


func build(into: Control) -> void:
	_kinds = clampi(int(ctx.setting("kinds")), 1, Board.COLORS.size())
	board.columns = config.get("columns", 22)
	board.rows = config.get("rows", 11)
	for i in board.columns * board.rows:
		board.cells.append(randi() % _kinds)
	var path: String = ctx.content.asset(config.get("picture", ""), ctx.graph)
	if path != "":
		board.picture = load(path)
	var pictures := [board.picture]
	for file: String in config.get("decoys", []):
		var asset: String = ctx.content.asset(file, ctx.graph)
		if asset != "":
			pictures.append(load(asset))
	if pictures.size() > 4:
		pictures.resize(4)
	board.bury(pictures)
	into.add_child(Look.fill(board))
	into.offset_top = 58
	into.offset_bottom = -50
	board.offset_left = 28
	board.offset_right = -28
	# Keep the question visible without covering any selectable cells.
	var panel := _prompt.get_parent() as Control
	panel.offset_top = 0
	panel.offset_left = 206
	panel.offset_right = -206
	_prompt.add_theme_font_size_override("font_size", 23)
	panel.resized.connect(func() -> void:
		into.offset_top = maxf(58.0, panel.size.y + 7))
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
	if _over or not Rect2i(0, 0, board.columns, board.rows).has_point(at):
		return
	if _kind(at) < 0:
		var choice := board.object_at(at)
		if choice >= 0 and board.exposed(choice):
			if choice == 0:
				_reveal()
			else:
				mistake(ctx.content.term("not_that"))
		return
	# A new dig ends the previous answer feedback without hiding a timeout.
	if _notice_for > 0.0:
		_notice_for = 0.0
		_notice.hide()
	var group := group_at(at)
	if group.is_empty():
		return
	if group.size() == 1:
		sounds.effect("block")
		if time_left > 0.0:
			time_left = maxf(time_left - SINGLE_COST, 0.1)
	else:
		sounds.effect("hit")
	board.burst(group)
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


func tick(delta: float) -> void:
	run_clock(delta)


func _reveal() -> void:
	_notice_for = 0.0
	_notice.hide()
	board.solved = true
	_block_hint.hide()
	board.marked = Vector2i(-1, -1)
	board.group = []
	board.queue_redraw()
	sounds.effect("win")
	if config.has("found"):
		_prompt.text = Markup.parse(config.found).text
	finish("solved", 1.45 if _can_transition() else 2.2)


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
	if _block_hint:
		var index := board.object_at(at)
		if index >= 0 and board.exposed(index):
			_block_hint.text = ctx.content.term("blocks_select")
		else:
			_block_hint.text = _instructions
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
