extends Node3D
## The trial room: everyone at their seat, and a camera that follows whoever speaks.
## The camera's numbers come from the aiming test in phase 0.

const Portraits := preload("../stage/portraits.gd")
const Options := preload("../ui/options.gd")

const PERSON_HEIGHT := 1.7  # for anyone whose character file gives no height
const PICTURE_SIZE := 0.8
const FACE := 1.35  # height the camera looks at, for someone PERSON_HEIGHT tall
const HEADROOM := 0.13  # metres between the top of a talking shot and the speaker's head
const MOVE_TIME := 0.4
const DISTANCE := 4.2
const PULL_BACK := 1.2  # metres, for half a turn round the room
const PAN_DISTANCE := 1.15  # a little further back while looking around, so that neighbours show
const TEXT_DISTANCE := 3.1
const DRIFT := 0.06  # metres per second
const FOLLOW := 2.5  # degrees the camera turns towards the reticle
const FOV := 42.0
const SHAKE := 1.2  # degrees
const STAND_IN_RADIUS := 6.0

## Named camera moves: metres to the side, height, roll in degrees, distance (x), and how that distance
## changes each second.
const MOVES := {
	steady = [0.2, 0.0, 0.0, 1.0, 0.0],
	left = [-0.6, 0.0, 0.0, 1.0, 0.0],
	right = [0.6, 0.0, 0.0, 1.0, 0.0],
	low = [0.3, -0.5, 0.0, 0.95, 0.0],
	high = [-0.2, 0.7, 0.0, 1.05, 0.0],
	tilt_left = [-0.5, 0.1, -4.0, 1.0, 0.0],
	tilt_right = [0.5, 0.1, 4.0, 1.0, 0.0],
	close = [0.1, 0.0, 0.0, 0.6, 0.0],
	wide = [0.0, 0.5, 0.0, 1.9, 0.0],
	push_in = [0.1, 0.0, 0.0, 1.0, -0.12],
	pull_out = [0.0, 0.1, 0.0, 0.7, 0.1],
}
## What the automatic camera picks from, in turn.
const AUTOMATIC := ["right", "tilt_right", "left", "low", "steady", "tilt_left", "high"]

## Only dialogue scenes request a tighter lens. Aiming uses the original FOV.
var dialogue_fov := 0
## How far the camera stands from whoever speaks. Aiming games can bring it closer to frame their upper body;
## the statements stay the same size, because they keep their distance from the camera.
var distance := DISTANCE
var _lens_from := FOV
var _lens_to := FOV
var camera := Camera3D.new()
## Where the reticle is, from -1 to 1 each way. The camera leans towards it.
var lean := Vector2.ZERO
var speaker := ""
## How far a slow move in or out has carried the camera. Text moves with it, or it would grow off the screen.
var zoomed := Vector3.ZERO
var drift_enabled := true

var _ctx: SegmentContext
var _room: Node3D
var _portraits: Portraits
var _people := {}  # character -> Sprite3D
var _pictures := {}  # the same, for the dead and missing
var _seats := {}  # character -> position on the floor, for everyone with a numbered seat
var _places := {}  # the same, and for anyone without a seat who has a stand marker in the room
var _heights := {}  # character -> metres, for everyone standing at a seat
var _centre := Vector3.ZERO
var _named_move := false  # whether the data chose the current move
var _turn := 0  # counts automatic moves
var _from := []  # [angle, radius, side, height, roll, distance, aim height]
var _to := []
var _zoom := 0.0
var _moved_for := 100.0
var _talked_for := 0.0
var _shake := 0.0


func build(path: String, ctx: SegmentContext) -> void:
	_ctx = ctx
	_portraits = Portraits.new(ctx.content)
	var seated := {}
	for name: String in ctx.content.names("character"):
		var seat: Variant = ctx.content.get_named("character", name).get("seat")
		if seat is int:
			seated[name] = seat
	var file: String = ctx.content.asset(ctx.content.data(path).get("scene", ""), path)
	_room = load(file).instantiate() if file != "" else _stand_in(seated.values().max() if seated.size() > 0 else 8)
	add_child(_room)
	if _room.find_children("*", "WorldEnvironment", true, false).is_empty():
		_light()
	var sum := Vector3.ZERO
	for name: String in seated:
		var marker := _room.find_child("seat_%d" % seated[name], true, false) as Node3D
		if marker == null:
			push_warning("The courtroom has no marker called 'seat_%d'" % seated[name])
			continue
		_seats[name] = marker.global_position
		_places[name] = marker.global_position
		sum += marker.global_position
		_seat(name, marker.global_position)
	# Someone without a seat, such as a judge, can stand at a marker of their own. They speak and are framed like
	# everyone else, but are never one of the people a question asks about.
	for name: String in ctx.content.names("character"):
		var stand := _room.find_child("stand_" + name, true, false) as Node3D
		if stand != null and not seated.has(name):
			_places[name] = stand.global_position
			_seat(name, stand.global_position)
	var middle := _room.find_child("centre", true, false) as Node3D
	_centre = middle.global_position if middle != null else sum / maxf(_seats.size(), 1.0)
	camera.fov = FOV
	add_child(camera)
	camera.make_current()
	_to = _shot(ctx.player(), "wide")
	_from = _to
	_place_camera()


