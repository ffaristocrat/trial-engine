extends RefCounted
## Every number that affects feel, in one place. Changes are saved to tuning.cfg.

const Styles := preload("styles.gd")
const Motion := preload("motion.gd")

## section -> [key, label, default, min, max, step]. A choice between named things has the list as a 7th entry.
static var DEFS := {
	"aiming": [
		_choice("font", "Text: lettering", Styles.FONTS),
		_choice("sizes", "Text: sizes within a line", Styles.SIZES),
		["size_amount", "Text: how much sizes differ (x)", 1.0, 0.0, 2.5, 0.1],
		_choice("colors", "Text: colours", Styles.COLORS),
		_choice("strip", "Text: strip behind it", Styles.STRIPS),
		_choice("room", "Courtroom colour", Styles.ROOMS),
		_choice("own_styles", "Let lines override the defaults", ["No", "Yes"], 1.0),
		_choice("motion", "Motion: default", Motion.STYLES.keys().map(func(key: StringName) -> String: return str(key).capitalize())),
		_choice("by_word", "Motion: words arrive", ["All at once", "One by one"]),
		["word_delay", "Motion: time between words (s)", 0.07, 0.0, 0.5, 0.01],
		["enter_time", "Motion: time to arrive (s)", 0.3, 0.0, 1.5, 0.05],
		["exit_time", "Motion: time to leave (s)", 0.25, 0.0, 1.5, 0.05],
		["slide_angle", "Motion: angle (deg)", 6.0, -45.0, 45.0, 1.0],
		["drift", "Motion: drift when not sliding (m/s)", 0.12, 0.0, 1.0, 0.02],
		["bounce", "Motion: spring bounce (x)", 1.0, 0.1, 3.0, 0.1],
		["turns", "Motion: spin (turns)", 1.0, 0.25, 4.0, 0.25],
		["text_speed", "Motion: slide speed (m/s)", 2.0, 0.0, 6.0, 0.05],
		["statement_time", "Time for an average line (s)", 5.0, 1.5, 12.0, 0.25],
		["average_syllables", "Syllables in an average line", 15.0, 5.0, 30.0, 1.0],
		["length_effect", "How much length changes the time", 0.8, 0.0, 1.5, 0.05],
		["shortest_time", "Shortest time for any line (s)", 2.0, 0.5, 5.0, 0.25],
		["gap", "Pause between statements (s)", 0.35, 0.0, 2.0, 0.05],
		["text_size", "Text size (m)", 0.22, 0.1, 0.5, 0.01],
		["text_tilt", "Text turned away from you (x)", 1.0, 0.0, 3.0, 0.1],
		["camera_time", "Camera move time (s)", 0.55, 0.0, 2.0, 0.05],
		["text_start", "Text appears at this part of the move", 0.8, 0.0, 1.0, 0.05],
		["camera_distance", "Camera distance (m)", 4.2, 2.0, 9.0, 0.1],
		["camera_pull_back", "Pull back during a move (m)", 1.2, 0.0, 4.0, 0.1],
		["camera_drift", "Camera drift while talking (m/s)", 0.06, 0.0, 0.5, 0.01],
		["shot_variety", "Off-centre and tilted shots (x)", 1.0, 0.0, 3.0, 0.1],
		["camera_follow", "Camera turns towards reticle (deg)", 2.5, 0.0, 15.0, 0.5],
		["fov", "Field of view (deg)", 50.0, 30.0, 90.0, 1.0],
		["mouse_speed", "Reticle: mouse speed (x)", 1.0, 0.1, 4.0, 0.05],
		["pad_speed", "Reticle: stick speed (screens/s)", 1.1, 0.2, 4.0, 0.05],
		["pad_curve", "Reticle: stick curve (1 = linear)", 1.8, 1.0, 4.0, 0.1],
		["pad_deadzone", "Reticle: stick dead zone", 0.15, 0.0, 0.5, 0.01],
		["pad_smoothing", "Reticle: stick smoothing (s)", 0.04, 0.0, 0.3, 0.01],
		["pad_slowdown", "Reticle: stick slowdown on target", 0.35, 0.0, 0.9, 0.05],
		["hit_margin", "Extra room around the phrase (m)", 0.04, 0.0, 0.4, 0.01],
		_choice("show_areas", "Show hit areas", ["No", "Yes"]),
		["shot_time", "Shot travel time (s)", 0.14, 0.0, 0.8, 0.02],
		["reload_time", "Time between shots (s)", 0.35, 0.0, 2.0, 0.05],
		["focus_speed", "Time speed while slowed (x)", 0.35, 0.1, 1.0, 0.05],
		["hit_pause", "Freeze on a hit (s)", 0.1, 0.0, 0.5, 0.01],
		["shake", "Screen shake on a hit (deg)", 1.2, 0.0, 6.0, 0.1],
	],
	"walking": [
		["walk_speed", "Walking speed (m/s)", 3.2, 1.0, 8.0, 0.1],
		["run_speed", "Running speed (m/s)", 5.6, 1.0, 12.0, 0.1],
		["acceleration", "Speeding up (m/s²)", 24.0, 2.0, 100.0, 1.0],
		["deceleration", "Slowing down (m/s²)", 30.0, 2.0, 100.0, 1.0],
		["mouse_look", "Mouse look (deg per 100 px)", 12.0, 1.0, 50.0, 0.5],
		["pad_look", "Stick look speed (deg/s)", 170.0, 40.0, 400.0, 5.0],
		["pad_look_vertical", "Stick look: up and down (x)", 0.65, 0.2, 1.5, 0.05],
		["pad_curve", "Stick curve (1 = linear)", 1.8, 1.0, 4.0, 0.1],
		["pad_deadzone", "Stick dead zone", 0.15, 0.0, 0.5, 0.01],
		["pad_smoothing", "Stick look smoothing (s)", 0.04, 0.0, 0.3, 0.01],
		["invert_y", "Invert up and down (0 or 1)", 0.0, 0.0, 1.0, 1.0],
		["fov", "Field of view (deg)", 65.0, 40.0, 100.0, 1.0],
		["eye_height", "Eye height (m)", 1.55, 1.0, 2.0, 0.01],
		["bob_height", "Head bob (m)", 0.02, 0.0, 0.1, 0.005],
		["bob_stride", "Head bob: distance per step (m)", 0.8, 0.3, 2.0, 0.05],
		["turn_speed", "How fast characters turn to you (x)", 12.0, 0.5, 30.0, 0.5],
		["reach", "Reach (m)", 2.2, 0.8, 5.0, 0.1],
		["reach_angle", "How directly you must look (deg)", 22.0, 5.0, 60.0, 1.0],
		["examine_time", "Camera move to examine (s)", 0.45, 0.0, 2.0, 0.05],
		["examine_distance", "Distance when examining (m)", 0.8, 0.4, 2.0, 0.05],
		["talk_distance", "Distance when talking (m)", 1.4, 0.6, 3.0, 0.05],
		["text_rate", "Dialogue speed (letters/s)", 45.0, 10.0, 200.0, 5.0],
		["door_time", "Door opening time (s)", 0.45, 0.0, 2.0, 0.05],
	],
}

