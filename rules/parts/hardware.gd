class_name HardwarePart extends Part
## Parts that wear out and break: disks, fans, power supplies and memory. The parts themselves are in d.parts and on the
## shelf of the workbench, see bench.gd. This file says when one breaks, what that does to its machine, and swaps it.
## A place is written as on the workbench: "disk3", "psu1". A part is "ok", "worn" (it complains, and goes on for now),
## "dead", or "new" for a disk that is still being filled from the others.

const SORTS := { disk = "disk", fan = "fan", psu = "power supply", mem = "memory stick", loop = "pump" }

func order() -> int: return 12

func rules() -> Dictionary:
	return {
		breakdowns = 0.0, ## parts that fail by themselves: 0 never, 1 as often as in life, 10 ten times as often
		part_year = 800.0, ## game hours in which a part ages a year
		part_life = 8.0, ## years until it is worn out
		disk_fails = 0.014, fan_fails = 0.008, psu_fails = 0.01, mem_fails = 0.005, loop_fails = 0.01, ## chance in a year at 25 degrees, when new. It doubles every 10 degrees
		disk_warns = 0.7, fan_warns = 0.8, psu_warns = 0.2, mem_warns = 0.8, loop_warns = 0.8, ## how often it complains before it dies
		warn_least = 60.0, warn_most = 180.0, ## hours it complains
		hot_swap = true, ## disks, fans and power supplies may come out while the machine runs
		rebuild_seconds = 60.0, ## to fill a new hard disk
		restore_seconds = 60.0, ## to copy a backup back
	}

func choices() -> Dictionary:
	return { breakdowns = { group = "Trouble", name = "Parts fail by themselves", options = [[0.0, "never"], [1.0, "now and then, as in life"], [5.0, "often"], [20.0, "all the time"]] } }

func fresh() -> Dictionary:
	return {
		hurt = {}, ## machines with a broken part in them
		worn = {}, ## part id -> hours it has left
		filling = {}, ## part id of a new disk -> seconds it has been filling
		gone = {}, ## machine -> { place -> sort } of disks that were taken out and held data
		run = {}, ## machine -> hours it ran that are not in the wear of its parts yet
		lost = {}, ## machines that lost their data
		left = {}, ## machine -> seconds until its backup is back
	}

func begin() -> void:
	for sort: String in SORTS:
		game.faults.add(_fault(sort), func(m: String, strength: float) -> bool:
			var d := game.device(m)
			for place: String in places(d, sort):
				if state(d.parts[place]) not in ["ok", "new"]: continue
				if strength < 0.5: warn(m, place, lerpf(game.rules.warn_most, game.rules.warn_least, strength))
				else: kill(m, place)
				return true
			return false, func(m: String) -> void: _heal(m, sort),
			{ title = "A %s fails" % SORTS[sort], group = "hardware", on = "machine", targets = func() -> Array:
				return game.devices().filter(func(d: Dictionary) -> bool: return not places(d, sort).is_empty()).map(func(d: Dictionary) -> String: return d.id) })
	game.happened.connect(_on)
	var story := game.part("story")
	if story and story.has_method("explain"): story.explain("machine", _story)

func loaded() -> void:
	for list: String in ["worn", "filling", "run", "left"]: for k in data[list].keys(): if not k is String or not data[list][k] is float or not is_finite(data[list][k]) or data[list][k] < 0.0: data[list].erase(k)
	for k in data.lost.keys(): if not k is String or not data.lost[k] is bool: data.lost.erase(k)
	for m in data.gone.keys():
		if not (m is String and data.gone[m] is Dictionary): data.gone.erase(m); continue
		for place in data.gone[m].keys(): if not (place is String and data.gone[m][place] is String and game.bench.sorts.has(data.gone[m][place])): data.gone[m].erase(place)
	_look_again()

func _look_again() -> void:
	data.hurt = {}
	for d: Dictionary in game.devices(): _mark_hurt(d)
	for m: String in data.gone.keys():
		var d := game.device(m)
		for place: String in data.gone[m].keys(): if d.get("parts", {}).has(place): data.gone[m].erase(place)
		if not d or data.gone[m].is_empty(): data.gone.erase(m)