## Turns the camera to someone. `move` names a camera move; without one, the next automatic one is used.
func speak(who: String, pose := "default", move := "", portrait := "") -> void:
	if _people.has(who):
		_show_pose(who, pose, portrait, move)
	for name: String in _people:
		_people[name].modulate = Color.WHITE if name == who or who == "" else Color(0.6, 0.6, 0.68)
	if who == speaker and move == "" and not _named_move:
		return
	_named_move = move != ""
	if move == "":
		move = AUTOMATIC[_turn % AUTOMATIC.size()] if _places.has(who) else "wide"
		_turn += 1
	speaker = who
	look(who, move)


func listen() -> void:
	if _people.has(speaker):
		_show_pose(speaker, "default", "", "")


func _show_pose(who: String, pose: String, portrait: String, move: String) -> void:
	var status: String = _ctx.state().data.status.get(who, "")
	var flat: Sprite3D = _people[who]
	var bust := _portraits.picture(who, portrait, status) if portrait != "" else null
	var ratio := height_of(who) / PERSON_HEIGHT
	if bust != null and bust != _portraits.picture(who, "default", status):
		flat.texture = bust
		# Keep eyes above the text in medium shots, leave headroom on dollies.
		var tight := move in ["close", "push_in", "pull_out"]
		flat.pixel_size = (1.48 if tight else 1.8) * ratio / bust.get_height()
		flat.position.y = _places[who].y + 0.78 * ratio
	else:
		flat.texture = _portraits.picture(who, pose, status)
		flat.pixel_size = height_of(who) / flat.texture.get_height()
		flat.position.y = _places[who].y
	flat.offset.y = flat.texture.get_height() / 2.0


func look(who: String, move: String) -> void:
	if dialogue_fov > 0:
		_lens_from = camera.fov
		_lens_to = FOV if move == "wide" or not _places.has(who) else float(dialogue_fov)
		if move in ["close", "push_in", "pull_out"]:
			# Authored dollies also reduce subject distance. Leave headroom at their nearest point.
			_lens_to = maxf(_lens_to, 25.0)
	_from = _now()
	_to = _shot(who, move)
	_moved_for = MOVE_TIME if dialogue_fov > 0 and Options.now.calm else 0.0
	_talked_for = 0.0


## The direction the camera faces now.
func angle() -> float:
	return _now()[0]


func has_seat(who: String) -> bool:
	return _seats.has(who)


## The direction of someone's seat from the middle of the room, in radians.
func angle_of(who: String) -> float:
	var out: Vector3 = _seats[who] - _centre
	return atan2(out.x, out.z)


## Faces a direction at once, for looking around by hand. `who` is whoever is nearest to it.
func face(angle: float, who: String) -> void:
	_to = _shot(who, "steady")
	# Whatever the lens, the head of whoever is in front stays at the same height on the screen, so a smaller
	# lens makes them larger without pushing the marker over their head into the question.
	var lens := tan(deg_to_rad(camera.fov) / 2.0) / tan(deg_to_rad(FOV) / 2.0)
	var aim := _floor_of(who) + height_of(who) - (PERSON_HEIGHT - FACE) * lens
	_to = [angle, _to[1], 0.0, 0.15, 0.0, DISTANCE * PAN_DISTANCE, aim]
	_from = _to
	_moved_for = 100.0
	_talked_for = 0.0
	_zoom = 0.0
	speaker = who
	_named_move = true
	for name: String in _people:
		_people[name].modulate = Color.WHITE if name == who else Color(0.6, 0.6, 0.68)


## Where the space above someone's head is on the screen.
func above(who: String) -> Vector2:
	return camera.unproject_position(_places[who] + Vector3.UP * (height_of(who) + 0.12))


