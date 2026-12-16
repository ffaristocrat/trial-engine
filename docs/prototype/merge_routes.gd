extends SceneTree
## Shows how the real route bot can stay fast on long trials: two routes count as one
## as soon as no later condition can tell them apart.
## Run from the repository root: godot --headless --path docs/prototype -s merge_routes.gd

const Conditions := preload("conditions.gd")

func _init() -> void:
	for remembered in [0, 6, 10]: _try(20, remembered)
	quit()

## Builds a trial with `forks` two-way choices, where the first few are asked about again at the end.
func _make(forks: int, remembered: int) -> Dictionary:
	var seg := {}
	for i in forks:
		var after := "ask_%d" % (i + 1) if i + 1 < forks else ("check_0" if remembered > 0 else "over")
		seg["ask_%d" % i] = {on = {a = "left_%d" % i, b = "right_%d" % i}}
		seg["left_%d" % i] = {set = "f%d" % i, next = after}
		seg["right_%d" % i] = {next = after}
	for i in remembered:
		var after := "check_%d" % (i + 1) if i + 1 < remembered else "over"
		seg["check_%d" % i] = {next = [{when = "flag.f%d" % i, to = "extra_%d" % i}, {to = after}]}
		seg["extra_%d" % i] = {next = after}
	seg["over"] = {}
	return seg

func _try(forks: int, remembered: int) -> void:
	var seg := _make(forks, remembered)
	var started := Time.get_ticks_usec()
	var asked := {}                                        # flags that some condition reads
	for s in seg.values(): if s.get("next") is Array: for r in s.next: for n in Conditions.names(r.get("when", "")): asked[n] = true
	var seen := {}
	var todo := [["ask_0", {}]]
	while todo.size() > 0:
		var now: Array = todo.pop_back()
		var s: Dictionary = seg[now[0]]
		var flags: Dictionary = now[1].duplicate()
		if s.has("set") and asked.has("flag." + s.set): flags["flag." + s.set] = true    # forget the rest
		var names := flags.keys()
		names.sort()
		var situation := "%s|%s" % [now[0], ",".join(names)]
		if seen.has(situation): continue
		seen[situation] = true
		if s.has("on"): for t in s.on.values(): todo.append([t, flags])
		elif s.get("next") is Array:
			for r in s.next:
				if not r.has("when") or Conditions.eval(r.when, func(n): return flags.has(n)): todo.append([r.to, flags]); break
		elif s.has("next"): todo.append([s.next, flags])
	print("%d segments, %d routes, %d choices remembered: %d situations checked in %.0f ms" % [seg.size(), 1 << forks, remembered, seen.size(), (Time.get_ticks_usec() - started) / 1000.0])