static var values := {}
static var path := ""
static var dirty := false


static func _choice(key: String, label: String, list: Array, default := 0.0) -> Array:
	return [key, label, default, 0.0, list.size() - 1.0, 1.0, Styles.names(list)]


## Reads the saved numbers. Tests pass their own path so they never touch the owner's.
static func load_values(from := "") -> void:
	path = from
	if path == "":
		# An exported game cannot write to its own files.
		path = "user://tuning.cfg" if OS.has_feature("template") else "res://feel_tests/tuning.cfg"
	values.clear()
	var file := ConfigFile.new()
	file.load(path)
	for section: String in DEFS:
		for def: Array in DEFS[section]:
			var saved := float(file.get_value(section, def[0], def[2]))
			values[section + "/" + def[0]] = clampf(saved, def[3], def[4])
	dirty = false


static func value(id: String) -> float:
	if values.is_empty():
		load_values()
	return values[id]


static func change(id: String, to: float) -> void:
	if value(id) != to:
		values[id] = to
		dirty = true


static func save() -> void:
	if not dirty:
		return
	var file := ConfigFile.new()
	for section: String in DEFS:
		for def: Array in DEFS[section]:
			file.set_value(section, def[0], snappedf(value(section + "/" + def[0]), 0.001))
	var error := file.save(path)
	if error != OK:
		push_error("Could not save %s: %s" % [path, error_string(error)])
		return
	dirty = false