## How tall someone stands in court: the `height` in their character file, in metres.
func height_of(who: String) -> float:
	return _heights.get(who, PERSON_HEIGHT)


## How far above the middle of the room someone stands: a judge's stand may be raised.
func _floor_of(who: String) -> float:
	return (_places[who].y if _places.has(who) else _centre.y) - _centre.y


## True once the camera is nearly there, which is when a statement should appear.
func is_settling() -> bool:
	return _moved_for >= MOVE_TIME * 0.8


func shake() -> void:
	_shake = 0.0 if Options.now.calm else 1.0


## A place for text, `up` metres above the usual line, as it will look once the camera has arrived. It is
## always the same distance away, so text is the same size however close the camera is to the speaker.
func text_place(up: float) -> Transform3D:
	var view := _view(_to)
	return Transform3D(view.basis, view.origin - view.basis.z * TEXT_DISTANCE + view.basis.y * (up - 0.35))


func advance(delta: float) -> void:
	_moved_for += delta
	_talked_for += delta
	_shake = maxf(_shake - delta * 4.0, 0.0)
	_place_camera()
	for flat: Sprite3D in _people.values() + _pictures.values():
		var to := camera.global_position - flat.global_position
		flat.rotation.y = atan2(to.x, to.z)


func _seat(name: String, at: Vector3) -> void:
	if _ctx.state().absence(name) != "":
		_hang_picture(name, at)
		return
	_heights[name] = float(_ctx.content.get_named("character", name).get("height", PERSON_HEIGHT))
	var person := Sprite3D.new()
	var picture := _portraits.picture(name, "default", _ctx.state().data.status.get(name, ""))
	person.texture = picture
	person.pixel_size = height_of(name) / picture.get_height()
	person.offset.y = picture.get_height() / 2.0
	person.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	person.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(person)
	person.global_position = at
	_people[name] = person


## Whoever is dead or missing keeps their place, as a marked picture on a stand.
func _hang_picture(name: String, at: Vector3) -> void:
	var picture := Sprite3D.new()
	picture.texture = _portraits.marked(name, _ctx.state().absence(name))
	picture.pixel_size = PICTURE_SIZE / picture.texture.get_height()
	picture.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(picture)
	picture.global_position = at + Vector3.UP * (PERSON_HEIGHT - PICTURE_SIZE / 2.0)
	_pictures[name] = picture
	var below := PERSON_HEIGHT - PICTURE_SIZE
	_box(self, Vector3(0.05, below, 0.05), at + Vector3.UP * below / 2.0, 0.0, Color(0.1, 0.09, 0.1))


func _shot(who: String, move: String) -> Array:
	var seat: Vector3 = _places.get(who, _centre + Vector3.BACK * STAND_IN_RADIUS)
	var out := seat - _centre
	var kind: Array = MOVES.get(move, MOVES.steady)
	if Options.now.calm:
		# No tilting and no creeping closer.
		kind = [kind[0], kind[1], 0.0, kind[3], 0.0]
	_zoom = kind[4]
	var angle := atan2(out.x, out.z)
	if _from.size() > 0:
		# Swing the short way round.
		angle = _from[0] + wrapf(angle - _from[0], -PI, PI)
	# Taller people are framed higher, so everyone's face sits in the same place.
	var aim := _floor_of(who) + FACE + height_of(who) - PERSON_HEIGHT
	# A closer camera keeps the same moves, shrunk to match.
	var near := distance / DISTANCE
	return [angle, Vector2(out.x, out.z).length(), kind[0] * near, kind[1] * near, deg_to_rad(kind[2]), distance * kind[3], aim]


func _progress() -> float:
	return smoothstep(0.0, 1.0, minf(_moved_for / MOVE_TIME, 1.0))


func _now() -> Array:
	var done := _progress()
	var out := []
	for i in _to.size():
		out.append(lerpf(_from[i], _to[i], done))
	return out


func _point(shot: Array) -> Vector3:
	return _centre + Vector3(sin(shot[0]), 0, cos(shot[0])) * shot[1] + Vector3.UP * shot[6]


func _view(shot: Array) -> Transform3D:
	var toward := Vector3(sin(shot[0]), 0, cos(shot[0]))
	var target := _point(shot)
	var from: Vector3 = target - toward * shot[5] + Vector3.UP.cross(toward) * shot[2] + Vector3.UP * (0.1 + shot[3])
	# Look down on anyone short from standing height, not up through the front of their stand.
	from.y = maxf(from.y, _centre.y + FACE + 0.1 + shot[3])
	var view := Transform3D(Basis.IDENTITY, from).looking_at(target)
	view.basis = view.basis * Basis(Vector3.BACK, shot[4])
	return view


