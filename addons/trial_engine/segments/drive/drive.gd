extends "../../trial/trial_segment.gd"
## A drive through the player's own thoughts. Letters on the road fill in a question. Once it can be
## read, the road splits into gates, one for each answer.

const WIDTH := 3.4  # metres the car can go to each side
const ROW := 11.0  # metres between rows of things
const FAR := 90.0
const GATE_AFTER := 75.0  # metres to read the question in
const CAR := Vector2(0.85, 1.4)  # half its size, across and along
const MOUSE_STEER := 0.009
const STEER := 7.5  # metres per second
const SAFE_AFTER := 1.2  # seconds without another crash
const LANES := [-2.4, 0.0, 2.4]

var across := 0.0  # where the car is
var collected := 0
## Things on the road: { node, kind, at, x, half }. `kind` is "letter", "block" or "gate".
var things: Array[Dictionary] = []
var gates_open := false

var _goal := 0.0
var _driven := 0.0
var _next_row := 35.0
var _safe := 0.0
var _world := Node3D.new()
var _car := Node3D.new()
var _camera := Camera3D.new()
var _stripes: Array[Node3D] = []
var _order: Array = []  # places of the question's letters, in the order they are revealed
var _question := Look.label("", 30)
var _keys := Look.label("", 15)


func wants_court() -> bool:
	return false


func start() -> void:
	_build_world()
	var back := Look.panel(Color(0.04, 0.045, 0.08, 0.86), 14)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	back.offset_left = 180
	back.offset_right = -180
	back.offset_top = 56
	_question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back.add_child(_question)
	_keys.text = ctx.content.term("keys_drive")
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keys.add_theme_color_override("font_outline_color", Color.BLACK)
	_keys.add_theme_constant_override("outline_size", 8)
	add_child(_keys)
	_keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_keys.offset_top = -40
	var plain := question()
	_order = range(plain.length()).filter(func(i: int) -> bool: return plain[i] != " ")
	_order.shuffle()
	_show_question()
	if ctx.setting("time_limit") > 0:
		time_left = ctx.setting("time_limit")
	uses_mouse = true
	hold_mouse(true)


func question() -> String:
	return Markup.parse(config.drive).text


## The answers and decoys, in an order that does not give the answer away.
func options() -> Array:
	var out: Array = config.answers.keys() + config.get("decoys", [])
	out.sort_custom(func(a: String, b: String) -> bool: return hash(a) < hash(b))
	return out


func tick(delta: float) -> void:
	run_clock(delta)
	var push := Controls.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y).x
	push += Input.get_axis("trial_left", "trial_right")
	_goal = clampf(_goal + clampf(push, -1.0, 1.0) * STEER * delta, -WIDTH, WIDTH)
	var before := across
	across = lerpf(across, _goal, 1.0 - exp(-delta * 10.0))
	var speed: float = ctx.setting("road_speed") * (0.0 if _over else 1.0)
	_driven += speed * delta
	_safe -= delta
	_car.position.x = across
	_car.rotation.y = -(across - before) / maxf(delta, 0.001) * 0.03
	_car.visible = _safe <= 0.0 or fposmod(_safe, 0.2) < 0.12
	_camera.position = Vector3(across * 0.6, 3.1, 6.4)
	for stripe in _stripes:
		stripe.position.z = fposmod(stripe.get_meta("from") + _driven, FAR + 12.0) - FAR
	for thing: Dictionary in things.duplicate():
		thing.node.position.z = _driven - thing.at
		if thing.kind == "letter":
			thing.node.rotation.y = sin(_driven * 0.3) * 0.4
		if absf(thing.node.position.z) < CAR.y + 0.4 and absf(thing.x - across) < thing.half + CAR.x and not _over:
			_meet(thing)
		elif thing.node.position.z > 8.0:
			_remove(thing)
	if _over:
		return
	if not gates_open and _driven + FAR > _next_row:
		_lay_row()
	elif gates_open and things.is_empty():
		_open_gates()


func _meet(thing: Dictionary) -> void:
	match thing.kind:
		"letter":
			_remove(thing)
			collect()
		"block":
			if _safe <= 0.0:
				_safe = SAFE_AFTER
				mistake(ctx.content.term("crashed"))
		"gate":
			var answer: String = thing.answer
			for other: Dictionary in things.duplicate():
				if other.kind == "gate":
					_remove(other)
			pass_gate(answer)


## Picks up a letter. With the last one, the whole question can be read and the gates come.
func collect() -> void:
	collected += 1
	sounds.effect("pick")
	_show_question()
	if collected >= int(ctx.setting("letters")):
		sounds.effect("hit")
		for thing: Dictionary in things.duplicate():
			if thing.at > _driven + 20.0:
				_remove(thing)
		gates_open = true


func pass_gate(answer: String) -> void:
	var to: Variant = config.answers.get(answer)
	if to is Dictionary:
		to = to.outcome if ctx.is_open(to) else null
	if to == null:
		mistake(ctx.content.term("wrong_gate"))
		return
	sounds.effect("win")
	banner(answer)
	finish(to, 1.0)