func _mark_hurt(d: Dictionary) -> void:
	if d.get("parts", {}).values().any(func(p: Dictionary) -> bool: return p.broken): data.hurt[d.id] = true
	else: data.hurt.erase(d.id)

## Parts go back to where they were, but nothing gets younger. What broke is written into the older states too, see _by_itself.
func undone(was: Dictionary) -> void:
	was.gone.merge(data.gone)
	game.state.parts[id] = was
	_look_again()

# ---------- questions ----------

static func _fault(sort: String) -> String: return { mem = "memory", loop = "pump" }.get(sort, sort) ## its name as a trouble
func places(d: Dictionary, sort: String) -> Array: return d.get("parts", {}).keys().filter(func(place: String) -> bool: return BenchPart.goes(place) == sort)
func state(p: Dictionary) -> String: return "dead" if p.broken else "worn" if data.worn.has(p.id) else "new" if data.filling.has(p.id) else "ok"
## Is the part in this place broken?
func dead(d: Dictionary, place: String) -> bool: return data.hurt.has(d.id) and d.get("parts", {}).get(place, {}).get("broken", false)
## How far a part in a machine is worn, 0 to 1.
func wear(d: Dictionary, place: String) -> float: return minf(1.0, d.parts[place].wear + data.run.get(d.id, 0.0) / _life())
func _life() -> float: return game.rules.part_year * game.rules.part_life
func _dead(d: Dictionary, sort: String) -> int: return places(d, sort).filter(func(place: String) -> bool: return d.parts[place].broken).size() if data.hurt.has(d.id) else 0

## How many disks this machine can lose without losing its data.
func survives(d: Dictionary) -> int:
	var base := game.catalog.kind(d.kind)
	return d.get("guard", base.build.guard) if base.build else 0
## Its disks together: "none", "ok", "rebuilding", "degraded" (a disk is missing or dead) or "lost".
func array(d: Dictionary) -> String:
	if data.lost.has(d.id): return "lost"
	var all := places(d, "disk")
	if not all and not data.gone.has(d.id): return "none"
	if data.gone.has(d.id) or _dead(d, "disk"): return "degraded"
	return "rebuilding" if data.filling and all.any(func(place: String) -> bool: return data.filling.has(d.parts[place].id)) else "ok"
func dead_fans(d: Dictionary) -> float: return float(_dead(d, "fan")) / places(d, "fan").size() if data.hurt.has(d.id) and places(d, "fan") else 0.0
## The share of its memory that works.
func memory(d: Dictionary) -> float: return 1.0 - float(_dead(d, "mem")) / places(d, "mem").size() if data.hurt.has(d.id) and places(d, "mem") else 1.0
## Why it cannot work: "parts", "data", "restoring" or "".
func trouble(d: Dictionary) -> String:
	if game.kind(d).lacks: return "parts"
	return "data" if data.lost.has(d.id) else "restoring" if data.left.has(d.id) else ""

## Everything in a machine that wants attention: [{ place, sort, state }]. `sort` is what belongs there. state: dead, worn or empty.
func wrong(d: Dictionary) -> Array:
	var out := []
	for place: String in d.get("parts", {}):
		var s := state(d.parts[place])
		if s in ["dead", "worn"] and SORTS.has(BenchPart.goes(place)): out.append({ place = place, sort = d.parts[place].sort, state = s })
	for place: String in data.gone.get(d.id, {}): out.append({ place = place, sort = data.gone[d.id][place], state = "empty" })
	return out

# ---------- what happens to parts ----------

## Nature does this, not the player: an undo afterwards leaves it as it is.
func _by_itself(work: Callable) -> void: game.act_as("nature", work)

func warn(m: String, place: String, hours := 120.0) -> void:
	var p: Dictionary = game.device(m).parts[place]
	if state(p) in ["dead", "worn"]: return
	data.worn[p.id] = hours
	game.touch("hardware")
	game.happened.emit("part_worn", { device = m, place = place, part = p.id })