func _place_camera() -> void:
	var shot := _now()
	var near := distance / DISTANCE
	shot[5] += sin(minf(_moved_for / MOVE_TIME, 1.0) * PI) * PULL_BACK * near * absf(_to[0] - _from[0]) / PI
	var still := _view(shot).origin
	shot[5] *= clampf(1.0 + _zoom * _talked_for, 0.55, 1.6)
	var view := _view(shot)
	zoomed = view.origin - still
	if dialogue_fov > 0:
		# Ease out between seats, then leave room for the dialogue box under the chin.
		var t := _progress()
		var lens := lerpf(_lens_from, _lens_to, t)
		if not Options.now.calm:
			lens += sin(t * PI) * (FOV - lens) * 0.45
		camera.fov = lens
		var tight := clampf((FOV - lens) / 25.0, 0, 1)
		# Tilt down until the top of the frame is just above the speaker's head. The dialogue box then sits
		# under their chest, and a smaller lens frames their head and shoulders instead of cutting them off.
		var head := view.affine_inverse() * (_point(shot) + Vector3.UP * (PERSON_HEIGHT - FACE + HEADROOM))
		var drop := deg_to_rad(lens / 2.0) - atan2(head.y, -head.z)
		view.basis *= Basis(Vector3.RIGHT, -drop * tight)
		if not Options.now.calm:
			view.origin += view.basis.x * sin(_talked_for * 0.6) * DRIFT * near
	elif drift_enabled:
		view.origin += view.basis.x * _talked_for * DRIFT * near
	view.basis = view.basis * Basis.from_euler(Vector3(-lean.y, -lean.x, 0) * deg_to_rad(FOLLOW))
	if _shake > 0.0:
		var jolt := _shake * _shake * deg_to_rad(SHAKE)
		view.basis = view.basis * Basis.from_euler(Vector3(randf_range(-jolt, jolt), randf_range(-jolt, jolt), 0))
	camera.global_transform = view.orthonormalized()


func _light() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.06, 0.06, 0.1)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.88, 1.0)
	environment.ambient_light_energy = 0.55
	var node := WorldEnvironment.new()
	node.environment = environment
	add_child(node)


## A plain ring of stands, until the game has a courtroom of its own.
func _stand_in(seats: int) -> Node3D:
	var room := Node3D.new()
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 5, 0)
	lamp.omni_range = 14.0
	lamp.light_energy = 3.0
	room.add_child(lamp)
	_box(room, Vector3(22, 0.2, 22), Vector3(0, -0.1, 0), 0.0, Color(0.28, 0.22, 0.22))
	for i in 24:
		var angle := i * TAU / 24
		_box(room, Vector3(2.7, 6, 0.3), Vector3(sin(angle), 0.3, cos(angle)) * 10.0, angle, Color(0.25, 0.27, 0.4).darkened(0.15 * (i % 2)))
	for i in seats:
		var angle := i * TAU / seats
		var out := Vector3(sin(angle), 0, cos(angle))
		var marker := Marker3D.new()
		marker.name = "seat_%d" % (i + 1)
		marker.position = out * STAND_IN_RADIUS
		room.add_child(marker)
		_box(room, Vector3(1.5, 0.9, 0.15), out * (STAND_IN_RADIUS - 0.55) + Vector3.UP * 0.45, angle, Color(0.45, 0.3, 0.2))
	return room


func _box(to: Node3D, size: Vector3, at: Vector3, turn: float, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation.y = turn
	to.add_child(node)

## A vertical, backlit panel recessed behind each witness.
func light_seats(material: Material) -> void:
	var panel := QuadMesh.new()
	panel.size = Vector2(4.6, 5.5)
	panel.material = material
	for marker in _room.find_children("seat_*", "Node3D", true, false):
		var seat: Vector3 = marker.global_position
		var outward := (seat - _centre) * Vector3(1, 0, 1)
		if outward.length_squared() < 0.01:
			continue
		var wall := MeshInstance3D.new()
		wall.mesh = panel
		add_child(wall)
		wall.global_position = seat + outward.normalized() * 1.6 + Vector3.UP * 1.75
		wall.look_at(wall.global_position + outward)
