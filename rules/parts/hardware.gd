class_name HardwarePart extends Part
## What is inside a machine and can wear out: disks, fans, power supplies and memory. Swapped by hand, with a shelf for used parts.
## A slot is a sort and a number: "disk", 3. A part is only written down once something happens to it: a slot without one
## holds the part the machine came with. Every part has { sort, wear (years), state }, and `state` is
## "ok", "worn" (complains, goes on for now), "dead", or for a disk "new" (is being filled from the others).

const SORTS := ["disk", "fan", "psu", "dimm"]
const NAME := { disk = "disk", fan = "fan", psu = "power supply", dimm = "memory stick" }

func order() -> int: return 12

func rules() -> Dictionary:
	return {
		breakdowns = 0.0, ## parts that fail by themselves: 0 never, 1 as often as in life, 10 ten times as often
		part_year = 800.0, ## game hours in which a part ages a year
		disk_fails = 0.014, fan_fails = 0.008, psu_fails = 0.01, dimm_fails = 0.005, ## chance in a year at 25 degrees. It doubles every 10 degrees
		disk_warns = 0.7, fan_warns = 0.8, psu_warns = 0.2, dimm_warns = 0.8, ## how often it complains before it dies
		warn_least = 60.0, warn_most = 180.0, ## hours it complains
		disk_price = 180, fan_price = 35, psu_price = 210, dimm_price = 140,
		hot_swap = true, ## disks, fans and power supplies may come out while the machine runs
		rebuild_seconds = 60.0, ## to fill a new disk
		restore_seconds = 60.0, ## to copy a backup back
	}

func fresh() -> Dictionary:
	return {
		items = {}, ## id -> { sort, wear, state, t, since }. t: hours a worn part has left. since: hours the machine had run when it was fitted
		slots = {}, ## machine -> { "disk:3" -> item id, or "" for an empty slot }
		age = {}, ## machine -> hours it has run
		lost = {}, ## machines that lost their data
		left = {}, ## machine -> seconds until its backup is back
		rebuild = {}, ## machine -> seconds a new disk has been filling
	}

var _one_step := false # several swaps that undo together

func _mark() -> void: if not _one_step: game.mark()

func begin() -> void:
	var machines := func(sort: String) -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return count(d, sort) > 0).map(func(d: Dictionary) -> String: return d.id)
	for sort: String in SORTS:
		game.faults.add(sort, func(m: String, strength: float) -> bool:
			var d := game.device(m)
			if not d: return false
			for i in count(d, sort):
				if not works(m, sort, i): continue
				if strength < 0.5: warn(m, sort, i, lerpf(game.rules.warn_most, game.rules.warn_least, strength))
				else: kill(m, sort, i)
				return true
			return false, func(m: String) -> void: _heal(m, sort),
			{ title = "A %s fails" % NAME[sort], group = "hardware", on = "machine", targets = machines.bind(sort) })
	var story := game.part("story")
	if story and story.has_method("explain"): story.explain("machine", _story)

func loaded() -> void:
	for k in data.items.keys():
		var x: Variant = data.items[k]
		if not (k is String and x is Dictionary and x.get("sort") is String): data.items.erase(k); continue
		x = Game.fill(x, _new_item(x.sort))
		for f in ["wear", "t", "since"]: if not is_finite(x[f]) or x[f] < 0.0: x[f] = 0.0
		if x.state not in ["ok", "worn", "dead", "new"]: x.state = "ok"
		data.items[k] = x
	var used := {}
	for m in data.slots.keys():
		if not (m is String and game.device(m) and data.slots[m] is Dictionary): data.slots.erase(m); continue
		for s in data.slots[m].keys():
			var i: Variant = data.slots[m][s]
			if not (s is String and i is String and s.get_slice(":", 1).to_int() < count(game.device(m), s.get_slice(":", 0)) and (i == "" or (data.items.has(i) and data.items[i].sort == s.get_slice(":", 0) and not used.has(i)))): data.slots[m].erase(s)
			else: used[i] = true
	for list: String in ["age", "left", "rebuild"]: for m in data[list].keys(): if not m is String or not data[list][m] is float or not is_finite(data[list][m]) or data[list][m] < 0.0: data[list].erase(m)
	for m in data.lost.keys(): if not m is String or not data.lost[m] is bool: data.lost.erase(m)