func kill(m: String, place: String) -> void:
	var p: Dictionary = game.device(m).parts[place]
	if p.broken: return
	_by_itself(func() -> void: p.broken = true)
	data.worn.erase(p.id)
	data.filling.erase(p.id)
	data.hurt[m] = true
	var lost := _check_data(m)
	game.touch("hardware")
	if BenchPart.goes(place) == "mem": game.power.restart(m) # a memory error crashes a machine. It comes back with less
	game.happened.emit("part_dead", { device = m, place = place, part = p.id })
	if lost: game.happened.emit("data_lost", { device = m })

func _check_data(m: String) -> bool: ## too many disks gone: the data is gone
	var d := game.device(m)
	if data.lost.has(m) or not data.run.has(m): return false # a machine that never ran holds nothing
	var bad: int = _dead(d, "disk") + data.gone.get(m, {}).size() + places(d, "disk").filter(func(place: String) -> bool: return data.filling.has(d.parts[place].id)).size()
	if bad <= survives(d): return false
	data.lost[m] = true
	data.left.erase(m)
	return true

func _heal(m: String, sort: String) -> void: ## a fault is taken away again, as if it never was
	var d := game.device(m)
	for place: String in places(d, sort):
		var p: Dictionary = d.parts[place]
		data.worn.erase(p.id)
		if p.broken: _by_itself(func() -> void: p.broken = false)
	_mark_hurt(d)
	if sort == "disk" and not data.gone.has(m): data.lost.erase(m)

func _on(what: String, info: Dictionary) -> void:
	match what:
		"part_out":
			var d := game.device(info.device)
			var p := game.bench.get_part(info.part)
			_mark_hurt(d)
			if BenchPart.goes(info.place) != "disk" or not p: return
			data.filling.erase(info.part)
			if data.run.has(d.id) and not data.lost.has(d.id): data.gone.get_or_add(d.id, {})[info.place] = p.sort
			if _check_data(d.id):
				game.touch("hardware")
				game.happened.emit("data_lost", { device = d.id })
		"part_in":
			var d := game.device(info.device)
			_mark_hurt(d)
			if BenchPart.goes(info.place) == "disk":
				_forget_gone(d.id, info.place)
				if data.run.has(d.id) and not data.lost.has(d.id) and survives(d) > 0 and not d.parts[info.place].broken: data.filling[info.part] = 0.0
			_settle(d)
			game.touch("hardware")
		"refit":
			_mark_hurt(game.device(info.device))
			data.gone.erase(info.device)
			_settle(game.device(info.device))
			game.touch("hardware")
func _forget_gone(m: String, place: String) -> void:
	if not data.gone.has(m): return
	data.gone[m].erase(place)
	if data.gone[m].is_empty(): data.gone.erase(m)

## Once the last bad part of a sort is replaced, that trouble is over.
func _settle(d: Dictionary) -> void:
	var bad := wrong(d).map(func(w: Dictionary) -> String: return BenchPart.goes(w.place))
	for sort: String in SORTS: if sort not in bad: game.faults.over(_fault(sort), d.id)

# ---------- the clock ----------

func tick(hours: float, seconds: float) -> void:
	for m: String in data.left.keys():
		if not game.device(m).get("on", false) or not game.power.powered(game.device(m)): continue
		data.left[m] -= seconds
		if data.left[m] > 0.0: continue
		data.left.erase(m)
		game.touch("hardware")
		game.happened.emit("backup_back", { device = m })
	if not each_second(): return
	hours *= 10.0
	for d: Dictionary in game.devices():
		if not d.has("parts") or game.power.watts(d) <= 0.0: continue
		data.run[d.id] = data.run.get(d.id, 0.0) + hours
		if data.run[d.id] > _life() / 200.0: # a machine that is looked at every minute need not be added up every minute
			for place: String in d.parts: d.parts[place].wear = wear(d, place)
			data.run[d.id] = 0.0
		if game.rules.breakdowns > 0.0: _maybe_break(d, hours)
	for i: String in data.worn.keys():
		var d := game.bench.home(i)
		if not d:
			if not game.bench.data.shelf.has(i): data.worn.erase(i)
		elif game.power.watts(d) > 0.0:
			data.worn[i] -= hours
			if data.worn[i] <= 0.0: kill(d.id, game.bench.place_of(i))
	var busy := {} # one disk of a machine at a time
	for i: String in data.filling.keys():
		var d := game.bench.home(i)
		if not d: data.filling.erase(i)
		elif game.power.running(d) and not busy.has(d.id):
			busy[d.id] = true
			data.filling[i] += maxf(0.25, game.kind(d).get("rebuild", 1.0))
			if data.filling[i] < game.rules.rebuild_seconds: continue
			data.filling.erase(i)
			game.touch("hardware")
			if array(d) == "ok": game.happened.emit("rebuilt", { device = d.id })
	for list: String in ["run", "lost", "left", "gone", "hurt"]: for m: String in data[list].keys(): if not game.device(m):
		data[list].erase(m)
		for sort: String in SORTS: game.faults.over(_fault(sort), m)

