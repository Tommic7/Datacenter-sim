class_name WiringPart extends Part
## What cables there are, how long they must be, and the player's presets for them.
##
##   a choice   { sort, length, paint, stripe, plug_a, plug_b, label }, every field may be left out. This is what the player picks
##              for a cable. Nothing picked means Automatic: the usual sort, in the shortest length that reaches.
##   a preset   a choice with a name. It can stand for a use, such as "feed A": new cables for that use then follow it.
##
## Sort, length, stripe and plug colours are kept in cable.spec, colour and label in cable.paint and cable.label.
## A copper cable the player made has spec.wires = [order at end a, order at end b], see wire_speed.
## How fast a link really is, the network part decides. It can ask rating(cable) and length_of(cable).

## The first sort of a type is the usual one. price = start + metres * per_metre. speed in Gb/s, reach in metres.
static var SORTS: Dictionary = { ## the player's own cables are added while the game runs, see rules/parts/cords.gd
	"cord" = { type = "power", name = "Power cord", about = "Carries up to 10 A.", start = 5.0, per_metre = 0.5, speed = 0.0, reach = 5.0, amps = 10.0 },
	"cat6a" = { type = "copper", name = "Fast copper (Cat 6A)", about = "10 Gb/s, up to 100 m.", start = 8.0, per_metre = 0.5, speed = 10.0, reach = 100.0 },
	"cat5e" = { type = "copper", name = "Plain copper (Cat 5e)", about = "1 Gb/s, up to 100 m. Half the price.", start = 4.0, per_metre = 0.25, speed = 1.0, reach = 100.0 },
	"multi" = { type = "fibre", name = "Fibre (multimode)", about = "100 Gb/s, up to 100 m.", start = 27.0, per_metre = 0.5, speed = 100.0, reach = 100.0 },
	"single" = { type = "fibre", name = "Long-distance fibre (single-mode)", about = "100 Gb/s, up to 10 km. For links between buildings.", start = 58.0, per_metre = 0.3, speed = 100.0, reach = 10000.0 },
	"dac" = { type = "fibre", name = "Short direct cable (DAC)", about = "100 Gb/s for little money, up to 3 m. Does not fit the carrier panel.", start = 12.0, per_metre = 3.0, speed = 100.0, reach = 3.0, only = "sfp" },
	"made-cu" = { type = "copper", name = "Your own copper cable", about = "As many wires as its plugs have contacts.", start = 6.0, per_metre = 1.2, speed = 10.0, reach = 100.0, own = true }, # speed and reach follow from the plugs
	"made-gl" = { type = "fibre", name = "Your own fibre", about = "As many fibres as its plugs have.", start = 20.0, per_metre = 0.8, speed = 100.0, reach = 100.0, own = true },
}
const LENGTHS := [0.5, 1.0, 2.0, 3.0, 5.0, 7.0, 10.0, 15.0, 20.0, 30.0, 50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0]
const COLOURS := ["paint", "stripe", "plug_a", "plug_b"]
const OTHER_ROOM := 15.0 ## metres of way between two rooms, a guess until rooms have a place on a map

func order() -> int: return 2
func fresh() -> Dictionary: return { presets = {}, uses = {} } ## id -> { id, name, type, choice }; "feed A" -> preset id

# ---------- how long ----------

## Metres of cable between two ports, the way a hand would lead it.
func need(a: String, b: String) -> float:
	var d := game.gear.owner(a)
	var e := game.gear.owner(b)
	if not d or not e or not d.rack or not e.rack: return 0.5
	var p := _spot(d, a)
	var q := _spot(e, b)
	if d.rack == e.rack: return (absf(p.x - q.x) + absf(p.y - q.y)) / 1000.0 + 0.15
	var r := game.rack(d.rack)
	var s := game.rack(e.rack)
	var over: float = OTHER_ROOM if r.room != s.room else absf(r.x - s.x) + absf(r.y - s.y) # up, over the top, and down again
	return (p.y + q.y) / 1000.0 + over + 0.5
