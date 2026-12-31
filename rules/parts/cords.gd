class_name CordsPart extends Part
## Cables the player designs, from the wires to the sleeve. One dictionary, a recipe, describes a cable; real ones are in KNOWN:
##
##   wires    copper for data, two make a pair. fibres: two make a link. cores: thick copper for power
##   twist    0 to 1, how tightly the pairs are twisted. wire, core: thickness in mm
##   shields  0 to 3 layers. strength: tough threads that take the pull
##   filling  see FILLINGS. sleeve: see SLEEVES. clear, flat, coil: its shape. features: see FEATURES
##   paint, stripe, plug, text   how it looks
##
## Real rules decide what it can do, and report(r) says why. A finished recipe becomes a sort of cable, "cord_…", in WiringPart.SORTS,
## and goes between any two ports that take what it carries. Its plugs come with it. All numbers are guesses, shaped after real ones.

const FILLINGS := {
	"air" = { name = "Nothing", about = "Cheap and bends easily.", metre = 0.0, lock = "" },
	"foam" = { name = "Foam", about = "Keeps the pairs apart, so copper goes a third faster.", metre = 0.2, lock = "cable:foam" },
	"gel" = { name = "Gel", about = "Keeps water out. A puddle does nothing to it.", metre = 0.15, lock = "" },
}
const SLEEVES := {
	"smooth" = { name = "Smooth", about = "Plain plastic.", metre = 0.1, tear = 0.0 },
	"braided" = { name = "Braided", about = "Woven around. A bit harder to tear.", metre = 0.25, tear = 0.8 },
	"metal" = { name = "Metal", about = "A bendable steel tube. Nobody tears this.", metre = 1.4, tear = 8.0 },
}
const FEATURES := {
	"light" = { name = "Light along the cable", about = "Glows while the link works, so you can follow it with your eyes.", start = 4.0, metre = 0.8 },
	"screen" = { name = "Screen on the plug", about = "Shows the speed or the current at both ends.", start = 14.0, metre = 0.0 },
	"stretch" = { name = "Stretchy", about = "Reaches a third further than its length.", start = 2.0, metre = 0.4 },
	"bends" = { name = "Sharp bends", about = "Bends so tightly that it lies tidy along the rack by itself.", start = 1.0, metre = 0.3 },
	"fireproof" = { name = "Fireproof", about = "Too much current makes it hot, and it does not burn through.", start = 2.0, metre = 0.5 },
	"second" = { name = "Hidden second line", about = "The same wires once more. When the first line gets dirty or wet, the second takes over.", start = 6.0, metre = 0.0 },
}
const MOST := { wires = 48, fibres = 24, cores = 6 }
const FEE := 150 ## for setting up the machine that makes it
const HOT := 15.0 ## how long a cord with twice too much current lasts, about 5 seconds

## Real cables, by their sort in WiringPart. words: what it does.
const KNOWN := {
	"cord" = { name = "Power cord", wires = 0, fibres = 0, cores = 3, core = 1.2, twist = 0.0, paint = "#2b2f38", about = "Three thick copper wires: one brings the power, one takes it back, and the earth wire keeps you safe." },
	"cat6a" = { name = "Fast copper (Cat 6A)", wires = 8, twist = 1.0, shields = 0, about = "Eight wires in four pairs. The two wires of a pair are twisted, so noise from outside hits both and cancels out." },
	"cat5e" = { name = "Plain copper (Cat 5e)", wires = 8, twist = 0.35, wire = 0.45, about = "The same four pairs with a looser twist. Good enough for 1 Gb/s." },
	"multi" = { name = "Fibre (multimode)", wires = 0, fibres = 2, strength = true, about = "Two glass threads, one for each direction. The yellow threads take the pull, because glass breaks." },
	"single" = { name = "Long-distance fibre (single-mode)", wires = 0, fibres = 2, strength = true, paint = "#dca83a", about = "The glass core is so thin that light has only one way through, so it stays sharp for kilometres." },
	"dac" = { name = "Short direct cable (DAC)", wires = 8, wire = 0.6, twist = 0.2, shields = 2, filling = "foam", paint = "#2b2f38", about = "Copper with a module on each end. Thick shields make it fast, and it fades within a few metres." },
}

func order() -> int: return 3
func fresh() -> Dictionary: return { made = {}, heat = {} } ## id -> recipe; cable -> how hot it is
func rules() -> Dictionary: return { cords_burn = true, tug_tears = true }
func choices() -> Dictionary: return { cords_burn = { group = "Power", name = "Thin cords burn through", about = "Off: they only warn you." } }