## Warmth doubles the chance every ten degrees, age adds to it, and a rebuild works the other disks hard.
func _maybe_break(d: Dictionary, hours: float) -> void:
	var warm: float = pow(2.0, (game.air.temp(d) - 25.0) / 10.0) * game.rules.breakdowns * hours / game.rules.part_year
	var sum := 0.0
	var odds := []
	var hard := 4.0 if array(d) == "rebuilding" else 1.0
	for place: String in d.parts:
		var sort := BenchPart.goes(place)
		if not SORTS.has(sort) or state(d.parts[place]) != "ok": continue
		var w := wear(d, place) * 8.0
		sum += game.rules[sort + "_fails"] * warm * (hard if sort == "disk" else 1.0) * (1.0 + w * w * 0.1)
		odds.append([sum, place])
	if game.faults.roll() >= sum: return
	var pick := game.faults.roll() * sum
	for o: Array in odds:
		if o[0] < pick: continue
		if game.faults.roll() < game.rules[BenchPart.goes(o[1]) + "_warns"]: warn(d.id, o[1], lerpf(game.rules.warn_least, game.rules.warn_most, game.faults.roll()))
		else: kill(d.id, o[1])
		return

# ---------- what the player does ----------

## An unused part of the same sort from the shelf, or "".
func spare(sort: String) -> String:
	for p: Dictionary in game.bench.data.shelf.values(): if p.sort == sort and state(p) == "ok" and not p.get("unsure") and p.wear < 0.05: return p.id
	return ""

## Swap one part for a good one: from the shelf, or bought. The old one goes on the shelf, and the cord of a power supply
## goes straight back in. -> { ok, why, part, old, bought }
func swap(m: String, place: String) -> Dictionary:
	var d := game.device(m)
	if not d: return Game.no("That is already gone.")
	var why := _cannot(d, place)
	if why: return Game.no(why)
	game.mark()
	return _swap(d, place)

func _cannot(d: Dictionary, place: String) -> String:
	var sort := _belongs(d, place)
	if not sort: return "There is nothing there."
	if not SORTS.has(BenchPart.goes(place)): return "Use the workbench for that."
	if d.on and BenchPart.goes(place) in ["mem", "loop"]: return "Switch it off first."
	if d.on and not game.rules.hot_swap: return "Switch it off first. You do not know yet how to do this while it runs."
	return "" if spare(sort) else game.money.cannot(game.bench.sorts[sort].price)
func _belongs(d: Dictionary, place: String) -> String: return d.parts[place].sort if d.get("parts", {}).has(place) else data.gone.get(d.id, {}).get(place, "")

func _swap(d: Dictionary, place: String) -> Dictionary:
	var sort := _belongs(d, place)
	var part := spare(sort)
	var shelf: Dictionary = game.bench.data.shelf
	var bought := part == ""
	if bought:
		part = game.new_id("x")
		shelf[part] = game.bench._part(sort, part)
		game.money.pay(game.bench.sorts[sort].price, game.bench.sorts[sort].name)
	var old := ""
	if d.parts.has(place):
		old = d.parts[place].id
		d.parts[place].wear = wear(d, place)
		shelf[old] = d.parts[place]
		data.filling.erase(old)
	d.parts[place] = shelf[part]
	shelf.erase(part)
	game.touch("parts")
	game.happened.emit("part_in", { device = d.id, place = place, part = part })
	game.happened.emit("part_swapped", { device = d.id, place = place, part = part, old = old })
	return Game.yes({ part = part, old = old, bought = bought })