func _show_question() -> void:
	var plain := question()
	var seen := ceili(_order.size() * clampf(float(collected) / ctx.setting("letters"), 0.0, 1.0))
	var shown := ""
	for i in plain.length():
		shown += plain[i] if plain[i] == " " or i in _order.slice(0, seen) else "_"
	_question.text = shown


func _lay_row() -> void:
	var lanes := LANES.duplicate()
	lanes.shuffle()
	var letters := question().replace(" ", "")
	var label := Label3D.new()
	label.text = letters[randi() % letters.length()].to_upper()
	label.font_size = 160
	label.pixel_size = 0.008
	label.outline_size = 30
	label.modulate = Look.ACCENT
	label.position.y = 0.9
	_put(label, "letter", lanes[0], 0.4)
	for i in 2:
		if randf() < float(ctx.setting("obstacles")) * (1.0 if i == 0 else 0.45):
			_put(_box(Vector3(1.3, 1.0, 0.9), Vector3(0, 0.5, 0), Color(0.75, 0.28, 0.3)), "block", lanes[i + 1], 0.65)
	_next_row += ROW


func _open_gates() -> void:
	var answers := options()
	var each := (WIDTH * 2.0 + 1.6) / answers.size()
	for i in answers.size():
		var gate := Node3D.new()
		var color := Color.from_hsv(0.55 + i * 0.12, 0.5, 0.8)
		for side: float in [-1.0, 1.0]:
			gate.add_child(_box(Vector3(0.14, 3.0, 0.14), Vector3(side * (each / 2.0 - 0.08), 1.5, 0), color))
		gate.add_child(_box(Vector3(each - 0.1, 0.14, 0.14), Vector3(0, 3.0, 0), color))
		var label := Label3D.new()
		label.text = answers[i]
		label.font_size = 96
		# As large as fits between the posts.
		var wide := ThemeDB.fallback_font.get_string_size(answers[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
		label.pixel_size = minf(0.0075, (each - 0.45) / maxf(wide, 1.0))
		label.outline_size = 24
		label.position.y = 2.1
		gate.add_child(label)
		var x := (i + 0.5) * each - (WIDTH + 0.8)
		# The middle of the car decides, so that no one is in two gates at once.
		_put(gate, "gate", x, each / 2.0 - CAR.x, GATE_AFTER)
		things[-1].answer = answers[i]


func _put(node: Node3D, kind: String, x: float, half: float, ahead := FAR) -> void:
	_world.add_child(node)
	node.position.x = x
	node.position.z = -ahead
	things.append({ node = node, kind = kind, at = _driven + ahead, x = x, half = half })


func _remove(thing: Dictionary) -> void:
	things.erase(thing)
	thing.node.queue_free()


func _build_world() -> void:
	add_child(_world)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.09, 0.07, 0.17)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.78, 1.0)
	environment.ambient_light_energy = 0.8
	environment.fog_enabled = true
	environment.fog_light_color = environment.background_color
	environment.fog_density = 0.016
	var air := WorldEnvironment.new()
	air.environment = environment
	_world.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.7
	_world.add_child(sun)
	_world.add_child(_box(Vector3(WIDTH * 2 + 2.4, 0.1, FAR + 30), Vector3(0, -0.05, -FAR / 2 + 5), Color(0.2, 0.19, 0.3)))
	for i in 17:
		for x: float in [-1.2, 1.2]:
			_stripe(_box(Vector3(0.12, 0.02, 2.2), Vector3(x, 0.01, 0), Color(0.6, 0.58, 0.8)), i * 6.0)
		for side: float in [-1.0, 1.0]:
			var height := 2.0 + absi(hash([i, side])) % 60 / 10.0
			_stripe(_box(Vector3(1.6, height, 1.6), Vector3(side * (7.0 + absi(hash([side, i])) % 40 / 10.0), height / 2, 0), Color.from_hsv(0.68 + i * 0.012, 0.35, 0.4)), i * 6.0 + 3.0)
	_car.add_child(_box(Vector3(1.5, 0.45, 2.6), Vector3(0, 0.45, 0), Color(0.95, 0.72, 0.2)))
	_car.add_child(_box(Vector3(1.2, 0.42, 1.2), Vector3(0, 0.85, 0.2), Color(0.25, 0.28, 0.4)))
	for x: float in [-0.75, 0.75]:
		for z: float in [-0.85, 0.85]:
			_car.add_child(_box(Vector3(0.2, 0.5, 0.5), Vector3(x, 0.25, z), Color(0.08, 0.08, 0.1)))
	_world.add_child(_car)
	_camera.fov = 62
	_camera.rotation_degrees.x = -12
	_world.add_child(_camera)
	_camera.make_current()


func _stripe(node: Node3D, from: float) -> void:
	node.set_meta("from", from)
	_stripes.append(node)
	_world.add_child(node)


func _box(of: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = of
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	return node


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_goal = clampf(_goal + event.relative.x * MOUSE_STEER, -WIDTH, WIDTH)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _over:
		hold_mouse(true)
