extends Node
## Hears the keys of the testing tools before anything else does. Input goes to the last child first, so
## this stays the last one of its parent: some screens, such as the title, take any key that is pressed.

signal pressed(action: String)

const ACTIONS := ["trial_feedback", "trial_scenes"]


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	get_parent().child_entered_tree.connect(func(child: Node) -> void:
		if child != self:
			_go_last.call_deferred())


func _go_last() -> void:
	if is_inside_tree():
		get_parent().move_child(self, -1)


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	for action: String in ACTIONS:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			pressed.emit(action)
			return