## What fix() would buy, in euro.
func fix_price(m: String) -> int:
	return wrong(game.device(m)).reduce(func(n: int, w: Dictionary) -> int: return n + (0 if spare(w.sort) else game.bench.sorts[w.sort].price), 0)
## Everything wrong with one machine in one press: good parts in, old ones on the shelf, data back.
func fix(m: String) -> Dictionary:
	var d := game.device(m)
	if not d: return Game.no("That is already gone.")
	var bad := wrong(d)
	if not bad and not data.lost.has(m): return Game.no("Nothing is wrong with it.")
	var why := ""
	var done := 0
	game.mark()
	for w: Dictionary in bad:
		var no := _cannot(d, w.place)
		if no: why = no; continue
		_swap(d, w.place)
		done += 1
	if data.lost.has(m) and _restore(d): done += 1
	if done == 0: game.unmark()
	return Game.yes({ count = done, left = wrong(d).size() }) if done else Game.no(why if why else "Fit working disks first.")

## Copy the data back once enough disks work. The disks that are in it then are all it has.
func restore(m: String) -> Dictionary:
	if not data.lost.has(m): return Game.no("Its data is fine.")
	return Game.yes() if _restore(game.device(m)) else Game.no("Fit working disks first.")
func _restore(d: Dictionary) -> bool:
	if _dead(d, "disk") or places(d, "disk").size() <= survives(d): return false
	data.lost.erase(d.id)
	data.gone.erase(d.id)
	data.left[d.id] = game.rules.restore_seconds
	game.touch("hardware")
	return true

# ---------- what the player is told ----------

func alerts() -> Array:
	var out := []
	for d: Dictionary in game.devices():
		if not d.rack or not d.has("parts"): continue
		var m: String = d.id
		var more := { rack = d.rack, place = game.rack(d.rack).room }
		if data.lost.has(m): out.append(AlertsPart.say("data " + m, 1, m, d.name + " lost its data", "Fit working disks, then bring its backup back.", more))
		if d.on and game.kind(d).lacks and game.power.powered(d): out.append(AlertsPart.say("parts " + m, 1, m, d.name + " does not start", game.kind(d).lacks, more))
		if data.filling and array(d) == "rebuilding": out.append(AlertsPart.say("rebuild " + m, 3, m, d.name + " is filling a new disk", "Leave its other disks alone until it is done.", more))
		if not (data.hurt.has(m) or data.worn or data.gone.has(m)): continue
		for w: Dictionary in wrong(d):
			var sort := BenchPart.goes(w.place)
			var name := "%s %d of %s" % [SORTS[sort].left(1).to_upper() + SORTS[sort].substr(1), BenchPart.number(w.place), d.name]
			var at := more.merged({ part = w.place })
			match w.state:
				"dead": out.append(AlertsPart.say("%s %s" % [w.place, m], 2, m, name + " failed", "Switch the machine off, then swap it." if sort in ["mem", "loop"] else "Swap it. The machine can stay on.", at))
				"worn": out.append(AlertsPart.say("%s %s" % [w.place, m], 3, m, name + " is wearing out", "Swap it before it fails.", at))
				"empty": out.append(AlertsPart.say("%s %s" % [w.place, m], 2, m, name + " is missing", "Fit one before another fails.", at))
	return out

## Why a machine stopped, for "What went wrong".
func _story(d: Dictionary) -> Dictionary:
	if data.lost.has(d.id): return { sort = "data", one = "lost its data because too many disks were gone", many = "lost their data", because = [], tip = "Swap a dead disk soon. This machine survives losing %d at a time." % survives(d) }
	if _dead(d, "psu") and _dead(d, "psu") == places(d, "psu").size(): return { sort = "psu", one = "has no working power supply left", many = "have no working power supply left", because = [] }
	if _dead(d, "mem") and memory(d) <= 0.0: return { sort = "memory", one = "has no working memory left", many = "have no working memory left", because = [] }
	return {}
