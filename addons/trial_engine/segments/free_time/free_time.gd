extends "../../world/walk_segment.gd"
## Free time: talking costs nothing, but spending time with someone uses up one of a few slots.
## That moves their bond along, and is when bond events happen.

const BOND_FOR_GIFT := { loves = 3, likes = 2, neutral = 1, dislikes = 0 }

var _used := 0
var _given := {}  # who has had a gift during this free time


func status_text() -> String:
	return "%s: %d" % [ctx.content.term("time_left"), slots_left()]


func slots_left() -> int:
	return config.get("slots", 1) - _used


func progress() -> Dictionary:
	return { used = _used, given = _given.duplicate() }


func _carry_on(inside: Dictionary) -> void:
	_used = inside.get("used", 0)
	_given = inside.get("given", {})


func extra_action() -> Array:
	return [ctx.content.term("end_free_time"), finish.bind("done")]


func use_person(thing: Dictionary) -> void:
	var who: String = thing.name
	walker.look_close(room.point_of(thing), TALK_DISTANCE)
	var answers := []
	if thing.data.has("talk"):
		answers.append([ctx.content.term("talk"), play_thing.bind(thing, "talk")])
	answers.append([ctx.content.term("spend_time"), spend_time.bind(thing)])
	if not _given.has(who):
		answers.append([ctx.content.term("give_gift"), _choose_gift.bind(thing)])
	answers.append([ctx.content.term("leave"), func() -> void: pass])
	ask(_name(who), answers)
	walker.look_close(room.point_of(thing), TALK_DISTANCE)


## Uses a slot on someone: their next bond event if it is open, or else a quiet hour.
func spend_time(thing: Dictionary) -> void:
	var who: String = thing.name
	var event: Dictionary = ctx.state().next_bond_event(who, ctx.graph)
	_used += 1
	var points: Dictionary = ctx.state().belongings("bond_points")
	points.amount = points.get("amount", 0) + 1
	if event.is_empty():
		ctx.apply({ bond = { who: 1 } })
		toast(ctx.content.term("quiet_hour") % _name(who))
		_finish_thing(thing)
		return
	var scene: Variant = event.scene
	if scene is Dictionary:
		scene = scene.get(ctx.player(), scene.values()[0])
	var home := ctx
	# Bond scenes are looked up from the character's own folder.
	ctx = _segment_ctx.beside(ctx.content.find("character", who, home.from))
	play_scene(scene, thing, func() -> void:
		ctx = home
		ctx.state().bond_events(who)[event.id] = true
		_reward(who)
		_finish_thing(thing))


func give(thing: Dictionary, gift: String) -> void:
	var who: String = thing.name
	var taste := taste_of(who, gift)
	_given[who] = true
	ctx.apply({ take = gift, bond = { who: BOND_FOR_GIFT[taste] } })
	toast(ctx.content.term("gift_" + taste) % _name(who))
	keep()


## How a character feels about a gift: loves, likes, neutral or dislikes. A gift's own name beats its tags.
func taste_of(who: String, gift: String) -> String:
	var tastes: Dictionary = ctx.content.get_named("character", who).get("gifts", {})
	var names: Array = [[gift], ctx.content.get_named("gift", gift).get("tags", []).map(func(tag: String) -> String: return "tag." + tag)]
	for group: Array in names:
		for taste: String in ["loves", "likes", "dislikes"]:
			if group.any(func(name: String) -> bool: return name in tastes.get(taste, [])):
				return taste
	return "neutral"


func after_use() -> void:
	if slots_left() <= 0:
		ask(ctx.content.term("time_up"), [[ctx.content.term("next"), finish.bind("done")]])


func _choose_gift(thing: Dictionary) -> void:
	var gifts: Dictionary = ctx.state().belongings("gifts")
	var answers := []
	for gift: String in gifts:
		answers.append(["%s  x%d" % [ctx.content.get_named("gift", gift).get("name", gift), gifts[gift]], give.bind(thing, gift)])
	answers.append([ctx.content.term("leave"), func() -> void: pass])
	ask(ctx.content.term("give_gift") if gifts.size() > 0 else ctx.content.term("no_gifts"), answers)


## The last event with someone brings whatever their file promises.
func _reward(who: String) -> void:
	var bond: Dictionary = ctx.content.get_named("character", who).get("bond", {})
	if not bond.has("reward") or ctx.state().bond_events(who).size() < bond.get("event", []).size():
		return
	var names := []
	if bond.reward.has("gift"):
		ctx.apply({ give = bond.reward.gift })
		names.append(ctx.content.get_named("gift", bond.reward.gift).get("name", bond.reward.gift))
	if bond.reward.has("skill"):
		ctx.state().belongings("skills")[bond.reward.skill] = true
		names.append(ctx.content.get_named("skill", bond.reward.skill).get("name", bond.reward.skill))
	toast(ctx.content.term("reward") % ", ".join(names))


func _name(who: String) -> String:
	return ctx.content.get_named("character", who).get("name", who.capitalize())