static func blank() -> Dictionary:
	return { name = "", wires = 8, fibres = 0, cores = 0, twist = 1.0, wire = 0.5, core = 1.2, shields = 0, strength = false, filling = "air", sleeve = "smooth", clear = false, flat = false, coil = false, features = [], paint = "", stripe = "", plug = "", text = "" }
static func known(sort: String) -> Dictionary:
	var out := blank()
	for f: String in KNOWN[sort]: if out.has(f): out[f] = KNOWN[sort][f]
	return out
## The recipe behind any cable in the game, or {} for one that only follows its plugs.
static func recipe_of(sort: String) -> Dictionary:
	return WiringPart.SORTS[sort].recipe if WiringPart.SORTS.get(sort, {}).has("recipe") else known(sort) if KNOWN.has(sort) else {}

# ---------- what it can do ----------

static func has(r: Dictionary, what: String) -> bool: return what in r.get("features", [])
static func twist_of(r: Dictionary) -> float: return 0.0 if r.flat else r.twist ## nothing can be twisted in a flat cable

## { pair (Gb/s one pair carries), copper, glass, amps, reach, d (mm across), tear, start, metre, notes: [{ text, bad }], why }
static func report(r: Dictionary) -> Dictionary:
	var out := { why = "", notes = [], pairs = r.wires / 2, lanes = r.fibres / 2 }
	var twist := twist_of(r)
	out.pair = 2.5 * (0.2 + 0.8 * twist) * (1.0 + r.shields) * (1.35 if r.filling == "foam" else 1.0) * clampf(r.wire / 0.5, 0.4, 1.0)
	out.copper = PlugsPart._nice(minf(PlugsPart.FASTEST, out.pair * out.pairs))
	out.glass = minf(PlugsPart.FASTEST, out.lanes * 100.0)
	out.reach = roundf(100.0 * r.wire / 0.5) if out.pairs else 100.0
	out.amps = snappedf(minf(16.0, 10.0 * pow(r.core / 1.13, 2) * (r.cores / 2)), 0.1)
	var twice := 2 if has(r, "second") else 1
	var room: float = twice * (r.wires * pow(r.wire * 0.97, 2) + r.fibres * 0.2) + r.cores * pow(r.core * 0.97, 2)
	out.d = snappedf(2 * (1.12 * sqrt(room) + 0.55 + 0.35 * r.shields) + 1.2, 0.1)
	out.tear = 0.4 + r.wires * r.wire * r.wire * 0.6 + r.cores * r.core * r.core * 1.5 + (6.0 if r.strength else 0.0) + SLEEVES[r.sleeve].tear
	var ends: float = 2.0 + r.wires * 0.4 + r.fibres * 8.0 + r.cores * 0.8 + (2.0 if r.strength else 0.0)
	var metre: float = twice * (r.wires * r.wire * r.wire * 0.12 * (1 + 0.4 * twist) + r.fibres * 0.12) + r.cores * r.core * r.core * 0.08 + r.shields * 0.25 + (0.06 if r.strength else 0.0) + FILLINGS[r.filling].metre + SLEEVES[r.sleeve].metre + (0.15 if r.coil else 0.0)
	for f: String in r.features: ends += FEATURES[f].start; metre += FEATURES[f].metre
	out.start = snappedf(ends, 0.1)
	out.metre = snappedf(metre, 0.01)
	var say := func(text: String, bad: bool) -> void: out.notes.append({ text = text, bad = bad })
	if r.wires % 2: say.call("One wire has no partner, so it does nothing.", true)
	if r.fibres % 2: say.call("One fibre has no partner. Light needs one to go and one to come back.", true)
	if r.cores == 1: say.call("Power needs a way in and a way out, so at least two thick wires.", true)
	if out.pairs:
		if r.flat: say.call("In a flat cable the pairs cannot be twisted, so they hear every noise.", true)
		elif twist < 0.5: say.call("Loosely twisted pairs hear each other, and that slows them down.", true)
		if r.wire < 0.45: say.call("Such thin wires weaken the signal. It is slower and reaches %d m." % out.reach, true)
		if not r.shields and not r.flat and twist >= 0.5: say.call("Noise from outside limits it now. A shield doubles the speed.", false)
	if r.cores > 1 and out.amps < 10.0: say.call("It carries %s A. A machine that draws more makes it hot, and then it %s." % [out.amps, "stays hot" if has(r, "fireproof") else "burns through"], true)
	if out.tear < 1.0: say.call("One good pull tears it. Strong threads take the pull.", true)
	if not out.copper and not out.glass and not out.amps: out.why = "There is nothing in it that works yet."
	return out

