class_name FaultsPart extends Part
## Things that go wrong, each started and stopped by name: game.faults.start("feed", "p1:A").
## Any part can add a sort of fault in its begin(). Nothing starts by itself unless a rule such as `breakdowns` or
## `grid_cuts` says so: normally trouble comes from the player, a test, the sandbox or a rescue.

var _sorts: Dictionary = {} # name -> { name, start, stop, title, group, on, targets }

func order() -> int: return 5
func fresh() -> Dictionary: return { active = {}, luck = 1 } ## "feed p1:A" -> { name, target, since }. luck: where the dice are

func seed_game() -> void: data.luck = randi()

func loaded() -> void:
	for k in data.active.keys():
		var f: Variant = data.active[k]
		if not (f is Dictionary and f.get("name") is String and f.get("target") is String and f.get("since") is float and has(f.name) and k == _key(f.name, f.target)): data.active.erase(k)

func undone(was: Dictionary) -> void: game.state.parts[id] = was # undo takes back what the player did, not what broke

## `start` and `stop` are called with the target, and with the strength from 0 to 1 if they take a second value.
## `start` may return false: that cannot break here. `more`: title, group, on (what it happens to), targets (Callable -> Array).
func add(name: String, start_it: Callable, stop_it: Callable, more := {}) -> void:
	_sorts[name] = { name = name, start = start_it, stop = stop_it, title = name.capitalize(), group = "other", on = "", targets = Callable() }.merged(more, true)
func has(name: String) -> bool: return _sorts.has(name)
## Every sort there is: [{ name, title, group, on }].
func list() -> Array: return _sorts.values()
## What this fault can happen to now. [""] when it needs no target.
func targets(name: String) -> Array: return _sorts[name].targets.call() if has(name) and _sorts[name].targets.is_valid() else [""]

static func _key(name: String, target: String) -> String: return ("%s %s" % [name, target]).strip_edges()
func active() -> Array: return data.active.values()
func on(name: String, target := "") -> bool: return data.active.has(_key(name, target))

func start(name: String, target := "", strength := 1.0) -> bool:
	if not has(name) or on(name, target): return false
	var key := _key(name, target)
	data.active[key] = { name = name, target = target, since = game.state.hours }
	var f: Callable = _sorts[name].start
	var got: Variant = f.call(target, strength) if f.get_argument_count() > 1 else f.call(target)
	if got is bool and not got:
		data.active.erase(key)
		return false
	game.touch("fault")
	game.happened.emit("fault", { name = name, target = target })
	return true

func stop(name: String, target := "") -> bool:
	if not on(name, target): return false
	data.active.erase(_key(name, target))
	_sorts[name].stop.call(target)
	game.touch("fault")
	game.happened.emit("fault_over", { name = name, target = target })
	return true

## The player repaired it, so there is nothing left to stop.
func over(name: String, target := "") -> void:
	if data.active.erase(_key(name, target)): game.happened.emit("fault_over", { name = name, target = target })

## A number from 0 up to 1. The dice are part of the save, so an opened save goes on the same way.
func roll() -> float: # splitmix64
	data.luck += -7046029254386353131
	var z: int = data.luck
	z = (z ^ ((z >> 30) & 0x3FFFFFFFF)) * -4658895280553007687
	z = (z ^ ((z >> 27) & 0x1FFFFFFFFF)) * -7723592293110705685
	z = z ^ ((z >> 31) & 0x1FFFFFFFF)
	return ((z >> 11) & 0x1FFFFFFFFFFFFF) / 9007199254740992.0
