class_name FaultsPart extends Part
## Things that go wrong, each started and stopped by name: game.faults.start("feed", "p1:A").
## Any part can add a sort of fault in its begin().

var _sorts: Dictionary = {} # name -> { start: Callable(target), stop: Callable(target) }

func order() -> int: return 5
func fresh() -> Dictionary: return { active = {} } ## "feed A" -> { name, target, since }

func begin() -> void:
	add("feed", func(f: String) -> void: game.power.set_feed(f, false), func(f: String) -> void: game.power.set_feed(f, true))
	add("grid", func(_t: String) -> void: for f: String in game.power.feeds(): game.power.set_feed(f, false), func(_t: String) -> void: for f: String in game.power.feeds(): game.power.set_feed(f, true))

func add(name: String, start_it: Callable, stop_it: Callable) -> void: _sorts[name] = { start = start_it, stop = stop_it }
func has(name: String) -> bool: return _sorts.has(name)
func active() -> Array: return data.active.values()
func on(name: String, target := "") -> bool: return data.active.has(("%s %s" % [name, target]).strip_edges())

func start(name: String, target := "") -> bool:
	if not has(name) or on(name, target): return false
	data.active[("%s %s" % [name, target]).strip_edges()] = { name = name, target = target, since = game.state.hours }
	_sorts[name].start.call(target)
	game.touch("fault")
	game.happened.emit("fault", { name = name, target = target })
	return true

func stop(name: String, target := "") -> bool:
	if not on(name, target): return false
	data.active.erase(("%s %s" % [name, target]).strip_edges())
	_sorts[name].stop.call(target)
	game.touch("fault")
	game.happened.emit("fault_over", { name = name, target = target })
	return true