func _spot(d: Dictionary, ref: String) -> Vector2:
	var p := game.gear.port(ref)
	return Vector2(-60.0 if d.side == "A" else Catalog.W + 60, p.y) if game.gear.is_strip(d) else Vector2(p.x, d.slot * Catalog.U + p.y)

## A stretchy cable reaches further than it is long.
static func give(sort: String) -> float: return 1.33 if CordsPart.has(SORTS.get(sort, {}).get("recipe", {}), "stretch") else 1.0
func length_of(c: Dictionary) -> float: ## what the player chose, or on Automatic the shortest that reaches
	return c.spec.get("length", 0.0) if c.spec.get("length", 0.0) > 0 else _shortest(need(c.a, c.b) / give(sort_of(c)))
func _shortest(metres: float) -> float:
	for l: float in LENGTHS: if l >= metres: return l
	return INF
## Metres that hang loose behind the machines.
func slack(c: Dictionary) -> float: return maxf(0.0, length_of(c) - need(c.a, c.b))
## Loose cable behind one rack, in metres. Tied cables do not count. For the air that has to get past.
func slack_in(rack: String) -> float:
	return game.cables().reduce(func(n: float, c: Dictionary) -> float:
		return n + (_in_the_way(c) if not c.tidy and (game.gear.owner(c.a).rack == rack or game.gear.owner(c.b).rack == rack) else 0.0), 0.0)
func _in_the_way(c: Dictionary) -> float: # a flat one, a thin one or a coil leaves more room for the air
	var r: Dictionary = rating(c).get("recipe", {})
	if not r: return slack(c)
	return slack(c) * minf(3.0, pow(CordsPart.report(r).d / 5.6, 2)) * (0.4 if r.flat else 1.0) * (0.25 if r.coil else 1.0)
## A cable that no longer reaches, or {}. Asked after something moved.
func too_short() -> Dictionary:
	for c: Dictionary in game.cables(): if length_of(c) * give(sort_of(c)) < need(c.a, c.b) or length_of(c) > rating(c).reach: return c
	return {}

# ---------- which cable ----------

static func usual(type: String) -> String:
	for s: String in SORTS: if SORTS[s].type == type: return s
	return ""
func sort_of(c: Dictionary) -> String:
	if SORTS.get(c.spec.get("sort", ""), {}).has("recipe"): return c.spec.sort
	if c.type != "power" and _own_ends(c.a, c.b): return "made-cu" if c.type == "copper" else "made-gl"
	return c.spec.get("sort", "") if SORTS.has(c.spec.get("sort", "")) and not SORTS[c.spec.sort].has("own") else usual(c.type)
func rating(c: Dictionary) -> Dictionary: return _rated(sort_of(c), c.a, c.b)
func _own_ends(a: String, b: String) -> bool: return PlugsPart.is_own(game.gear.port(a).get("type", "")) or PlugsPart.is_own(game.gear.port(b).get("type", ""))
## A sort of cable between these two ports. With an own plug on it, the plugs decide how fast and how far.
func _rated(sort: String, a: String, b: String) -> Dictionary:
	var mine: Dictionary = SORTS[sort].get("recipe", {})
	if not mine and not _own_ends(a, b): return SORTS[sort]
	var p: String = game.gear.port(a).get("type", "")
	var q: String = game.gear.port(b).get("type", "")
	var out: Dictionary = SORTS[sort].duplicate()
	if mine:
		out.type = Catalog.cable_for(p, q)
		out.merge(CordsPart.link(mine, p, q), true)
		for t: String in [p, q]: if PlugsPart.is_own(t): out.start += Catalog.PORT[t].report.plug_price
		return out
	for t: String in [p, q]: if PlugsPart.is_own(t):
		out.start += Catalog.PORT[t].report.plug_price
		if out.type != "power": out.reach = minf(out.reach, Catalog.PORT[t].report.reach) if out.type == "copper" else out.reach * (3 if "boost" in Catalog.PORT[t].own.features else 1)
		else: out.amps = minf(out.amps, Catalog.PORT[t].report.amps)
	if out.type != "power": out.speed = PlugsPart.link_speed(p, q)
	return out
