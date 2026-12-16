@tool
extends EditorSyntaxHighlighter
## Colours TOML files in Godot's text editor.

const ROLES := {
	1: "text_editor/theme/highlighting/comment_color",
	2: "text_editor/theme/highlighting/keyword_color",  # [section]
	3: "text_editor/theme/highlighting/string_color",
	4: "text_editor/theme/highlighting/member_variable_color",  # a key
	5: "text_editor/theme/highlighting/number_color",
	6: "text_editor/theme/highlighting/symbol_color",
}

static var _pattern := RegEx.create_from_string(
		"(#.*)|(^\\s*\\[\\[?[^\\]=]+\\]\\]?(?=\\s*(?:#|$)))|(\"(?:[^\"\\\\]|\\\\.)*\"?|'[^']*'?)|([A-Za-z0-9_.\\-]+(?=\\s*=))|(\\b(?:true|false)\\b|[+-]?\\b\\d[\\d_.]*\\b)|([\\[\\]{}=,])")


func _get_name() -> String:
	return "TOML"


func _get_supported_languages() -> PackedStringArray:
	return ["toml", "TextFile"]


func _create() -> EditorSyntaxHighlighter:
	return get_script().new()


func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var settings := EditorInterface.get_editor_settings()
	var plain := { color = settings.get_setting("text_editor/theme/highlighting/text_color") }
	var out := {}
	for found in _pattern.search_all(get_text_edit().get_line(line)):
		for role: int in ROLES:
			if found.get_start(role) >= 0:
				out[found.get_start(role)] = { color = settings.get_setting(ROLES[role]) }
				if not out.has(found.get_end(role)):
					out[found.get_end(role)] = plain
	return out