## Parts go back to where they were, but nothing gets younger. What broke is written into the older states too, see _by_itself.
func undone(was: Dictionary) -> void:
	data.age = was.age
	data.rebuild = was.rebuild
	for i: String in data.items: if was.items.has(i): data.items[i].t = was.items[i].t
	for m: String in data.left: if was.left.has(m): data.left[m] = was.left[m]

# ---------- questions ----------

func _new_item(sort: String, wear := 0.0) -> Dictionary: return { sort = sort, wear = wear, state = "ok", t = 0.0, since = 0.0 }

## How many of these a machine has room for.
func count(d: Dictionary, sort: String) -> int:
	return game.remember("count %s %s" % [d.id if d.spec else d.kind, sort], func() -> int:
		var k := game.kind(d)
		if k.parts.get(sort) is Array: return k.parts[sort].size()
		match sort:
			"disk": return k.drives
			"psu": return k.ports.filter(func(p: Dictionary) -> bool: return p.type == "c14").size()
			"fan": return 0 if k.max <= 0.0 else 2 if k.sort != "server" else 6 if k.u == 1 else 4
			"dimm": return 8 if k.sort == "server" else 0
		return 0)
## The part in a slot, or {} when nothing ever happened to it. See state() and wear().
func part_in(m: String, sort: String, slot: int) -> Dictionary: return data.items.get(data.slots.get(m, {}).get("%s:%d" % [sort, slot], ""), {})
## "ok", "worn", "dead", "new" or "empty".
func state(m: String, sort: String, slot: int) -> String:
	var i: Variant = data.slots.get(m, {}).get("%s:%d" % [sort, slot])
	return "ok" if i == null else data.items[i].state if i else "empty"
func works(m: String, sort: String, slot: int) -> bool: return not data.slots.has(m) or state(m, sort, slot) in ["ok", "worn"]
## Years of use.
func wear(m: String, sort: String, slot: int) -> float:
	var x := part_in(m, sort, slot)
	return x.get("wear", 0.0) + (data.age.get(m, 0.0) - x.get("since", 0.0)) / game.rules.part_year
func _states(d: Dictionary, sort: String) -> Array: return range(count(d, sort)).map(func(i: int) -> String: return state(d.id, sort, i))
func _failed(d: Dictionary, sort: String) -> int:
	if not data.slots.has(d.id): return 0
	return range(count(d, sort)).filter(func(i: int) -> bool: return not works(d.id, sort, i)).size()

## How many disks this machine can lose without losing its data.
func survives(d: Dictionary) -> int:
	var n := count(d, "disk")
	return game.kind(d).get("spare_disks", 2 if n > 8 else 1 if n > 1 else 0)
## Its disks together: "none", "ok", "rebuilding", "degraded" (no disk may fail now) or "lost".
func array(d: Dictionary) -> String:
	if count(d, "disk") == 0: return "none"
	if data.lost.has(d.id): return "lost"
	if not data.slots.has(d.id): return "ok"
	var all := _states(d, "disk")
	return "rebuilding" if "new" in all else "degraded" if "dead" in all or "empty" in all else "ok"
func dead_fans(d: Dictionary) -> float: return float(_failed(d, "fan")) / count(d, "fan") if data.slots.has(d.id) and count(d, "fan") else 0.0
## The share of its memory that works.
func memory(d: Dictionary) -> float: return 1.0 - float(_failed(d, "dimm")) / count(d, "dimm") if data.slots.has(d.id) and count(d, "dimm") else 1.0
## Why it cannot work: "memory", "data", "restoring" or "".
func trouble(d: Dictionary) -> String:
	if data.lost.has(d.id): return "data"
	if data.left.has(d.id): return "restoring"
	return "memory" if memory(d) <= 0.0 else ""

func item(i: String) -> Dictionary: return data.items.get(i, {})
## Ids of the parts that are in no machine.
func shelf() -> Array:
	return game.remember("shelf", func() -> Array:
		var used := {}
		for m: String in data.slots: for i: String in data.slots[m].values(): used[i] = true
		return data.items.keys().filter(func(i: String) -> bool: return not used.has(i)))
func price(sort: String) -> float: return float(game.rules.get(sort + "_price", 0))
## What a part on the shelf brings in.
func worth(i: String) -> float: return 0.0 if item(i).state == "dead" else floorf(price(item(i).sort) / 2.0 * maxf(0.1, 1.0 - item(i).wear / 8.0) * (0.4 if item(i).state == "worn" else 1.0))

# ---------- what happens to parts ----------

