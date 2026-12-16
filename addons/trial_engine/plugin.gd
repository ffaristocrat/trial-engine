@tool
extends EditorPlugin
## Adds the engine's authoring tools to the Godot editor.

const Content := preload("content/content.gd")
const Highlighter := preload("editor/toml_highlighter.gd")
const StoryPanel := preload("editor/story_panel.gd")
const Exporter := preload("editor/exporter.gd")

var _highlighter: Highlighter
var _panel: StoryPanel
var _exporter: Exporter


func _enter_tree() -> void:
	if not ProjectSettings.has_setting(Content.SETTING):
		ProjectSettings.set_setting(Content.SETTING, "res://game/game.toml")
	ProjectSettings.set_initial_value(Content.SETTING, "res://game/game.toml")
	ProjectSettings.set_as_basic(Content.SETTING, true)
	ProjectSettings.add_property_info({ name = Content.SETTING, type = TYPE_STRING, hint = PROPERTY_HINT_FILE, hint_string = "*.toml" })
	_highlighter = Highlighter.new()
	EditorInterface.get_script_editor().register_syntax_highlighter(_highlighter)
	_panel = StoryPanel.new()
	add_control_to_bottom_panel(_panel, "Story")
	_exporter = Exporter.new()
	add_export_plugin(_exporter)


func _exit_tree() -> void:
	EditorInterface.get_script_editor().unregister_syntax_highlighter(_highlighter)
	remove_control_from_bottom_panel(_panel)
	_panel.queue_free()
	remove_export_plugin(_exporter)