func sorts_for(a: String, b: String, all := false) -> Array: ## every sort that fits these two ports
	var p := game.gear.port(a)
	var q := game.gear.port(b)
	if not p or not q: return []
	var type := Catalog.cable_for(p.type, q.type)
	var mine: Array = game.cords.data.made.keys().filter(func(s: String) -> bool: return (all or game.cords.data.made[s].shop) and SORTS.has(s) and CordsPart.takes(SORTS[s].recipe, type) and (type == "power" or CordsPart.link(SORTS[s].recipe, p.type, q.type).speed > 0)) if type else []
	if _own_ends(a, b): return [] if not type else (["cord"] if type == "power" else ["made-cu"] if type == "copper" else ["made-gl"]) + mine
	return SORTS.keys().filter(func(s: String) -> bool: return SORTS[s].type == type and not SORTS[s].has("own") and not SORTS[s].has("recipe") and SORTS[s].get("only", p.type) == p.type and SORTS[s].get("only", q.type) == q.type) + mine
func lengths(sort: String, metres := 0.0) -> Array: return LENGTHS.filter(func(l: float) -> bool: return l >= metres and l <= SORTS[sort].reach)
func price(sort: String, length: float) -> int: return _cost(SORTS[sort], length)
func price_of(c: Dictionary) -> int: return _cost(rating(c), length_of(c)) ## the same cable once more
static func _cost(s: Dictionary, length: float) -> int: return roundi(s.start + s.per_metre * length)

## What a cable is for: "feed A", "network", "uplink" (fibre) or "manage".
func use_of(a: String, b: String) -> String:
	for ref: String in [a, b]:
		var d := game.gear.owner(ref)
		if d and game.gear.is_strip(d): return "feed " + d.side
	if game.gear.port(a).get("role") == "manage" or game.gear.port(b).get("role") == "manage": return "manage"
	return "uplink" if not Catalog.is_copper(game.gear.port(a).get("type", "")) else "network"

## Turn a choice into a cable for these two ports: { ok, why, price, name, more }. `more` goes to gear.join.
## Without a choice the preset for this use is followed, as far as it fits.
func plan(a: String, b: String, choice := {}) -> Dictionary:
	var fits := sorts_for(a, b)
	if not fits: return Game.no("No cable fits both.")
	var metres := need(a, b)
	var mine := choice.duplicate()
	if choice.is_empty():
		mine = data.presets.get(data.uses.get(use_of(a, b), ""), {}).get("choice", {}).duplicate()
		if mine.get("sort", "") not in fits or SORTS[mine.sort].reach < metres: mine.erase("sort")
		if mine.get("length", 0.0) < metres or mine.length > _rated(mine.get("sort", fits[0]), a, b).reach: mine.erase("length")
	var why := wrong(mine)
	if why: return Game.no(why)
	var sort: String = mine.get("sort", "") if mine.get("sort", "") else fits[0]
	if sort not in fits: return Game.no("%s does not fit these ports." % SORTS[sort].name)
	var length: float = mine.get("length", 0.0)
	metres /= give(sort)
	if length <= 0: length = _shortest(metres)
	if length < metres: return Game.no("That cable is too short. It takes %.1f m." % metres)
	var made := _rated(sort, a, b)
	if length > made.reach: return Game.no("%s goes no further than %d m." % [made.name, made.reach])
	var spec := {}
	for f: String in ["sort", "length", "stripe", "plug_a", "plug_b"]: if mine.get(f): spec[f] = mine[f]
	var more := { spec = spec, paint = mine.get("paint", ""), label = clean_label(mine.get("label", "")) }
	var own: Dictionary = SORTS[sort].get("recipe", {})
	if own: # an own cable brings its own colours, unless the player asked for others
		spec.sort = sort
		if not more.paint: more.paint = own.paint
		if own.stripe and not spec.get("stripe"): spec.stripe = own.stripe
		for f: String in ["plug_a", "plug_b"]: if own.plug and not spec.get(f): spec[f] = own.plug
		if CordsPart.has(own, "bends"): more.tidy = true
	return Game.yes({ price = _cost(made, length), length = length, name = SORTS[sort].name, more = more })

