extends RefCounted
## How statements arrive, move and leave. Everything is worked out from the statement's age,
## so a motion can be changed while a statement is in the air.

const ENTRANCES := ["fade", "dash", "zoom", "spring", "spin", "drop"]
const SIDES := { left = Vector2.RIGHT, right = Vector2.LEFT, top = Vector2.DOWN, bottom = Vector2.UP }
const FAR := 5.0  # metres; far enough to be off screen

## Named motions. `travel` is the kind of movement in between: "across" crosses the whole screen,
## "drift" creeps, "grow" comes closer, "none" stays put.
const STYLES := {
	slide = { enter = "fade", travel = "across", exit = "fade" },
	dash = { enter = "dash", travel = "drift", exit = "dash" },
	zoom = { enter = "zoom", travel = "drift", exit = "zoom" },
	spring = { enter = "spring", travel = "drift", exit = "zoom" },
	spin = { enter = "spin", travel = "drift", exit = "spin" },
	drop = { enter = "drop", travel = "none", exit = "drop" },
	rush = { enter = "fade", travel = "grow", exit = "zoom" },
	still = { enter = "fade", travel = "none", exit = "fade" },
}


## Where the whole statement is at `age`, as { offset, scale, turn, seen }: metres, size, radians, opacity.
static func whole(motion: Dictionary, age: float, lifetime: float) -> Dictionary:
	var way := _way(motion)
	var pose := _pose()
	var from_middle := age - lifetime / 2.0
	match motion.travel:
		"across":
			pose.offset = way * motion.speed * from_middle
		"drift":
			pose.offset = way * motion.drift * from_middle
		"grow":
			pose.scale = lerpf(0.4, 1.25, clampf(age / lifetime, 0.0, 1.0))
	if not motion.by_word:
		pose = _join(pose, entrance(motion, age))
	var leaving: float = (age - (lifetime - motion.exit_time)) / maxf(motion.exit_time, 0.001)
	if leaving > 0.0:
		pose = _join(pose, _edge(motion.exit, minf(1.0 - leaving, 1.0), -way, motion, true))
	return pose


## One word's own movement while words arrive one by one.
static func word(motion: Dictionary, age: float, index: int) -> Dictionary:
	if not motion.by_word:
		return _pose()
	return entrance(motion, age - index * motion.word_delay)


static func entrance(motion: Dictionary, age: float) -> Dictionary:
	# A spring needs longer, so that its wobble can be seen.
	var time: float = motion.enter_time * (2.5 if motion.enter == "spring" else 1.0)
	return _edge(motion.enter, clampf(age / maxf(time, 0.001), 0.0, 1.0), _way(motion), motion, false)


## How far in a word is, from 0 to 1.
static func word_progress(motion: Dictionary, age: float, index: int) -> float:
	return clampf((age - index * motion.word_delay) / maxf(motion.enter_time, 0.001), 0.0, 1.0) if motion.by_word else 1.0


## `x` runs from 0, not there, to 1, settled. `way` points from where it comes to where it settles.
static func _edge(kind: String, x: float, way: Vector2, motion: Dictionary, leaving: bool) -> Dictionary:
	var pose := _pose()
	var eased := 1.0 - pow(1.0 - x, 3.0)
	pose.seen = clampf(x * 3.0, 0.0, 1.0)
	match kind:
		"fade":
			pose.seen = x
		"dash":
			pose.offset = -way * FAR * (1.0 - eased)
			pose.seen = 1.0
		"zoom":
			pose.scale = eased
		"spring":
			pose.scale = 1.0 - pow(2.0, -8.0 * x / maxf(motion.bounce, 0.05)) * cos(x * PI * 4.0) if x < 1.0 else 1.0
		"spin":
			pose.scale = eased
			pose.turn = (1.0 - eased) * TAU * motion.turns * (-1.0 if leaving else 1.0)
		"drop":
			# In from above with a bounce, out through the floor.
			pose.offset.y = -2.5 * pow(1.0 - x, 2.0) if leaving else 2.5 * (1.0 - _bounce(x))
	return pose


static func _bounce(x: float) -> float:
	if x < 0.55:
		return pow(x / 0.55, 2.0)
	if x < 0.85:
		return 1.0 - 0.12 * (1.0 - pow((x - 0.7) / 0.15, 2.0))
	return 1.0 - 0.03 * (1.0 - pow((x - 0.925) / 0.075, 2.0))


## The direction of travel in the statement's own plane, where up is positive. The statement is already
## tilted, so moving along its own line makes it cross the screen at that angle.
static func _way(motion: Dictionary) -> Vector2:
	var way: Vector2 = SIDES[motion.from]
	return Vector2(way.x, -way.y)


static func _pose() -> Dictionary:
	return { offset = Vector2.ZERO, scale = 1.0, turn = 0.0, seen = 1.0 }


static func _join(a: Dictionary, b: Dictionary) -> Dictionary:
	return { offset = a.offset + b.offset, scale = a.scale * b.scale, turn = a.turn + b.turn, seen = a.seen * b.seen }
