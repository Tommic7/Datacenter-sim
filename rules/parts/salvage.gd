class_name SalvagePart extends Part
## Old machines that do not work: buy them, find out what is wrong, and make one good machine out of two.
## A pile holds a pair of twins that can always be made into one, and a third with a single fault. A new pile comes when the
## player has dealt with the last one, so there is no clock and no hurry. All of it is optional.
##   d.old         { model, paid, done, caps, dirt }: caps are the burnt capacitors on its board, dirt a map of "1" for dusty squares
##   part.unsure   nobody tested this part yet, so the screen may not say that it is broken

const MODELS := [ ## made-up makers. Each has a front of its own, which the player may use for other machines once they have kept one
	{ name = "Harrow 110", case = "1u", guard = 1, paint = "#d8cdb8", front = { cover = "slots", latch = "key", handle = "none" }, build = { cpu = "cpu-4", mem = ["mem-s", 2], disk = ["flash", 4], fan = ["fan", 4], psu = ["psu", 1], ctl = "ctl", bay = "cu-2" } },
	{ name = "Quill 8", case = "1u", guard = 1, paint = "#8fb7e0", front = { cover = "waves", latch = "slide", trim = "#27364f" }, build = { cpu = "cpu-8", mem = ["mem-s", 2], disk = ["flash", 6], fan = ["fan", 6], psu = ["psu", 2], ctl = "ctl", bay = "cu-2" } },
	{ name = "Tarnow Twin", case = "1u", guard = 1, paint = "#2f333b", front = { cover = "honey", latch = "lever", trim = "#b4483a", handle = "loop" }, build = { cpu = ["cpu-4", 2], mem = ["mem-s", 4], disk = ["flash", 5], fan = ["fan", 6], psu = ["psu", 2], ctl = "ctl", bay = ["cu-2", 2] } },
	{ name = "Veldt One", case = "2u", guard = 1, paint = "#a9d4bd", front = { cover = "mesh", latch = "key", handle = "bar", trim = "#2f6b4f" }, build = { cpu = "cpu-8", mem = ["mem-s", 4], disk = ["big", 6], fan = ["fan", 4], psu = ["psu", 2], ctl = "ctl", bay = "cu-4" } },
	{ name = "Marlow Cellar", case = "2u", guard = 2, paint = "#6b3f73", front = { cover = "slots", latch = "lever", handle = "grip", trim = "#dca83a" }, build = { cpu = "cpu-4", mem = ["mem-s", 2], disk = ["big", 10], fan = ["fan", 4], psu = ["psu", 2], ctl = "ctl-b", bay = "cu-2" } },
	{ name = "Orrin Fast", case = "2u", guard = 1, paint = "#b4483a", front = { cover = "waves", latch = "slide", handle = "bar", trim = "#e6e8ec" }, build = { cpu = ["cpu-8f", 2], mem = ["mem-s", 6], disk = ["big", 3], fan = ["fan", 6], psu = ["psu", 2], ctl = "ctl", bay = "cu-4" } },
	{ name = "Sedge 24", case = "2u", guard = 1, paint = "#e6e8ec", front = { cover = "honey", latch = "slide", handle = "loop", trim = "#2f62b5" }, build = { cpu = ["cpu-4", 2], mem = ["mem-s", 4], disk = ["big", 8], fan = ["fan", 6], psu = ["psu", 2], ctl = "ctl", bay = ["cu-4", 2] } },
]
const GROUPS := ["psu", "board", "cpu", "mem", "disk", "ctl"] ## what a machine cannot start without
const CAPS := 10 ## capacitors on a board that can burn out
const DIRT := Vector2i(24, 14)

func order() -> int: return 40
func rules() -> Dictionary: return { old_price = 0.3, old_worth = 1.3, cap_price = 3 } ## what broken ones cost, and what a tested one brings, against its parts
func fresh() -> Dictionary: return { pile = [], seed = 1, piles = 0, done = 0, sold = 0, profit = 0, kept = {} }
func seed_game() -> void:
	data.seed = randi()
	_new_pile()