## Is this a choice that makes sense? "" or a sentence.
func wrong(choice: Dictionary) -> String:
	for f: String in choice:
		var v: Variant = choice[f]
		if f in COLOURS and not (v is String and (v == "" or LooksPart.good(v))): return "That is not a colour."
		if f == "sort" and not (v is String and (v == "" or SORTS.has(v))): return "There is no such cable."
		if f == "length" and not (v is float and (v == 0.0 or v in LENGTHS)): return "Cables are not sold in that length."
		if f == "label" and not v is String: return "That is not a label."
	return ""
static func clean_label(text: String) -> String: return text.strip_edges().left(18)

# ---------- making your own ends ----------

const PAIR := "ooggbbnn" ## orange, green, blue, brown: which pair each wire 0 to 7 is from. 0 white-orange, 1 orange, 2 white-green, 3 green, 4 blue, 5 white-blue, 6 white-brown, 7 brown
const ORDERS := { "T568B" = "01245367", "T568A" = "23045167" } ## the two orders everyone uses. Position in the text is the pin
const PLUG_COST := 1.0 ## for two plugs. The cable comes off a roll at half price

## Gb/s through the wires, whatever the cable could do. 0 is dead, INF is no limit.
func wire_speed(c: Dictionary) -> float: return speed_of(c.spec.wires[0], c.spec.wires[1]) if c.spec.get("wires") else INF
## Pins 1, 2, 3 and 6 carry the slow signal, and all eight are needed for the fast one. Wires that belong together must share a pair.
static func speed_of(a: String, b: String) -> float:
	var swap := { 0: 2, 1: 5, 2: 0, 5: 1 } # one end A and the other B crosses two pairs, which modern ports sort out
	var straight := range(8).filter(func(i: int) -> bool: return a[i] == b[i])
	var crossed := range(8).filter(func(i: int) -> bool: return a[i] == b[swap.get(i, i)])
	var right: Array = straight if straight.size() >= crossed.size() else crossed
	if not [0, 1, 2, 5].all(func(i: int) -> bool: return i in right): return 0.0
	var pairs := [[0, 1], [2, 5], [3, 4], [6, 7]].all(func(p: Array) -> bool: return PAIR[a[p[0]].to_int()] == PAIR[a[p[1]].to_int()])
	return INF if right.size() == 8 and pairs else 0.1
static func good_order(o: Variant) -> bool: return o is String and o.length() == 8 and range(8).all(func(i: int) -> bool: return o.contains(str(i)))

## Join two copper ports with a cable made by hand. Cheaper, and exactly as good as the order of its wires.
func hand_made(a: String, b: String, wires: Array, choice := {}) -> Dictionary:
	if wires.size() != 2 or not wires.all(good_order): return Game.no("Put all eight wires in both plugs first.")
	var why := game.gear.cannot_join(a, b)
	if why: return Game.no(why)
	if game.gear.port(a).type != "rj45": return Game.no("Only copper network cable can be made by hand.")
	var p := plan(a, b, choice)
	if not p.ok: return p
	var cost := hand_price(p)
	why = game.money.cannot(cost)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(cost, "Cable from the roll")
	p.more.spec.wires = wires.duplicate()
	return Game.yes({ cable = game.gear.join(a, b, p.more).id, speed = speed_of(wires[0], wires[1]) })
func hand_price(p: Dictionary) -> int: return ceili(PLUG_COST + SORTS[p.more.spec.get("sort", "cat6a")].per_metre / 2.0 * p.length)

# ---------- what the player does ----------

