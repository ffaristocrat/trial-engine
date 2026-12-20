extends Node3D
## One room as the player sees it: its scene, the people in it, and what can be used there.

const Portraits := preload("../stage/portraits.gd")
const StandInRoom := preload("stand_in_room.gd")

const PERSON_HEIGHT := 1.7
const TURN_SPEED := 12.0
const REACH := 2.2
const REACH_ANGLE := 22.0  # degrees from the middle of the screen
const DOOR_HEIGHT := 1.2

var scene: Node3D
## What can be used: { name, kind, data, node, aim }. `kind` is "exit", "cast" or "spots", and `aim` is
## where to look, in the node's own space.
var things: Array[Dictionary] = []

var _people := {}  # character -> Sprite3D


## `world_room` is this room's part of the world file. `others` are the arrival points that other rooms
## use here, which a stand-in room needs to know.
func build(room: Dictionary, path: String, world_room: Dictionary, cast: Dictionary, others: Array, ctx: SegmentContext) -> void:
	var file: String = ctx.content.asset(room.get("scene", ""), path)
	var spots: Dictionary = room.get("spots", {}).merged(world_room.get("spots", {}), true)
	if file != "":
		scene = load(file).instantiate()
	else:
		scene = StandInRoom.new(room.get("exits", {}).keys(), spots.keys(),
				cast.values().map(func(person: Dictionary) -> String: return person.get("at", "")), others)
	add_child(scene)
	_light()
	_apply_variant(room.get("variants", {}).get(world_room.get("variant", ""), {}))
	for name: String in room.get("exits", {}):
		# The marker is where you stand on arriving, facing into the room, so the door is behind it.
		_add(name, "exit", room.exits[name], marker(name), Vector3(0, DOOR_HEIGHT, 0.6))
	for name: String in spots:
		_add(name, "spots", spots[name], marker(name), Vector3.ZERO)
	var portraits := Portraits.new(ctx.content)
	for name: String in cast:
		var height := float(ctx.content.get_named("character", name).get("height", PERSON_HEIGHT))
		var person := Sprite3D.new()
		var picture := portraits.picture(name, cast[name].get("pose", "default"), ctx.state().data.status.get(name, ""))
		person.texture = picture
		person.pixel_size = height / picture.get_height()
		person.offset.y = picture.get_height() / 2.0
		person.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		person.shaded = true
		person.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(person)
		person.global_position = marker(cast[name].get("at", "")).global_position
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.28
		capsule.height = maxf(height, capsule.radius * 2)
		shape.shape = capsule
		shape.position.y = capsule.height / 2
		body.add_child(shape)
		person.add_child(body)
		_people[name] = person
		_add(name, "cast", cast[name], person, Vector3(0, height * 0.82, 0))


## A named marker in the room's scene. If it is missing, the room's own origin.
func marker(title: String) -> Node3D:
	var found: Node = scene.find_child(title, true, false) if title != "" else null
	if found is Node3D:
		return found
	if title != "":
		push_warning("The room has no marker called '%s'" % title)
	return scene


func point_of(thing: Dictionary) -> Vector3:
	return (thing.node as Node3D).global_transform * (thing.aim as Vector3)


## The usable thing nearest to where the camera points, within reach and not behind something.
func focus(camera: Camera3D, player: CharacterBody3D, open: Callable, far := false) -> Dictionary:
	var best := {}
	var best_angle := deg_to_rad(REACH_ANGLE)
	var ahead := -camera.global_basis.z
	for thing in things:
		if not open.call(thing):
			continue
		var point := point_of(thing)
		if thing.kind == "exit":
			# Standing right at a door still counts, whatever part of it you look at.
			point.y = clampf(camera.global_position.y + ahead.y, 0.3, 2.0) + (thing.node as Node3D).global_position.y
		var to := point - camera.global_position
		if (not far and to.length() > REACH) or ahead.angle_to(to) > best_angle:
			continue
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position + to * 0.9, 1, [player.get_rid()])
		var struck := get_world_3d().direct_space_state.intersect_ray(ray)
		if not struck.is_empty() and not (thing.node as Node).is_ancestor_of(struck.collider) and to.length() - struck.position.distance_to(camera.global_position) > 0.5:
			continue
		best = thing
		best_angle = ahead.angle_to(to)
	return best


func face(camera: Camera3D, delta: float) -> void:
	for person: Sprite3D in _people.values():
		var to := camera.global_position - person.global_position
		person.rotation.y = lerp_angle(person.rotation.y, atan2(to.x, to.z), 1.0 - exp(-delta * TURN_SPEED))


func _add(title: String, kind: String, data: Dictionary, node: Node3D, aim: Vector3) -> void:
	things.append({ name = title, kind = kind, data = data, node = node, aim = aim })


func _apply_variant(variant: Dictionary) -> void:
	for shown: bool in [true, false]:
		for title: String in variant.get("show" if shown else "hide", []):
			var node: Node = scene.find_child(title, true, false)
			if node is Node3D:
				node.visible = shown
				# Something hidden should not be bumped into either.
				for shape in node.find_children("*", "CollisionShape3D", true, false):
					shape.disabled = not shown


## Rooms may bring their own environment. Those that do not get a plain one, so that nothing is black.
func _light() -> void:
	if not scene.find_children("*", "WorldEnvironment", true, false).is_empty():
		return
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.04, 0.045, 0.07)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.88, 1.0)
	environment.ambient_light_energy = 0.5
	var node := WorldEnvironment.new()
	node.environment = environment
	add_child(node)
