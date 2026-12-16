extends Control
## Picks a feel test. Browsers also need a press here before they allow sound and mouse capture.

const Controls := preload("controls.gd")


func _ready() -> void:
	Controls.setup()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 16)
	center.add_child(list)
	var title := Label.new()
	title.text = "Feel tests"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	list.add_child(title)
	for entry: Array in [["Aiming", "aiming_test"], ["Walking", "walking_test"]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size = Vector2(320, 64)
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(func() -> void:
			get_tree().change_scene_to_file("res://feel_tests/%s.tscn" % entry[1]))
		list.add_child(button)
		if entry[1] == "aiming_test":
			button.grab_focus()
