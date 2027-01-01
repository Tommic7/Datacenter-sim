class_name Catalog extends RefCounted
## What you can own. Sizes and port positions are in millimetres, seen from the rear, from the machine's top-left corner.
## Parts add kinds through Part.kinds(). Kinds the player designs live in the save, in state.kinds, with the same shape.

const U := 44.45 ## one rack unit
const W := 482.6 ## width of a 19-inch panel

static var PORT: Dictionary = { ## the player's own ports are added while the game runs, see rules/parts/plugs.gd
	c14 = { size = Vector2(27, 20), name = "power inlet" },
	c13 = { size = Vector2(27, 20), name = "power outlet" },
	rj45 = { size = Vector2(13.4, 12), name = "copper port" },
	sfp = { size = Vector2(14, 10.5), name = "fibre port" },
	lc = { size = Vector2(14, 11), name = "carrier fibre" },
}
const CABLE := {
	power = { d = 8.0, name = "Power cord", price = 6, ends = [["c13", "c14"]] },
	copper = { d = 5.6, name = "Copper patch cord", price = 9, ends = [["rj45", "rj45"]] },
	fibre = { d = 3.2, name = "Fibre patch cord", price = 28, ends = [["sfp", "sfp"], ["sfp", "lc"]] },
}

## Every kind has all of these, so nobody has to ask whether a field is there. Any other field is kept as it is.
const BLANK := {
	name = "", about = "", sort = "passive", ## server, network, passive or strip: decides how it is drawn
	u = 1, price = 0, idle = 0.0, max = 0.0, kg = 5.0,
	ports = [], ## [{ id, type, x, y, label, and if needed flip }]
	shop = true, fixed = false, lock = "",
	gives = {}, ## { compute = cores, storage = terabytes }
	drives = 0, latch = "compute",
	build = {}, ## the case and parts it is made of, see rules/parts/bench.gd. Size, ports, watts, price and gives then follow from it
	parts = {}, ## what is in this machine now: { cpu = [part, …], disk = [part, …] }
	lacks = "", ## why it could not even start, such as "It has no processor."
	passes = "", ## "network": hands traffic on between all its ports, like a switch.
	## "pairs": what comes in at a port leaves only at its partner in `pairs`, like a firewall.
	pairs = [], ## [["in1", "out1"], ["in2", "out2"]]
	source = "", ## "network": this is where the internet comes in
}

var _game: Game
var _own: Dictionary = {} # kinds that belong to the game itself

func _init(game: Game) -> void: _game = game

func add_all(kinds: Dictionary) -> void:
	for id in kinds: _own[id] = _full(id, kinds[id])

func _full(id: String, spec: Dictionary) -> Dictionary:
	var out := BLANK.duplicate(true).merged(spec, true)
	out.kind = id
	return out

func has(id: String) -> bool: return _own.has(id) or _game.state.kinds.has(id)
func kind(id: String) -> Dictionary: return _own[id] if _own.has(id) else _game.state.kinds.get(id, BLANK)
func all() -> Array: return _own.values() + _game.state.kinds.values()
func for_sale() -> Array: return all().filter(func(k: Dictionary) -> bool: return k.shop)

## Keep a design in the save under a new id. Returns that id, or "" if the design makes no sense.
func design(spec: Dictionary) -> String:
	var id := _game.new_id("own")
	var k := _full(id, spec)
	if not good(k): return ""
	_game.state.kinds[id] = k
	return id

## Is this a machine that could exist? Asked of every design that comes from a save or another player.
func good(k: Dictionary) -> bool:
	for f in BLANK:
		if not k.has(f): return false
		if typeof(k[f]) != typeof(BLANK[f]) and not (BLANK[f] is float and k[f] is int): return false
	if k.u < 1 or k.u > 12 or k.price < 0 or k.price > 10_000_000 or k.drives < 0 or k.drives > 60: return false
	for f in ["idle", "max", "kg"]: if not is_finite(k[f]) or k[f] < 0 or k[f] > 50_000: return false
	if k.name.length() > 60 or k.ports.size() > 96 or k.sort not in ["server", "network", "passive"]: return false
	for g in k.gives: if not (k.gives[g] is int or k.gives[g] is float) or not (k.gives[g] >= 0 and k.gives[g] < 1_000_000): return false
	var seen := {}
	for p in k.ports:
		if not p is Dictionary or not PORT.has(p.get("type")) or not p.get("id") is String or not p.get("label") is String: return false
		if not (p.get("x") is float or p.get("x") is int) or not (p.get("y") is float or p.get("y") is int): return false
		if not (p.x >= 0 and p.x <= W and p.y >= 0 and p.y <= k.u * U) or p.id == "" or p.id.contains(":") or seen.has(p.id): return false
		seen[p.id] = true
	for pair in k.pairs: if not pair is Array or pair.size() != 2 or not seen.has(pair[0]) or not seen.has(pair[1]): return false
	return k.build.is_empty() or _game.bench.wrong(k.build) == ""

## Which cable joins these two sorts of port, or "".
static func cable_for(a: String, b: String) -> String:
	for type: String in CABLE:
		for e: Array in CABLE[type].ends:
			if (e[0] == a and e[1] == b) or (e[0] == b and e[1] == a): return type
	if not PlugsPart.is_own(a) and not PlugsPart.is_own(b): return ""
	var p := PlugsPart.gives(a) # an own port takes a cable with the right plug at each end, as long as both carry the same
	var q := PlugsPart.gives(b)
	if p.copper and q.copper: return "copper"
	if p.glass and q.glass: return "fibre"
	return "power" if (a == "c13" and q.amps) or (b == "c13" and p.amps) else ""
static func is_power(type: String) -> bool: return PlugsPart.gives(type).amps > 0
static func is_inlet(type: String) -> bool: return type != "c13" and is_power(type) ## where a machine takes its power in
static func is_glass(type: String) -> bool: return type != "lc" and PlugsPart.gives(type).glass > 0 ## a fibre port of a machine, not of the carrier
static func is_copper(type: String) -> bool: return PlugsPart.gives(type).copper > 0

## Size of a machine in mm.
static func size_of(k: Dictionary) -> Vector2: return Vector2(k.get("w", W), k.get("h", k.u * U))

# ---------- laying out ports ----------

static func row(n: int, prefix: String, type: String, x: float, y: float, pitch: float, label: String) -> Array:
	var out := []
	for i in n: out.append({ id = prefix + str(i + 1), type = type, x = x + i * pitch, y = y, label = "%s %d" % [label, i + 1] })
	return out

## Two rows as on a real switch: odd numbers above, even below, and the upper ones upside down.
static func two_rows(n: int, prefix: String, type: String, x: float, pitch: float, label: String) -> Array:
	var out := []
	for i in n: out.append({ id = prefix + str(i + 1), type = type, x = x + (i >> 1) * pitch + (i >> 3) * 6, y = 8.0 + (i % 2) * 16, label = "%s %d" % [label, i + 1], flip = i % 2 == 0 })
	return out

## The rear of a server of any height: its power supplies at the bottom left, then management and network.
static func server_ports(u: int, supplies := 2, nics := 2) -> Array:
	var y := (u - 1) * U
	var out := []
	for i in supplies: out.append({ id = "psu%d" % (i + 1), type = "c14", x = 34.0 + i * 78, y = y + 12, label = "power supply %d" % (i + 1) })
	out.append({ id = "mgmt", type = "rj45", x = 186.0, y = y + 25, label = "management port" })
	return out + row(nics, "eth", "rj45", 232, y + 25, 18, "network port")