## Nature does this, not the player: an undo afterwards leaves it as it is.
func _by_itself(work: Callable) -> void: game.act_as("nature", work)

## The part in this slot, written down.
func _own(m: String, sort: String, slot: int) -> Dictionary:
	var key := "%s:%d" % [sort, slot]
	if not data.slots.get(m, {}).has(key):
		var i := game.new_id("i")
		data.items[i] = _new_item(sort)
		data.slots.get_or_add(m, {})[key] = i
	return data.items[data.slots[m][key]]

func warn(m: String, sort: String, slot: int, hours := 120.0) -> void:
	if state(m, sort, slot) != "ok": return
	_by_itself(func() -> void: _own(m, sort, slot).merge({ state = "worn", t = hours }, true))
	game.touch("hardware")
	game.happened.emit("part_worn", { device = m, sort = sort, slot = slot })

func kill(m: String, sort: String, slot: int) -> void:
	if state(m, sort, slot) in ["dead", "empty"]: return
	var had: bool = data.lost.has(m)
	_by_itself(func() -> void:
		_own(m, sort, slot).merge({ state = "dead", t = 0.0 }, true)
		_check_data(m))
	game.touch("hardware")
	if sort == "dimm": game.power.restart(m) # a memory error crashes a machine. It comes back with less
	game.happened.emit("part_dead", { device = m, sort = sort, slot = slot })
	if data.lost.has(m) and not had: game.happened.emit("data_lost", { device = m })

func _check_data(m: String) -> bool: ## too many disks gone: the data is gone
	var d := game.device(m)
	if data.lost.has(m) or range(count(d, "disk")).filter(func(i: int) -> bool: return not works(m, "disk", i)).size() <= survives(d): return false
	data.lost[m] = true
	data.left.erase(m)
	data.rebuild.erase(m)
	return true

func _heal(m: String, sort: String) -> void: ## a fault is taken away again, as if it never was
	if not game.device(m): return
	for i in count(game.device(m), sort):
		if state(m, sort, i) == "dead" or state(m, sort, i) == "worn": part_in(m, sort, i).merge({ state = "ok", t = 0.0 }, true)
	if sort == "disk" and _failed(game.device(m), "disk") == 0: data.lost.erase(m)

func tick(hours: float, seconds: float) -> void:
	for m: String in data.left.keys():
		if not game.device(m).get("on", false) or not game.power.powered(game.device(m)): continue
		data.left[m] -= seconds
		if data.left[m] > 0.0: continue
		data.left.erase(m)
		game.touch("hardware")
		game.happened.emit("restored_data", { device = m })
	if not each_second(): return
	hours *= 10.0
	for m: String in data.slots.keys() + data.age.keys() + data.lost.keys(): if not game.device(m): _forget(m)
	for d: Dictionary in game.devices():
		if d.on and d.rack and game.power.watts(d) > 0.0:
			data.age[d.id] = data.age.get(d.id, 0.0) + hours
			if game.rules.breakdowns > 0.0: _maybe_break(d, hours)
	for m: String in data.slots.keys():
		for key: String in data.slots[m].keys():
			var x := item(data.slots[m][key])
			if not x or x.state != "worn" or not game.power.watts(game.device(m)) > 0.0: continue
			x.t -= hours
			if x.t <= 0.0: kill(m, key.get_slice(":", 0), key.get_slice(":", 1).to_int())
		if array(game.device(m)) == "rebuilding" and game.power.running(game.device(m)): _fill(m)

func _fill(m: String) -> void:
	data.rebuild[m] = data.rebuild.get(m, 0.0) + 1.0
	if data.rebuild[m] < game.rules.rebuild_seconds: return
	data.rebuild.erase(m)
	_by_itself(func() -> void:
		for i in count(game.device(m), "disk"):
			if state(m, "disk", i) != "new": continue
			part_in(m, "disk", i).state = "ok"
			break)
	game.touch("hardware")
	if array(game.device(m)) == "ok": game.happened.emit("rebuilt", { device = m })