## What this recipe does between two types of port: { speed, reach, amps }.
static func link(r: Dictionary, a: String, b: String) -> Dictionary:
	var me: Dictionary = report(r)
	var p := PlugsPart.gives(a)
	var q := PlugsPart.gives(b)
	var copper: float = minf(minf(p.copper, q.copper), me.pair * minf(me.pairs, minf(p.get("pairs", 4), q.get("pairs", 4))))
	var glass: float = minf(minf(p.glass, q.glass), 100.0 * me.lanes)
	if copper and (a == "rj45" or b == "rj45"): # ordinary ports only know these speeds
		var steps := [0.0, 0.1, 1.0, 2.5, 5.0, 10.0].filter(func(s: float) -> bool: return s <= copper + 0.01)
		copper = 0.0 if me.pairs < 2 else minf(steps[-1], 0.1 if me.pairs < 4 else INF)
	var reach := 100.0
	if copper and not glass: reach = me.reach if copper <= 10.0 else maxf(3.0, floorf(me.reach * 10.0 / copper))
	for t: String in [a, b]: if PlugsPart.is_own(t) and "boost" in Catalog.PORT[t].own.features: reach *= 3
	return { speed = PlugsPart._nice(copper + glass), reach = reach, amps = minf(me.amps, minf(p.amps, q.amps)) }

static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary: return {}
	var out := blank()
	for f: String in out:
		if not raw.has(f): continue
		var v: Variant = raw[f]
		if v is int and out[f] is float: v = float(v)
		if v is float and out[f] is int and v == floorf(v): v = int(v)
		if typeof(v) != typeof(out[f]) or (v is float and not is_finite(v)): return {}
		out[f] = v
	for f: String in MOST: out[f] = clampi(out[f], 0, MOST[f])
	out.shields = clampi(out.shields, 0, 3)
	out.twist = snappedf(clampf(out.twist, 0, 1), 0.05)
	out.wire = snappedf(clampf(out.wire, 0.2, 1.0), 0.05)
	out.core = snappedf(clampf(out.core, 0.3, 2.0), 0.05)
	if not FILLINGS.has(out.filling) or not SLEEVES.has(out.sleeve): return {}
	for f: String in ["paint", "stripe", "plug"]: if out[f] and not LooksPart.good(out[f]): return {}
	var some := []
	for f: String in FEATURES: if f in out.features: some.append(String(f))
	out.features = some
	out.name = out.name.strip_edges().left(24)
	out.text = out.text.strip_edges().left(24)
	return out
static func id_of(r: Dictionary) -> String: return "cord_" + JSON.stringify(JSON.from_native(r), "", true, true).sha1_text().left(12)

# ---------- making one ----------

## Called for every save, before anything in it is checked.
func sorts_in(state: Dictionary) -> Dictionary:
	var made: Variant = state.parts.get("cords", {}).get("made")
	if made is Dictionary: for id: Variant in made.keys():
		var r := clean(made[id])
		if not r or not r.name or id_of(r) != id or report(r).why: made.erase(id); continue
		r.shop = made[id].get("shop") != false
		made[id] = r
		WiringPart.SORTS[id] = _sort(r)
	return {}
static func _sort(r: Dictionary) -> Dictionary:
	var me := report(r)
	return { type = "copper" if me.copper else "fibre" if me.glass else "power", name = r.name, about = "Your own cable. %s." % carries(me), start = me.start, per_metre = me.metre, speed = me.copper + me.glass, reach = 300.0, amps = me.amps, recipe = r }
static func carries(me: Dictionary) -> String:
	var out := []
	if me.copper: out.append(PlugsPart.speed_text(me.copper) + " over copper")
	if me.glass: out.append(PlugsPart.speed_text(me.glass) + " over glass")
	if me.amps: out.append("%s A" % me.amps)
	return ", ".join(out)
static func takes(r: Dictionary, type: String) -> bool: ## can it be this type of cable
	var me := report(r)
	return { copper = me.copper, fibre = me.glass, power = me.amps }.get(type, 0.0) > 0

func locked(r: Dictionary) -> String:
	var keys: Array = [FILLINGS[r.filling].lock]
	if r.shields > 1: keys.append("cable:shield")
	for f: String in r.features: keys.append("cable:" + f)
	for k: String in keys: if k and game.lock_reason(k): return game.lock_reason(k)
	return ""