## Swap a cable for another sort or length. The old one is thrown away.
func change(id: String, choice: Dictionary) -> Dictionary:
	var c := game.cable(id)
	if not c: return Game.no("That cable is already gone.")
	var mine := { sort = c.spec.get("sort", ""), length = c.spec.get("length", 0.0) }
	for f: String in ["sort", "length"]: if choice.has(f): mine[f] = choice[f]
	var p := plan(c.a, c.b, mine)
	if not p.ok: return p
	var same: bool = (mine.sort if mine.sort else usual(c.type)) == sort_of(c) and p.length == length_of(c)
	if not same:
		var why := game.money.cannot(p.price)
		if why: return Game.no(why)
	game.mark()
	if not same: game.money.pay(p.price, p.name)
	for f: String in ["sort", "length"]:
		if mine[f]: c.spec[f] = mine[f]
		else: c.spec.erase(f)
	if not same:
		c.spec.erase("wires")
		for f: String in ["stripe", "plug_a", "plug_b"]: if p.more.spec.get(f): c.spec[f] = p.more.spec[f]
		if SORTS.get(c.spec.get("sort", ""), {}).has("recipe"): c.paint = p.more.paint
		if p.more.get("tidy"): c.tidy = true
	game.touch("cable")
	return p

## Keep a choice under a name. Gives { preset }.
func save_preset(name: String, type: String, choice: Dictionary) -> Dictionary:
	name = name.strip_edges().left(28)
	if not name: return Game.no("Give it a name first.")
	if not Catalog.CABLE.has(type): return Game.no("There is no such cable.")
	var why := wrong(choice)
	if not why and choice.get("sort") and SORTS[choice.sort].type != type: why = "There is no such cable."
	if why: return Game.no(why)
	game.mark()
	var id := game.new_id("w")
	data.presets[id] = { id = id, name = name, type = type, choice = choice.duplicate() }
	game.touch("preset")
	return Game.yes({ preset = id })
func drop_preset(id: String) -> Dictionary:
	if not data.presets.has(id): return Game.no("That is already gone.")
	game.mark()
	data.presets.erase(id)
	for use: String in data.uses.keys(): if data.uses[use] == id: data.uses.erase(use)
	game.touch("preset")
	return Game.yes()

## New cables for this use follow a preset from now on. "" stops that. `all` also colours the cables that hang there already.
func follow(use: String, preset: String, all := false) -> Dictionary:
	if preset and (not data.presets.has(preset) or data.presets[preset].type != use_type(use)): return Game.no("That preset is for another sort of cable.")
	game.mark()
	if preset: data.uses[use] = preset
	else: data.uses.erase(use)
	if all: for c: Dictionary in game.cables(): if use_of(c.a, c.b) == use:
		var look: Dictionary = data.presets[preset].choice if preset else {}
		c.paint = look.get("paint", "")
		for f: String in ["stripe", "plug_a", "plug_b"]:
			if look.get(f): c.spec[f] = look[f]
			else: c.spec.erase(f)
	game.touch("preset")
	return Game.yes()
static func use_type(use: String) -> String: return "power" if use.begins_with("feed ") else "fibre" if use == "uplink" else "copper"

func loaded() -> void:
	for id in data.presets.keys():
		var p: Variant = data.presets[id]
		if not (p is Dictionary and p.get("name") is String and Catalog.CABLE.has(p.get("type")) and p.get("choice") is Dictionary and wrong(p.choice) == ""): data.presets.erase(id); continue
		p.id = id
		p.name = p.name.left(28)
	for use in data.uses.keys(): if not (use is String and data.presets.has(data.uses[use])): data.uses.erase(use)
	for c: Dictionary in game.cables():
		var spec := {}
		for f: String in ["sort", "length", "stripe", "plug_a", "plug_b"]: if c.spec.has(f) and wrong({ f: c.spec[f] }) == "": spec[f] = c.spec[f]
		if spec.get("sort") and (spec.sort not in sorts_for(c.a, c.b, true) or SORTS[spec.sort].has("own")): spec.erase("sort")
		c.spec.merge(spec, true)
		var w: Variant = c.spec.get("wires")
		if w != null and not (w is Array and w.size() == 2 and w.all(good_order) and c.type == "copper"): c.spec.erase("wires")
		for f: String in ["sort", "length", "stripe", "plug_a", "plug_b"]: if not spec.has(f): c.spec.erase(f)