func kinds() -> Dictionary:
	var out := {}
	for case: String in ["1u", "2u"]: out["old-" + case] = { name = "Old server", about = "Bought for parts or repair.", sort = "server", shop = false, build = { case = case, guard = 0, parts = {} } }
	return out

# ---------- the pile ----------

func _new_pile() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([data.seed, data.piles])
	data.piles += 1
	var twin: Dictionary = MODELS[dice.randi_range(0, MODELS.size() - 1)]
	var third: Dictionary = MODELS[dice.randi_range(0, MODELS.size() - 1)]
	var bad := GROUPS.duplicate()
	for i in range(bad.size() - 1, 0, -1): # shuffled with our own dice, so a save goes on the same way
		var j := dice.randi_range(0, i)
		var t: String = bad[i]
		bad[i] = bad[j]
		bad[j] = t
	var n := dice.randi_range(1, 3)
	data.pile = [_old(twin, bad.slice(0, n), dice), _old(twin, bad.slice(n, n + dice.randi_range(1, 2)), dice), _old(third, [["psu", "board", "mem", "ctl"][dice.randi_range(0, 3)]], dice)]

## One old machine of this model in which these groups are dead.
func _old(model: Dictionary, dead: Array, dice: RandomNumberGenerator) -> Dictionary:
	var out := { name = model.name, case = model.case, guard = model.guard, parts = {}, caps = [], dirt = "" }
	var build := BenchPart.recipe(model.case, model.build)
	for place: String in build.parts: out.parts[place] = { sort = build.parts[place], wear = snappedf(dice.randf_range(0.15, 0.7), 0.01), broken = BenchPart.goes(place) in dead and BenchPart.goes(place) != "disk" }
	var disks: Array = out.parts.keys().filter(func(p: String) -> bool: return BenchPart.goes(p) == "disk")
	if "disk" in dead: for i: int in model.guard + 1: out.parts[disks[(i * 2 + dice.randi_range(0, 1)) % disks.size()]].broken = true
	if "disk" in dead: for i in disks.size(): if _count(out.parts, "disk", true) <= model.guard: out.parts[disks[i]].broken = true
	if "board" in dead: while out.caps.size() < 2 + int(dice.randf() < 0.4):
		var c := dice.randi_range(0, CAPS - 1)
		if c not in out.caps: out.caps.append(c)
	if dice.randf() < 0.6: out.parts["fan%d" % dice.randi_range(1, _count(out.parts, "fan"))].broken = true
	var dusty := dice.randf_range(0.35, 0.95)
	for i in DIRT.x * DIRT.y: out.dirt += "1" if dice.randf() < dusty else "0"
	var worth := 0.0
	for p: Dictionary in out.parts.values(): worth += game.bench.sort(p.sort).price * 0.5 * (1.0 - 0.8 * p.wear)
	out.price = roundi((worth + BenchPart.CASES[model.case].price / 2.0) * game.rules.old_worth * game.rules.old_price / 10.0) * 10
	return out
static func _count(parts: Dictionary, g: String, broken := false) -> int: return parts.keys().filter(func(p: String) -> bool: return BenchPart.goes(p) == g and (not broken or parts[p].broken)).size()

static func model(name: String) -> Dictionary:
	for m: Dictionary in MODELS: if m.name == name: return m
	return {}
## The machines the player has bought and not got going yet.
func waiting() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return d.has("old") and not d.old.done)
func offers() -> Array: return data.pile.filter(func(o: Dictionary) -> bool: return not o.get("gone", false))
## What it does when you press its button, before anybody opened it.
func symptom(o: Dictionary) -> String:
	for s: Dictionary in _try(o.parts, o.caps, o.guard).steps: if s.state == "fail": return s.words
	return "It starts."