func make(raw: Dictionary) -> Dictionary:
	var why := game.lock_reason("tool:cable")
	var r := clean(raw)
	if not why and not r: why = "This cable cannot be made."
	if not why and not r.name: why = "Give your cable a name first."
	if not why: why = report(r).why
	if not why: why = locked(r)
	var id := id_of(r) if r else ""
	if not why and data.made.has(id) and data.made[id].shop: why = "You already have exactly this cable."
	if not why and data.made.values().any(func(o: Dictionary) -> bool: return o.shop and o.name.to_lower() == r.name.to_lower()): why = "You already have a cable with that name."
	if not why: why = game.money.cannot(FEE)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(FEE, r.name)
	r.shop = true
	data.made[id] = r
	game.bench.learn(game.state)
	game.touch("cord")
	game.happened.emit("cable_made", { design = id })
	return Game.yes({ sort = id })
func for_sale() -> Array: return data.made.keys().filter(func(id: String) -> bool: return data.made[id].shop)
## Cables that hang somewhere keep working, only no new ones are made.
func drop(id: String) -> Dictionary:
	if not data.made.has(id): return Game.no("That cable is already gone.")
	game.mark()
	if game.cables().any(func(c: Dictionary) -> bool: return c.spec.get("sort") == id): data.made[id].shop = false
	else: data.made.erase(id)
	for p: String in game.wiring.data.presets.keys(): if game.wiring.data.presets[p].choice.get("sort") == id: game.wiring.data.presets[p].choice.erase("sort")
	game.touch("cord")
	return Game.yes()

static func to_code(r: Dictionary) -> String:
	var plain := clean(r)
	return "CABLE-" + Marshalls.utf8_to_base64(JSON.stringify([1, plain])).replace("=", "")
static func from_code(code: String) -> Dictionary:
	code = code.strip_edges()
	if not code.begins_with("CABLE-") or code.length() > 3000: return {}
	code = code.trim_prefix("CABLE-")
	if RegEx.create_from_string("[^A-Za-z0-9+/]").search(code): return {}
	while code.length() % 4: code += "="
	var read := JSON.new()
	if read.parse(Marshalls.base64_to_utf8(code)) != OK or not read.data is Array or read.data.size() != 2 or read.data[0] != 1.0: return {}
	return clean(read.data[1])

# ---------- many at once ----------

## Give all these cables another sort, as one step. Those it does not fit are left alone. { count, price, left }
func swap_all(ids: Array, sort: String, really := true) -> Dictionary:
	var plans := {}
	var sum := 0
	for id: String in ids:
		var c := game.cable(id)
		if not c or c.spec.get("sort") == sort: continue
		var p := game.wiring.plan(c.a, c.b, { sort = sort })
		if p.ok: plans[id] = p; sum += p.price
	var left := ids.size() - plans.size()
	if not plans: return Game.no("It fits none of these cables.")
	if not really: return Game.yes({ count = plans.size(), price = sum, left = left })
	var why := game.money.cannot(sum)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(sum, "%d cables" % plans.size())
	for id: String in plans: _become(game.cable(id), plans[id].more)
	game.touch("cable")
	return Game.yes({ count = plans.size(), price = sum, left = left })
func _become(c: Dictionary, more: Dictionary) -> void:
	c.spec = more.spec
	c.paint = more.paint
	if more.get("tidy"): c.tidy = true

## Cables that run together: between the same two machines, or for power between the same machine and any strip.
func bundle(id: String) -> Array:
	var c := game.cable(id)
	if not c: return []
	var ends := func(k: Dictionary) -> Array:
		var out := [k.a, k.b].map(func(ref: String) -> String: return "strip" if game.gear.is_strip(game.gear.owner(ref)) else game.gear.owner(ref).id)
		out.sort()
		return out
	return game.cables().filter(func(k: Dictionary) -> bool: return ends.call(k) == ends.call(c)).map(func(k: Dictionary) -> String: return k.id)

# ---------- made by hand ----------

