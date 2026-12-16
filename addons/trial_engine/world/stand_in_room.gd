extends Node3D
## A plain room that takes the place of one whose scene does not exist yet. It has a marker for every
## name the data uses, spread out along the walls.

const SIZE := Vector3(9, 3, 7)


func _init(exits: Array, spots: Array, places: Array, arrivals: Array) -> void:
	_box(Vector3(SIZE.x, 0.2, SIZE.z), Vector3(0, -0.1, 0), Color(0.3, 0.28, 0.3))
	_box(Vector3(SIZE.x, 0.2, SIZE.z), Vector3(0, SIZE.y + 0.1, 0), Color(0.45, 0.45, 0.5))
	for side: float in [-1.0, 1.0]:
		_box(Vector3(SIZE.x, SIZE.y, 0.2), Vector3(0, SIZE.y / 2, side * (SIZE.z / 2 + 0.1)), Color(0.38, 0.38, 0.46))
		_box(Vector3(0.2, SIZE.y, SIZE.z), Vector3(side * (SIZE.x / 2 + 0.1), SIZE.y / 2, 0), Color(0.34, 0.34, 0.42))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, SIZE.y - 0.4, 0)
	lamp.omni_range = 12.0
	lamp.light_energy = 1.5
	add_child(lamp)
	# Exits along the near wall, spots along the far wall, people in between.
	for i in exits.size():
		var x := _spread(i, exits.size())
		_box(Vector3(1.0, 2.1, 0.06), Vector3(x, 1.05, SIZE.z / 2 - 0.03), Color(0.45, 0.28, 0.18))
		_label(exits[i], Vector3(x, 2.35, SIZE.z / 2 - 0.1), PI)
		_marker(exits[i], Vector3(x, 0, SIZE.z / 2 - 0.8), 0.0)
	for i in spots.size():
		var x := _spread(i, spots.size())
		_box(Vector3(0.6, 0.9, 0.5), Vector3(x, 0.45, -SIZE.z / 2 + 0.3), Color(0.4, 0.3, 0.22))
		_box(Vector3(0.25, 0.25, 0.25), Vector3(x, 1.03, -SIZE.z / 2 + 0.3), Color(0.8, 0.65, 0.3))
		_label(spots[i], Vector3(x, 1.5, -SIZE.z / 2 + 0.3), 0.0)
		_marker(spots[i], Vector3(x, 1.05, -SIZE.z / 2 + 0.3), 0.0)
	for i in places.size():
		_marker(places[i], Vector3(_spread(i, places.size()), 0, -0.8), 0.0)
	for name: String in arrivals:
		if not has_node(NodePath(name)):
			_marker(name, Vector3(0, 0, SIZE.z / 2 - 1.2), 0.0)


func _spread(index: int, count: int) -> float:
	return (index + 0.5) / count * (SIZE.x - 1.0) - (SIZE.x - 1.0) / 2


func _marker(title: String, at: Vector3, turn: float) -> void:
	var marker := Marker3D.new()
	marker.name = title
	marker.position = at
	marker.rotation.y = turn
	add_child(marker)


func _label(text: String, at: Vector3, turn: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.rotation.y = turn
	label.pixel_size = 0.004
	add_child(label)


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	node.mesh = mesh
	node.position = at
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	node.add_child(body)
	add_child(node)
