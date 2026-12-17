@tool
extends RefCounted
## Tells whether any file of a game has been saved, added or removed, whatever editor did it.

const KINDS := ["toml", "tscn", "po"]


## A number that changes whenever the files do.
static func stamp(folder: String) -> int:
	var found := [0, 0]
	_scan(folder, found)
	return hash(found)


static func _scan(folder: String, found: Array) -> void:
	for name in DirAccess.get_directories_at(folder):
		if not name.begins_with("."):
			_scan(folder.path_join(name), found)
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() in KINDS:
			found[0] = maxi(found[0], FileAccess.get_modified_time(folder.path_join(name)))
			found[1] += 1