## Replace a cable by one the player put together. `work`: { wires = [order, order] } for ordinary copper plugs, or { clean = 0 to 1 }
## for how well the glass was polished. `many`: other cables made the same way at once. Costs half, and is as good as the work.
func by_hand(id: String, sort: String, work: Dictionary, many := []) -> Dictionary:
	var plans := {}
	var sum := 0
	for k: String in [id] + many:
		var c := game.cable(k)
		if not c or plans.has(k): continue
		var p := game.wiring.plan(c.a, c.b, { sort = sort } if sort else {})
		if not p.ok:
			if k == id: return p
			continue
		plans[k] = p
		sum += hand_price(p)
	if not plans: return Game.no("That cable is already gone.")
	if work.has("wires") and not (work.wires.size() == 2 and work.wires.all(WiringPart.good_order)): return Game.no("Put all eight wires in both plugs first.")
	var why := game.money.cannot(sum)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(sum, "Cable from the roll")
	for k: String in plans:
		var c := game.cable(k)
		_become(c, plans[k].more)
		if work.has("wires") and c.type == "copper": c.spec.wires = work.wires.duplicate()
		if work.has("clean") and c.type == "fibre" and work.clean < 0.9: c.spec.dirt = 1 if work.clean > 0.5 else 2
	game.touch("cable")
	return Game.yes({ count = plans.size(), price = sum })
static func hand_price(p: Dictionary) -> int: return maxi(1, ceili(p.price * 0.5))

# ---------- in the running game ----------

## The cable breaks in the player's hand, or burns through. It is gone.
func break_cable(id: String, by: String) -> void:
	var c := game.cable(id)
	if not c: return
	var text := "%s to %s" % [game.gear.owner(c.a).name, game.gear.owner(c.b).name]
	game.gear.unplug(id)
	data.heat.erase(id)
	game.happened.emit("cable_broke", { cable = id, by = by, between = text })
## How hard one can pull at it, next to the clip of an ordinary plug.
func tear_of(c: Dictionary) -> float:
	var r := recipe_of(game.wiring.sort_of(c))
	return report(r).tear if r else 5.0
func feature(c: Dictionary, what: String) -> bool: return has(recipe_of(game.wiring.sort_of(c)), what)
## Water on the floor gets into copper that hangs loose, unless there is gel in it.
func wet(c: Dictionary) -> bool:
	if c.type != "copper" or c.tidy or not game.part("wild").data.puddles or game.wiring.slack(c) < 0.5: return false
	var r := recipe_of(game.wiring.sort_of(c))
	if r and (r.filling == "gel" or has(r, "second")): return false
	return [c.a, c.b].any(func(ref: String) -> bool:
		var k := game.rack(game.gear.owner(ref).rack)
		return k and game.part("wild").wet(game.room.box(k), k.room))

## Amps through a power cord now, and what it may carry.
func amps_in(c: Dictionary) -> float:
	if c.type != "power": return 0.0
	var ref: String = c.b if game.gear.is_strip(game.gear.owner(c.a)) else c.a
	var d := game.gear.owner(ref)
	var from := game.power.live_inlets(d)
	return game.power.watts(d) / from.size() / PowerPart.VOLTS if from.any(func(i: Dictionary) -> bool: return i.ref == ref) else 0.0
func too_thin() -> Array: ## power cords with more current than they carry
	return game.cables().filter(func(c: Dictionary) -> bool: return c.type == "power" and game.wiring.rating(c).amps < 10.0 and amps_in(c) > game.wiring.rating(c).amps)

func tick(_hours: float, _seconds: float) -> void:
	if not each_second(): return
	var hot := too_thin()
	for id: String in data.heat.keys():
		if hot.any(func(c: Dictionary) -> bool: return c.id == id): continue
		data.heat[id] -= 2.0
		if data.heat[id] <= 0 or not game.cable(id): data.heat.erase(id)
	for c: Dictionary in hot:
		var over: float = amps_in(c) / maxf(0.5, game.wiring.rating(c).amps)
		data.heat[c.id] = minf(HOT, data.heat.get(c.id, 0.0) + over * over - 1.0)
		if data.heat[c.id] >= HOT and game.rules.cords_burn and not feature(c, "fireproof"): game.act_as("heat", break_cable.bind(c.id, "heat"))

func alerts() -> Array:
	return too_thin().map(func(c: Dictionary) -> Dictionary:
		var d := game.gear.owner(c.b if game.gear.is_strip(game.gear.owner(c.a)) else c.a)
		return AlertsPart.say("cord " + c.id, 2, c.id, "The power cord of %s is too thin and gets hot" % d.name, "Use a thicker cord, or spread the load over two."))

func loaded() -> void:
	game.bench.learn(game.state)
	for id: Variant in data.heat.keys(): if not id is String or not data.heat[id] is float or not is_finite(data.heat[id]) or not game.cable(id): data.heat.erase(id)
func undone(_was: Dictionary) -> void: game.bench.learn(game.state)
