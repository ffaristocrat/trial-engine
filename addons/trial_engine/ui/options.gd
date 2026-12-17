@tool
extends RefCounted
## Choices that belong to the player rather than to a save, accessibility aids among them. The player
## screen loads them at the start, and the options page changes them.

const DEFAULTS := {
	language = "",  # "" = not chosen yet, so the computer's own if there is a translation
	# Reading
	text_size = 1.0,
	text_speed = "normal",
	auto_read = false,
	calm = false,  # no shaking, spinning or flying text
	captions = false,
	# Aids. They change settings the same way skills do; see `adjust`.
	time = "normal",
	pace = 1.0,
	aim_help = false,
	hold_to_mash = false,
	no_losing = false,
	can_skip = false,
	# Sound, picture and controls
	music = 1.0,
	sounds = 1.0,
	voices = 1.0,
	look_speed = 1.0,
	invert_look = false,
	full_screen = false,
	keys = {},  # action -> { key, pad }, as controls.gd writes them
}
const SPEEDS := { slow = 0.5, normal = 1.0, fast = 2.0, instant = 1000.0 }
const BUSES := { music = "Music", sounds = "Sounds", voices = "Voices" }

static var now := DEFAULTS.duplicate(true)
## Seconds between the game playing a sound and the player hearing it, beyond what the system reports.
static var sound_delay := 0.0


static func reset() -> void:
	now = DEFAULTS.duplicate(true)


## A setting of a segment type, after the player's own aids. `settings` without a place here stay as they are.
static func adjust(setting: String, value: Variant) -> Variant:
	if value == null:
		return null
	var slow: float = now.pace
	match setting:
		"text_speed", "letter_speed", "road_speed":
			return value * slow
		"phrase_time", "window":
			return value / slow
		"time_limit", "time_scale", "clash_time", "final_time":
			return value * 2.0 if now.time == "longer" else value
		"hit_margin":
			return value + (0.08 if now.aim_help else 0.0)
		"aim_sway":
			return 0 if now.aim_help else value
		"free_aim":
			return true if now.aim_help else value
	return value


## True if clocks should not run at all.
static func no_clock() -> bool:
	return now.time == "none" or now.no_losing


static func letters_per_second(usual: float) -> float:
	return usual * SPEEDS.get(now.text_speed, 1.0)


## The sound channels, each with the player's volume.
static func set_volumes() -> void:
	for name: String in BUSES:
		var index := AudioServer.get_bus_index(BUSES[name])
		if index < 0:
			index = AudioServer.bus_count
			AudioServer.add_bus(index)
			AudioServer.set_bus_name(index, BUSES[name])
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(now[name], 0.0001)))
		AudioServer.set_bus_mute(index, now[name] <= 0.0)


static func set_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if full != now.full_screen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if now.full_screen else DisplayServer.WINDOW_MODE_WINDOWED)
