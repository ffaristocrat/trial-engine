@tool
extends GraphEdit
## A map of one graph: its segments, and where each outcome leads. It only shows the story; moving a box
## changes nothing.

signal segment_chosen(id: String)
signal graph_opened(name: String)

const ACROSS := 90.0  # space between boxes, before the editor's display scale
const DOWN := 24.0

var _boxes := {}  # segment -> GraphNode


func _init() -> void:
	right_disconnects = false
	minimap_enabled = false
	show_grid_buttons = false
	show_arrange_button = false
	node_selected.connect(func(box: Node) -> void: segment_chosen.emit(box.get_meta("id")))


## `trouble` lists the segments that have a mistake.
func show_graph(content: RefCounted, path: String, trouble: Array) -> void:
	clear_connections()
	for box: GraphNode in _boxes.values():
		remove_child(box)
		box.queue_free()
	_boxes = {}
	var data: Dictionary = content.data(path)
	var segments: Dictionary = data.get("segment", {})
	var routes := {}
	for id: String in segments:
		if segments[id] is Dictionary:
			routes[id] = routes_of(segments[id], content)
	var columns := layers(str(data.get("start", "")), routes)
	var scale_now := EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
	var x := 0.0
	for depth in columns.size():
		var y := 0.0
		var widest := 0.0
		for id: String in columns[depth]:
			var box := _make_box(id, segments[id], routes[id], content, id in trouble)
			add_child(box)
			_boxes[id] = box
			box.position_offset = Vector2(x, y)
			var room := box.get_combined_minimum_size()
			y += room.y + DOWN * scale_now
			widest = maxf(widest, room.x)
		x += widest + ACROSS * scale_now
	for id: String in routes:
		for i: int in routes[id].size():
			for to: String in routes[id][i].to:
				if _boxes.has(to):
					connect_node(_boxes[id].name, i, _boxes[to].name, 0)
	# Start below the toolbar.
	scroll_offset = Vector2(-24, -56) * scale_now


func choose(id: String) -> void:
	for other: String in _boxes:
		_boxes[other].selected = other == id


## Every way out of a segment: [{ name, to = [segments] }]
static func routes_of(segment: Dictionary, content: RefCounted) -> Array:
	var out := []
	var picks: String = content.types.get(content.segment_type(segment), {}).get("definition", {}).get("picks", "")
	if picks != "":
		for route: Variant in segment.get(picks, []):
			out.append({ name = "topic", to = _targets(route) })
	if segment.get("on") is Dictionary:
		for outcome: String in segment.on:
			out.append({ name = outcome, to = _targets(segment.on[outcome]) })
	if segment.has("next"):
		out.append({ name = "next" if out.is_empty() or picks != "" else "anything else", to = _targets(segment.next) })
	return out


static func _targets(routes: Variant) -> Array:
	var out := []
	for route: Variant in (routes if routes is Array else [routes]):
		out.append(str(route.get("to", "")) if route is Dictionary else str(route))
	return out


## Segments in columns, by how many steps they are from the start. Those nothing leads to come last.
static func layers(start: String, routes: Dictionary) -> Array:
	var out := []
	var seen := {}
	var now := [start]
	while now.size() > 0:
		var column := []
		var next := []
		for id: String in now:
			if seen.has(id) or not routes.has(id):
				continue
			seen[id] = true
			column.append(id)
			for route: Dictionary in routes[id]:
				next.append_array(route.to)
		if column.size() > 0:
			out.append(column)
		now = next
	var lost := routes.keys().filter(func(id: String) -> bool: return not seen.has(id))
	if lost.size() > 0:
		out.append(lost)
	return out


func _make_box(id: String, segment: Dictionary, routes: Array, content: RefCounted, trouble: bool) -> GraphNode:
	var type: String = content.segment_type(segment)
	var box := GraphNode.new()
	box.name = id
	box.title = id
	box.set_meta("id", id)
	box.draggable = true
	box.custom_minimum_size.x = 200
	var color := Color(0.75, 0.25, 0.25) if trouble else Color.from_hsv(absi(hash(type)) % 360 / 360.0, 0.45, 0.45)
	var bar := StyleBoxFlat.new()
	bar.bg_color = color
	bar.set_content_margin_all(6)
	box.add_theme_stylebox_override("titlebar", bar)
	var chosen := bar.duplicate()
	chosen.bg_color = color.lightened(0.35)
	box.add_theme_stylebox_override("titlebar_selected", chosen)
	var main: Variant = segment.get(type)
	var about := type if not main is String else "%s: %s" % [type, main]
	box.tooltip_text = about
	var rows := routes.size()
	for i in maxi(rows, 1):
		var row := Label.new()
		row.text = routes[i].name if i < rows else ("ends here" if type == "end" else "")
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		box.add_child(row)
		box.set_slot(i, i == 0, 0, Color.WHITE, i < rows, 0, color.lightened(0.4))
	var footer := Label.new()
	footer.text = about.left(26)
	footer.modulate = Color(1, 1, 1, 0.55)
	box.add_child(footer)
	box.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.double_click and type == "graph":
			graph_opened.emit(segment.graph))
	return box