## Warmth doubles the chance every ten degrees, age adds to it, and a rebuild works the other disks hard.
func _maybe_break(d: Dictionary, hours: float) -> void:
	var warm: float = pow(2.0, (game.air.temp(d) - 25.0) / 10.0) * game.rules.breakdowns * hours / game.rules.part_year
	var sum := 0.0
	var odds := []
	var hard := 4.0 if array(d) == "rebuilding" else 1.0
	for sort: String in SORTS:
		var one: float = game.rules[sort + "_fails"] * warm * (hard if sort == "disk" else 1.0)
		for i in count(d, sort):
			if state(d.id, sort, i) != "ok": continue
			var w := wear(d.id, sort, i)
			sum += one * (1.0 + w * w * 0.1)
			odds.append([sum, sort, i])
	if game.faults.roll() >= sum: return
	var pick := game.faults.roll() * sum
	for o: Array in odds:
		if o[0] < pick: continue
		if game.faults.roll() < game.rules[o[1] + "_warns"]: warn(d.id, o[1], o[2], lerpf(game.rules.warn_least, game.rules.warn_most, game.faults.roll()))
		else: kill(d.id, o[1], o[2])
		return

func _forget(m: String) -> void:
	for i: String in data.slots.get(m, {}).values(): data.items.erase(i)
	for list: String in ["slots", "age", "lost", "left", "rebuild"]: data[list].erase(m)
	for sort: String in SORTS: game.faults.over(sort, m)

# ---------- what the player does ----------

func _closed(m: String, sort: String) -> String: ## why this slot cannot be reached now, or ""
	var d := game.device(m)
	if not d: return "That is already gone."
	var on: bool = d.on and game.power.watts(d) > 0.0
	if on and sort == "dimm": return "Switch the machine off first."
	if on and not game.rules.hot_swap: return "Switch the machine off first. You do not know yet how to do this while it runs."
	return ""

## Take a part out. It goes on the shelf. -> { ok, why, part }
func pull(m: String, sort: String, slot: int) -> Dictionary:
	var why := _closed(m, sort)
	if not why and (slot < 0 or slot >= count(game.device(m), sort)): why = "There is no such slot."
	if not why and state(m, sort, slot) == "empty": why = "That slot is empty."
	if why: return Game.no(why)
	_mark()
	var years := wear(m, sort, slot)
	var x := _own(m, sort, slot)
	var key := "%s:%d" % [sort, slot]
	var part: String = data.slots[m][key]
	x.wear = years
	if x.state == "new": x.state = "ok"
	data.slots[m][key] = ""
	var lost := false
	if sort == "disk":
		data.rebuild.erase(m)
		lost = _check_data(m)
	game.touch("hardware")
	if lost: game.happened.emit("data_lost", { device = m })
	game.happened.emit("part_out", { device = m, sort = sort, slot = slot, part = part })
	return Game.yes({ part = part })

## Put a part in an empty slot: one from the shelf, or without a name an unused one, bought if there is none.
func fit(m: String, sort: String, slot: int, part := "") -> Dictionary:
	var why := _closed(m, sort)
	if not why and (slot < 0 or slot >= count(game.device(m), sort)): why = "There is no such slot."
	if not why and state(m, sort, slot) != "empty": why = "There is already a part in there."
	if not why and part and part not in shelf(): why = "That part is not on the shelf."
	if not why and part and item(part).sort != sort: why = "That part does not fit here."
	if why: return Game.no(why)
	if not part: for i: String in shelf(): if item(i).sort == sort and item(i).state == "ok" and item(i).wear < 0.05: part = i; break
	if not part: why = game.money.cannot(price(sort))
	if why: return Game.no(why)
	_mark()
	if not part: part = _buy(sort)
	var x := item(part)
	x.since = data.age.get(m, 0.0)
	if sort == "disk" and x.state != "dead" and not data.lost.has(m): x.state = "new"
	data.slots[m]["%s:%d" % [sort, slot]] = part
	_settle(m)
	game.touch("hardware")
	game.happened.emit("part_in", { device = m, sort = sort, slot = slot, part = part })
	return Game.yes({ part = part })

## Once the last bad part of a sort is replaced, that trouble is over.
func _settle(m: String) -> void:
	for sort: String in SORTS:
		var all := _states(game.device(m), sort)
		if not all.any(func(s: String) -> bool: return s in ["dead", "worn", "empty"]): game.faults.over(sort, m)

## Copy the data back once every disk works.
func restore(m: String) -> Dictionary:
	if not data.lost.has(m): return Game.no("Its data is fine.")
	if _states(game.device(m), "disk").any(func(s: String) -> bool: return s in ["dead", "empty"]): return Game.no("Fit working disks first.")
	_mark()
	data.lost.erase(m)
	data.left[m] = game.rules.restore_seconds
	game.touch("hardware")
	return Game.yes()

