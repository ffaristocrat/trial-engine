extends Control
## A short film shot inside one of the game's rooms: the camera glides from one view to another.

signal finished

@export var room: PackedScene
@export var seconds := 6.0
@export var from := Vector3.ZERO
@export var to := Vector3.ZERO
@export var looking_from := Vector3.ZERO
@export var looking_to := Vector3.ZERO
@export var shown: PackedStringArray = []
@export var hidden_parts: PackedStringArray = []

var _camera := Camera3D.new()


func _ready() -> void:
	var scene := room.instantiate()
	add_child(scene)
	for title in shown:
		scene.find_child(title).visible = true
	for title in hidden_parts:
		scene.find_child(title).visible = false
	_camera.fov = 50
	add_child(_camera)
	_camera.make_current()
	_move(0.0)
	var glide := create_tween()
	glide.tween_method(_move, 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	glide.tween_callback(finished.emit)


func _move(done: float) -> void:
	_camera.look_at_from_position(from.lerp(to, done), looking_from.lerp(looking_to, done))
