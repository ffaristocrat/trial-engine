@tool
extends EditorPlugin
## Adds the engine's authoring tools to the Godot editor.

const Content := preload("content/content.gd")
const Highlighter := preload("editor/toml_highlighter.gd")
const StoryPanel := preload("editor/story_panel.gd")
const Workspace := preload("editor/workspace.gd")
const Exporter := preload("editor/exporter.gd")
const Translating := preload("content/translation.gd")
const TRANSLATE := "Update Story Translations"

var _highlighter: Highlighter
var _panel: StoryPanel
var _workspace: Workspace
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
	# Godot 4.8 tells docks apart by title, so neither may be called "Story", as the bottom panel once was.
	add_control_to_bottom_panel(_panel, "Story Checks")
	_workspace = Workspace.new()
	EditorInterface.get_editor_main_screen().add_child(_workspace)
	_make_visible(false)
	_panel.file_opened.connect(func(file: String, line: int) -> void:
		EditorInterface.set_main_screen_editor(_get_plugin_name())
		_workspace.open_file(file, line))
	_exporter = Exporter.new()
	add_export_plugin(_exporter)
	add_tool_menu_item(TRANSLATE, _update_translations)


## Writes translations/template.pot, and brings every language there up to date.
func _update_translations() -> void:
	var content := Content.new()
	content.open()
	if not content.problems.is_empty():
		push_error("Story: mend the mistakes in Story Checks first")
		return
	print("Translations: %d texts in translations/template.pot" % Translating.write_template(content))
	for language: String in Translating.files(content):
		var done := Translating.update(content, language)
		print("  %s: %d of %d done, %d to check" % [language, done.done, done.total, done.unsure])


func _exit_tree() -> void:
	remove_tool_menu_item(TRANSLATE)
	EditorInterface.get_script_editor().unregister_syntax_highlighter(_highlighter)
	remove_control_from_bottom_panel(_panel)
	_panel.queue_free()
	_workspace.queue_free()
	remove_export_plugin(_exporter)


func _has_main_screen() -> bool:
	return true


func _make_visible(shown: bool) -> void:
	if _workspace != null:
		_workspace.visible = shown


func _get_plugin_name() -> String:
	return "Story Editor"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("GraphEdit", "EditorIcons")


func _save_external_data() -> void:
	if _workspace != null:
		_workspace.save()