## An offer as if it were a machine already, to draw it. What is wrong with it stays hidden.
func picture(i: int) -> Dictionary:
	if i < 0 or i >= data.pile.size(): return {}
	var o: Dictionary = data.pile[i]
	var parts := {}
	for place: String in o.parts: parts[place] = game.bench._part(o.parts[place].sort, "x0").merged({ unsure = true })
	var m := model(o.name)
	return { id = "old%d.%d" % [data.piles, i], kind = "old-" + o.case, name = o.name, rack = "", slot = 0, on = false, broken = false, paint = m.paint, light = "", spec = {}, parts = parts, guard = o.guard, front = m.front }

func buy(i: int) -> Dictionary:
	if i < 0 or i >= data.pile.size() or data.pile[i].get("gone", false): return Game.no("That is already gone.")
	var why := game.lock_reason("salvage")
	var o: Dictionary = data.pile[i]
	if not why: why = game.money.cannot(o.price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(o.price, o.name)
	o.gone = true
	var m := model(o.name)
	var parts := {}
	for place: String in o.parts: parts[place] = game.bench._part(o.parts[place].sort, game.new_id("x")).merged({ wear = o.parts[place].wear, broken = o.parts[place].broken, unsure = true }, true)
	var n := 1
	while game.devices().any(func(d: Dictionary) -> bool: return d.name == "%s, no. %d" % [o.name, n]): n += 1
	var d := game.gear.add("old-" + o.case, { name = "%s, no. %d" % [o.name, n], parts = parts, guard = o.guard, paint = m.paint, front = m.front.duplicate(), old = { model = o.name, paid = o.price, done = false, caps = o.caps.duplicate(), dirt = o.dirt } })
	game.happened.emit("delivered", { device = d.id })
	return Game.yes({ device = d.id })

func next_pile() -> Dictionary:
	if waiting().size() > 2: return Game.no("Finish or sell the old machines you have first.")
	game.mark()
	_new_pile()
	game.touch("salvage")
	return Game.yes()

# ---------- finding out what is wrong ----------

static func dust(d: Dictionary) -> float: return float(d.old.dirt.count("1")) / d.old.dirt.length() if d.get("old", {}).get("dirt") else 0.0
func works(d: Dictionary) -> bool: return _try(d.parts, d.get("old", {}).get("caps", []), game.hardware.survives(d)).works

## Press the button and watch how far it gets: { works, steps = [{ name, state, words }] }. state: ok, warn, fail or wait.
## It says what it does, never which part is at fault: a test of the part tells that.
func attempt(machine: String) -> Dictionary:
	var d := game.device(machine)
	if not d or not d.has("parts"): return Game.no("That is already gone.")
	if d.on: return Game.no("Switch it off first.")
	var out := _try(d.parts, d.get("old", {}).get("caps", []), game.hardware.survives(d))
	out.merge(Game.yes())
	if out.works:
		for p: Dictionary in d.parts.values(): if not p.broken: p.erase("unsure") # it works, so they work
		if d.get("old") and not d.old.done:
			game.act_as(game.who, func() -> void: # that it runs again is not something to undo
				d.old.done = true
				data.done += 1)
			game.happened.emit("rescued_machine", { device = machine, from = d.old.model })
	game.touch("salvage")
	return out

static func _try(parts: Dictionary, caps: Array, guard: int) -> Dictionary:
	var good := func(g: String) -> int: return _count(parts, g) - _count(parts, g, true)
	var cores: int = good.call("cpu")
	var mem: int = good.call("mem")
	var disks: int = good.call("disk")
	var fans: int = good.call("fan")
	var steps := [
		["Power", "ok" if good.call("psu") else "fail", "Its light comes on." if good.call("psu") else "Nothing happens. No light at all."],
		["Main board", "fail" if caps else "ok", "The fans jump and stop again, over and over." if caps else "The board wakes up."],
		["Processor", "ok" if cores else "fail", "%d of %d answers." % [cores, _count(parts, "cpu")] if cores else "The fans run, and then nothing."],
		["Memory", "fail" if not mem else "warn" if _count(parts, "mem", true) else "ok", "%d of %d sticks answer." % [mem, _count(parts, "mem")] if mem else "It beeps three times and stops."],
		["Disks", "fail" if not good.call("ctl") or disks < maxi(1, _count(parts, "disk") - guard) else "warn" if _count(parts, "disk", true) else "ok",
			"It finds no disks at all." if not good.call("ctl") else "%d of %d disks answer." % [disks, _count(parts, "disk")] + (" That is not enough." if disks < maxi(1, _count(parts, "disk") - guard) else "")],
		["Fans", "ok" if fans == _count(parts, "fan") and fans else "warn" if fans else "fail", "%d of %d turn." % [fans, _count(parts, "fan")]],
	]
	var stopped := false
	var out := { works = true, steps = [] }
	for s: Array in steps:
		out.steps.append({ name = s[0], state = "wait" if stopped else s[1], words = "It does not get this far." if stopped else s[2] })
		if s[1] == "fail": stopped = true; out.works = false
	return out

## Hold the meter to a part, in a machine or on the shelf.
func test(part: String) -> Dictionary:
	var p := game.bench.get_part(part)
	if not p: return Game.no("That is already gone.")
	if p.get("unsure"): p.erase("unsure"); game.touch("salvage")
	return Game.yes({ works = not p.broken, wear = p.wear })
func test_all(machine: String) -> Dictionary:
	for p: Dictionary in game.device(machine).get("parts", {}).values(): p.erase("unsure")
	game.touch("salvage")
	return Game.yes()

# ---------- mending ----------

func solder(machine: String, cap: int) -> Dictionary:
	var d := game.device(machine)
	if not d or cap not in d.get("old", {}).get("caps", []): return Game.no("That one is fine.")
	var why := game.money.cannot(game.rules.cap_price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(game.rules.cap_price, "Capacitor")
	d.old.caps.erase(cap)
	game.touch("parts")
	game.happened.emit("soldered", { device = machine, left = d.old.caps.size() })
	return Game.yes()

## Brush these squares clean. One stroke is one undo.
func brush(machine: String, squares: Array) -> void:
	var d := game.device(machine)
	if not d.get("old", {}).get("dirt"): return
	var next: String = d.old.dirt
	for i: int in squares: if i >= 0 and i < next.length(): next[i] = "0"
	if next == d.old.dirt: return
	game.mark("brush " + machine)
	d.old.dirt = next if next.contains("1") else ""
	game.touch("dust")

## One machine from two: every part that works goes into the better board, what is dead goes into the other.
## Everything gets tested on the way. -> { machine, moved, works }
func combine(a: String, b: String) -> Dictionary:
	var one := game.device(a)
	var two := game.device(b)
	if not one or not two or a == b or not one.has("parts") or not two.has("parts"): return Game.no("Pick two machines.")
	if one.on or two.on: return Game.no("Switch both off first.")
	if game.gear.cables_of(a) or game.gear.cables_of(b): return Game.no("Unplug their cables first.")
	var to := one
	var from := two
	if one.get("old", {}).get("caps", []).size() > two.get("old", {}).get("caps", []).size(): to = two; from = one
	game.mark()
	var moved := 0
	for m: Dictionary in [to, from]: for p: Dictionary in m.parts.values(): p.erase("unsure")
	var case: String = game.catalog.kind(to.kind).build.case
	for g: String in BenchPart.CASES[case].places: for i: int in BenchPart.CASES[case].places[g]:
		var place := "%s%d" % [g, i + 1]
		var had: Dictionary = to.parts.get(place, {})
		if not had or not had.broken: continue # a place that was empty stays empty
		var best := ""
		for other: String in from.parts:
			var p: Dictionary = from.parts[other]
			if BenchPart.goes(other) != g or p.broken or (best and from.parts[best].wear <= p.wear): continue
			var have: Dictionary = game.bench.build_of(to).parts
			have.erase(place)
			if game.bench.misfit(case, place, p.sort, have) == "": best = other
		if not best: continue
		to.parts[place] = from.parts[best]
		if game.bench.misfit(game.catalog.kind(from.kind).build.case, best, had.sort, {}) == "": from.parts[best] = had
		else: from.parts.erase(best); game.bench.data.shelf[had.id] = had
		moved += 1
	game.touch("parts")
	for m: Dictionary in [to, from]: game.hardware._mark_hurt(m)
	game.happened.emit("combined", { device = to.id, from = from.id, moved = moved })
	return Game.yes({ machine = to.id, moved = moved, works = works(to) })

# ---------- what becomes of it ----------

## What somebody pays for it now.
func worth(d: Dictionary) -> int:
	var parts := 0.0
	for p: Dictionary in d.parts.values(): parts += game.bench.worth(p)
	var case: float = BenchPart.CASES[game.catalog.kind(d.kind).build.case].price / 2.0
	if d.old.done and works(d): return roundi((parts + case) * game.rules.old_worth * (1.0 - 0.15 * dust(d)))
	return roundi(d.old.paid * 0.4)
func sell(id: String) -> Dictionary:
	var d := game.device(id)
	if not d.has("old"): return Game.no("That is not an old machine.")
	var gain: int = worth(d) - d.old.paid
	var done: bool = d.old.done
	var r := game.gear.sell(id)
	if not r.ok: return r
	data.sold += 1
	data.profit += gain
	if done: game.happened.emit("sold_old", { profit = gain })
	return Game.yes({ profit = gain })

## Put it in the collection. It leaves the trolley, and can come back.
func keep(id: String) -> Dictionary:
	var d := game.device(id)
	if not d.has("old") or not d.old.done: return Game.no("Get it going first.")
	if d.rack: return Game.no("Take it out of the rack first.")
	game.mark()
	data.kept[id] = d.duplicate(true)
	game.gear.remove(id)
	game.happened.emit("kept_old", { model = d.old.model })
	return Game.yes()
func take_back(id: String) -> Dictionary:
	if not data.kept.has(id): return Game.no("That is already gone.")
	game.mark()
	game.state.devices[id] = data.kept[id]
	data.kept.erase(id)
	game.touch("device")
	return Game.yes()

func loaded() -> void:
	for id in data.kept.keys(): # checked like any machine: put it back among them, look, and take it out again
		var d: Variant = data.kept[id]
		data.kept.erase(id)
		if not (id is String and d is Dictionary and d.get("id") == id) or game.state.devices.has(id): continue
		var s := { racks = {}, cables = {}, kinds = game.state.kinds.duplicate(), devices = { id: d }, next = game.state.next, parts = {} }
		d = game.gear.checked(s).devices.get(id, {})
		if d and d.get("parts") and _good_old(d): data.kept[id] = d
	for d: Dictionary in game.devices(): if d.has("old") and not _good_old(d): d.erase("old")
	for o: Variant in data.pile:
		if not (o is Dictionary and model(str(o.get("name"))) and o.get("price") is int and o.price >= 0 and o.get("guard") is int and _good_dirt(o) and BenchPart.CASES.has(o.get("case")) and o.get("parts") is Dictionary
			and o.parts.keys().all(func(p: Variant) -> bool: return p is String and o.parts[p] is Dictionary and game.bench.sorts.has(o.parts[p].get("sort")) and o.parts[p].get("wear") is float and o.parts[p].get("broken") is bool)): _new_pile(); return
	if not data.pile and data.piles == 0 and game.state.next > 1: _new_pile() # a save from before there were old machines

static func _good_dirt(o: Dictionary) -> bool:
	return o.get("caps") is Array and o.caps.all(func(c: Variant) -> bool: return c is int and c >= 0 and c < CAPS) and o.get("dirt") is String and o.dirt.length() in [0, DIRT.x * DIRT.y]
static func _good_old(d: Dictionary) -> bool: return d.old is Dictionary and d.old.get("model") is String and model(d.old.model) and d.old.get("paid") is int and d.old.get("done") is bool and _good_dirt(d.old) if d.has("old") else false