## Everything wrong with one machine in one press: new parts in, old ones on the shelf, data back.
func fix(m: String) -> Dictionary:
	var d := game.device(m)
	if not d: return Game.no("That is already gone.")
	var bad := []
	for sort: String in SORTS: for i in count(d, sort): if state(m, sort, i) in ["dead", "worn", "empty"]: bad.append([sort, i])
	if not bad and not data.lost.has(m): return Game.no("Nothing is wrong with it.")
	var why := ""
	var done := 0
	game.mark()
	_one_step = true
	for b: Array in bad:
		if game.money.cannot(price(b[0])): why = game.money.cannot(price(b[0])); break
		var got: Dictionary = pull(m, b[0], b[1]) if state(m, b[0], b[1]) != "empty" else Game.yes()
		if got.ok: got = fit(m, b[0], b[1])
		if got.ok: done += 1
		else: why = got.why
	if data.lost.has(m) and restore(m).ok: done += 1
	_one_step = false
	if done == 0: game.unmark()
	return Game.yes({ count = done, left = bad.size() - done }) if done else Game.no(why)

func buy_part(sort: String) -> Dictionary:
	if price(sort) <= 0.0: return Game.no("That is not for sale.")
	var why := game.money.cannot(price(sort))
	if why: return Game.no(why)
	_mark()
	var part := _buy(sort)
	game.touch("hardware")
	return Game.yes({ part = part })
func _buy(sort: String) -> String:
	game.money.pay(price(sort), NAME.get(sort, sort).capitalize())
	return add_item(sort)
## Put a part on the shelf without paying, for rescues and the second-hand pile.
func add_item(sort: String, more := {}) -> String:
	var i := game.new_id("i")
	data.items[i] = _new_item(sort).merged(more, true)
	game.touch("hardware")
	return i

func sell_part(i: String) -> Dictionary:
	if i not in shelf(): return Game.no("That part is not on the shelf.")
	_mark()
	game.money.refund(worth(i))
	data.items.erase(i)
	game.touch("hardware")
	return Game.yes()

# ---------- what the player is told ----------

func alerts() -> Array:
	var out := []
	for m: String in data.slots.keys() + data.lost.keys().filter(func(k: String) -> bool: return not data.slots.has(k)):
		var d := game.device(m)
		if not d or not d.rack: continue
		var more := { rack = d.rack, place = game.rack(d.rack).room }
		if data.lost.has(m): out.append(AlertsPart.say("data " + m, 1, m, d.name + " lost its data", "Fit working disks, then bring its backup back.", more))
		elif d.on and memory(d) <= 0.0: out.append(AlertsPart.say("memory " + m, 1, m, d.name + " does not start", "It has no working memory. Fit some.", more))
		if array(d) == "rebuilding": out.append(AlertsPart.say("rebuild " + m, 3, m, d.name + " is filling a new disk", "Leave its other disks alone until it is done.", more))
		for sort: String in SORTS: for i in count(d, sort):
			var s := state(m, sort, i)
			if s in ["ok", "new"]: continue
			var at := more.merged({ sort = sort, slot = i })
			var what := "%s %d of %s" % [NAME[sort].capitalize() if sort != "psu" else "Power supply", i + 1, d.name]
			if s == "dead": out.append(AlertsPart.say("%s:%d %s" % [sort, i, m], 2, m, what + " failed", "Switch the machine off, then swap it." if sort == "dimm" else "Take it out and fit a new one.", at))
			elif s == "worn": out.append(AlertsPart.say("%s:%d %s" % [sort, i, m], 3, m, what + " is wearing out", "Swap it before it fails.", at))
			else: out.append(AlertsPart.say("%s:%d %s" % [sort, i, m], 2 if sort == "disk" else 3, m, what + " is missing", "Fit one.", at))
	return out

func _story(d: Dictionary) -> Dictionary:
	var dead := func(sort: String) -> int: return _failed(d, sort)
	if data.lost.has(d.id): return { sort = "data", one = "lost its data after %d disks failed" % dead.call("disk"), many = "lost their data", because = [], tip = "Swap a dead disk soon. This server survives %d at a time." % survives(d) }
	if memory(d) <= 0.0: return { sort = "memory", one = "has no working memory left", many = "have no working memory left", because = [] }
	if game.power.condition(d) == "dark" and dead.call("psu") == count(d, "psu") and dead.call("psu") > 0: return { sort = "psu", one = "has no working power supply left", many = "have no working power supply left", because = [] }
	return {}
