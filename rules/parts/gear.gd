class_name GearPart extends Part
## Machines and cables: where they are, what is plugged into what, and everything the player does with them.
## A port is written "d3:psu1": the machine's id and the port's id. One in a block of ports is "x12:1": the block's id and
## the number, so that it stays the same when the block moves. Never put a ref together yourself, ask ref_of(machine, port).
## Every action gives { ok, why }. `why` is a plain sentence for the player.

func order() -> int: return 1

func rules() -> Dictionary:
	return { tug_out = true } ## pulling hard on a cable takes its plug out; false: it only tightens

func kinds() -> Dictionary:
	return {
		compute = {
			name = "Compute server", about = "Runs customers' software. Two power supplies, so it can survive losing one feed.",
			sort = "server", build = BenchPart.recipe("1u", { cpu = "cpu-8", mem = ["mem-s", 2], disk = ["flash", 8], fan = ["fan", 6], psu = ["psu", 2], ctl = "ctl", bay = "cu-2" }, 1),
		},
		storage = {
			name = "Storage server", about = "Twelve large drives for files, backups and video.",
			sort = "server", latch = "storage", build = BenchPart.recipe("2u", { cpu = "cpu-4", mem = ["mem-s", 2], disk = ["big", 12], fan = ["fan", 4], psu = ["psu", 2], ctl = "ctl", bay = "cu-2" }, 2),
		},
		switch = {
			name = "24-port switch", about = "Joins machines into one network. Copper to the servers, fibre to the carrier or another switch.",
			sort = "network", build = BenchPart.recipe("switch", { psu = "psu", bay = ["cu-4", 6, "sfp-2", 2] }),
		},
		carrier = {
			name = "Carrier panel", about = "Where the internet enters the room. Four fibre lines, no power needed.",
			kg = 2.0, shop = false, fixed = true, source = "network", ports = Catalog.row(4, "line", "lc", 60, 17, 34, "line"),
		},
		blank = { name = "Blanking panel", about = "Covers an empty space so hot air cannot loop back to the front.", price = 18, kg = 0.6 },
		strip = _strip("Power strip", "Ten outlets behind one breaker.", 860.0, 10, 92, 74),
		strip_short = _strip("Short power strip", "Six outlets behind one breaker, for a small rack.", 345.0, 6, 84, 44),
	}

func _strip(name: String, about: String, h: float, n: int, y: float, pitch: float) -> Dictionary:
	return { name = name, about = about, sort = "strip", u = 0, w = 46.0, h = h, shop = false, fixed = true,
		ports = range(n).map(func(i: int) -> Dictionary: return { id = "o%d" % (i + 1), type = "c13", x = 9.5, y = y + i * pitch, label = "outlet %d" % (i + 1) }) }

func is_strip(d: Dictionary) -> bool: return game.kind(d).sort == "strip"

func seed_game() -> void:
	var r: Dictionary = game.racks()[0]
	add("carrier", { rack = r.id, slot = 0, name = "Carrier panel", on = true })
	add("switch", { name = "Switch 1" })
	add("compute", { name = "Compute server 1" })

# ---------- finding things ----------

func owner(ref: String) -> Dictionary: ## the machine this port is on
	var first := ref.get_slice(":", 0)
	return game.device(first) if game.state.devices.has(first) else game.bench.home(first)
func port(ref: String) -> Dictionary:
	var d := owner(ref)
	if not d: return {}
	var last := ref.get_slice(":", 1)
	return ports_of(d).get(last if ref.begins_with(d.id + ":") else "%s.%s" % [game.bench.place_of(ref.get_slice(":", 0)), last], {})
static func ref_of(d: Dictionary, p: Dictionary) -> String: return p.ref if p.has("ref") else "%s:%s" % [d.id, p.id]
## Every port of a machine as a ref. With a role ("net", "power", "manage") only those.
func refs(d: Dictionary, role := "") -> Array:
	return game.kind(d).ports.filter(func(p: Dictionary) -> bool: return role == "" or p.get("role") == role).map(func(p: Dictionary) -> String: return ref_of(d, p))
func ports_of(d: Dictionary) -> Dictionary: ## port id -> port
	return game.remember("ports " + (d.id if d.get("spec") or d.has("parts") else d.kind), func() -> Dictionary:
		var out := {}
		for p: Dictionary in game.kind(d).ports: out[p.id] = p
		return out)
func port_name(ref: String) -> String:
	var p := port(ref)
	return "%s, %s" % [owner(ref).name, p.label] if p else "nothing"

func _plugs() -> Dictionary: ## "d3:psu1" -> cable
	return game.remember("plugs", func() -> Dictionary:
		var out := {}
		for c: Dictionary in game.cables():
			out[c.a] = c
			out[c.b] = c
		return out)
func cable_at(ref: String) -> Dictionary: return _plugs().get(ref, {})
func other(c: Dictionary, ref: String) -> String: return c.b if c.a == ref else c.a
func far_end(ref: String) -> String: ## the port at the other end of whatever is plugged in here, or ""
	var c := cable_at(ref)
	return other(c, ref) if c else ""
func cables_of(id: String) -> Array:
	var by: Dictionary = game.remember("cables by machine", func() -> Dictionary:
		var out := {}
		for c: Dictionary in game.cables():
			for ref: String in [c.a, c.b]: out.get_or_add(owner(ref).get("id", ""), []).append(c)
		return out)
	return by.get(id, [])

func in_rack(rack: String) -> Array: ## what sits in the rails, from the top; without the power strips
	var by: Dictionary = game.remember("by rack", func() -> Dictionary:
		var out := {}
		for d: Dictionary in game.devices(): if d.rack and not is_strip(d): out.get_or_add(d.rack, []).append(d)
		for r in out: out[r].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.slot < b.slot)
		return out)
	return by.get(rack, [])
func loose() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return d.rack == "" and not d.has("floor"))
func strip(rack: String, side: String) -> Dictionary:
	for d: Dictionary in game.devices(): if d.rack == rack and is_strip(d) and d.side == side: return d
	return {}

## How far below the first unit a rack's strips hang, in mm.
func strip_y(rack: String) -> float: return 60.0 if game.rack(rack).get("units", 24) >= 20 else 5.0

## Slot 0 is the top.
func fits(rack: String, slot: int, u: int, ignore := "") -> bool:
	var r := game.rack(rack)
	if not r or slot < 0 or slot + u > r.units: return false
	return in_rack(rack).all(func(d: Dictionary) -> bool: return d.id == ignore or d.slot + game.kind(d).u <= slot or d.slot >= slot + u)
func free_slot(rack: String, u: int) -> int:
	if game.rack(rack): for s in range(0, game.rack(rack).units - u + 1): if fits(rack, s, u): return s
	return -1

# ---------- putting things in without rules, for modes, the sandbox and tests ----------

func add(kind: String, where := {}) -> Dictionary:
	var d := { id = game.new_id("d"), kind = kind, name = "", rack = "", slot = 0, on = false, broken = false, paint = "", light = "", spec = {} }
	d.merge(where, true)
	if not d.name:
		var n := 1
		var taken := {}
		for o: Dictionary in game.devices(): taken[o.name] = true
		while taken.has("%s %d" % [game.catalog.kind(kind).name, n]): n += 1
		d.name = "%s %d" % [game.catalog.kind(kind).name, n]
	if game.catalog.kind(kind).build and not d.has("parts"): d.parts = game.bench.parts_for(game.catalog.kind(kind))
	game.state.devices[d.id] = d
	game.touch("device")
	return d

func join(a: String, b: String, more := {}) -> Dictionary:
	var c := { id = game.new_id("c"), type = Catalog.cable_for(port(a).type, port(b).type), a = a, b = b, tidy = false, paint = "", label = "", spec = {} }
	c.merge(more, true)
	game.state.cables[c.id] = c
	game.touch("cable")
	game.happened.emit("connected", { cable = c.id })
	return c

func remove(id: String) -> void:
	for c: Dictionary in cables_of(id).duplicate(): game.state.cables.erase(c.id)
	game.state.devices.erase(id)
	game.touch("device")

# ---------- what the player does ----------

func buy(kind: String) -> Dictionary:
	var k := game.catalog.kind(kind)
	if not game.catalog.has(kind) or not k.shop: return Game.no("That is not for sale.")
	var why := game.lock_reason(k.lock) if k.lock else ""
	if not why: why = game.money.cannot(k.price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(k.price, k.name)
	var d := add(kind)
	game.happened.emit("delivered", { device = d.id })
	return Game.yes({ device = d.id })

func sell(id: String) -> Dictionary:
	var d := game.device(id)
	if not d: return Game.no("That is already gone.")
	if game.kind(d).fixed: return Game.no("This belongs to the room and stays where it is.")
	if d.rack: return Game.no("Take it out of the rack first.")
	game.mark()
	game.money.refund(game.bench.machine_worth(d))
	remove(id)
	return Game.yes()

func mount(id: String, rack: String, slot := -1) -> Dictionary:
	var d := game.device(id)
	var u: int = game.kind(d).u
	if slot < 0: slot = free_slot(rack, u)
	if slot < 0: return Game.no("This rack has no free space that is tall enough.")
	if d.rack == rack and d.slot == slot: return Game.yes({ slot = slot })
	if not fits(rack, slot, u, id): return Game.no("Something is already there.")
	if d.rack and cables_of(id): return Game.no("Unplug its cables first.")
	game.mark()
	d.rack = rack
	d.slot = slot
	d.erase("at")
	game.touch("mount")
	game.happened.emit("mounted", { device = id })
	return Game.yes({ slot = slot })

func unmount(id: String, at := Vector2.INF) -> Dictionary:
	var d := game.device(id)
	if game.kind(d).fixed: return Game.no("This belongs to the room and stays where it is.")
	if not d.rack:
		if at.is_finite(): d.at = at
		return Game.yes()
	if cables_of(id): return Game.no("Unplug its cables first.")
	game.mark()
	d.rack = ""
	d.on = false
	if at.is_finite(): d.at = at
	game.touch("mount")
	game.happened.emit("unmounted", { device = id })
	return Game.yes()

## Why these two ports cannot be joined, or "".
func cannot_join(a: String, b: String) -> String:
	var p := port(a)
	var q := port(b)
	if not p or not q or a == b: return "Pick two ports."
	if not Catalog.cable_for(p.type, q.type): return "A %s and a %s do not fit the same cable." % [Catalog.PORT[p.type].name, Catalog.PORT[q.type].name]
	if owner(a).id == owner(b).id: return "That would connect the machine to itself."
	if cable_at(a) or cable_at(b): return "That port is already in use."
	return ""

## `choice` is what the player picked for the cable, see rules/parts/wiring.gd. Without it the usual one.
func connect_ports(a: String, b: String, choice := {}) -> Dictionary:
	var why := cannot_join(a, b)
	if why: return Game.no(why)
	var made := game.wiring.plan(a, b, choice)
	why = made.why if made.why else game.money.cannot(made.price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(made.price, made.name)
	return Game.yes({ cable = join(a, b, made.more).id })

func unplug(id: String) -> Dictionary:
	var c := game.cable(id)
	if not c: return Game.no("That cable is already gone.")
	game.mark()
	game.state.cables.erase(id)
	game.touch("cable")
	game.happened.emit("unplugged", { cable = id, a = c.a, b = c.b, type = c.type })
	return Game.yes()

func unplug_all(id: String) -> Dictionary:
	game.mark("unplug all")
	for c: Dictionary in cables_of(id).duplicate():
		game.state.cables.erase(c.id)
		game.touch("cable")
		game.happened.emit("unplugged", { cable = c.id, a = c.a, b = c.b, type = c.type })
	game.end_group()
	return Game.yes()

func tidy(rack: String, on: bool) -> Dictionary:
	game.mark()
	for c: Dictionary in game.cables(): if owner(c.a).rack == rack or owner(c.b).rack == rack: c.tidy = on
	game.touch("cable")
	return Game.yes()

func rename(id: String, name: String) -> void:
	var thing: Dictionary = game.device(id) if game.device(id) else game.rack(id)
	name = name.strip_edges().left(40)
	if not thing or not name or name == thing.name: return
	game.mark()
	thing.name = name
	if game.rack(id): for d: Dictionary in game.devices(): if d.rack == id and is_strip(d): d.name = "%s strip %s" % [name, d.side]
	game.touch("name")

# ---------- the port a careful technician would pick ----------

func best_port(ref: String) -> String:
	var d := owner(ref)
	var p := port(ref)
	if not d or not d.rack: return ""
	var k := game.kind(d)
	var here := game.devices().filter(func(x: Dictionary) -> bool: return x.rack != "" and x.id != d.id)
	var far := func(x: Dictionary) -> int: return absi(x.slot - d.slot) if x.rack == d.rack else 1000
	here.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return far.call(a) < far.call(b))
	var open := func(x: Dictionary) -> Array:
		return game.kind(x).ports.filter(func(q: Dictionary) -> bool: return Catalog.cable_for(p.type, q.type) != "" and not cable_at(ref_of(x, q)))
	if p.type == "c14": # the other supply goes on the other feed, in the outlet nearest its height
		var used := game.power.inlets(d).filter(func(i: Dictionary) -> bool: return i.from != "").map(func(i: Dictionary) -> String: return owner(i.from).get("side", ""))
		var want := "B" if "A" in used else "A" if "B" in used else "B" if p.id == "psu2" else "A"
		for side in [want, "A", "B"]:
			var s := strip(d.rack, side)
			if not s: continue
			var free: Array = open.call(s)
			var y: float = d.slot * Catalog.U - strip_y(d.rack)
			free.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a.y - y) < absf(b.y - y))
			if free: return ref_of(s, free[0])
		return ""
	var good: Array
	if p.type == "c13": good = here.filter(func(x: Dictionary) -> bool: return game.power.inlets(x).size() > 0)
	elif k.passes == "network" and p.type == "rj45": good = here.filter(func(x: Dictionary) -> bool: return game.kind(x).passes == "")
	else: good = here.filter(func(x: Dictionary) -> bool: return game.kind(x).source != "") + here.filter(func(x: Dictionary) -> bool: return game.kind(x).passes != "")
	for x: Dictionary in good:
		if p.type != "rj45" and cables_of(d.id).any(func(c: Dictionary) -> bool: return owner(c.a).id == x.id or owner(c.b).id == x.id): continue
		var free: Array = open.call(x)
		if free: return ref_of(x, free[0])
	return ""

## Ports this machine still needs a cable in: every power inlet and one way onto the network.
func wants(d: Dictionary) -> Array:
	var out := game.power.inlets(d).filter(func(i: Dictionary) -> bool: return i.from == "").map(func(i: Dictionary) -> String: return i.ref)
	var k := game.kind(d)
	var net: Array = k.ports.filter(func(p: Dictionary) -> bool: return p.type == "sfp" if k.passes else p.get("role") == "net" or p.id.begins_with("eth"))
	if net and not net.any(func(p: Dictionary) -> bool: return not cable_at(ref_of(d, p)).is_empty()): out.append(ref_of(d, net[0]))
	return out

## Hang everything one machine needs. One undo takes it all back.
func cable_up(id: String) -> Dictionary:
	var n := 0
	var why := "Everything is already connected."
	game.mark("cable up")
	for ref: String in wants(game.device(id)):
		var to := best_port(ref)
		if not to:
			var type: String = port(ref).type
			why = "No power outlet is free in this rack." if type == "c14" else "No carrier line is free." if type == "sfp" else "Add a switch first, there is no free network port."
			continue
		var made := game.wiring.plan(ref, to)
		if not made.ok: why = made.why; continue
		var poor := game.money.cannot(made.price)
		if poor: why = poor; break
		game.money.pay(made.price, "Cables")
		join(ref, to, made.more)
		n += 1
	game.end_group()
	if n == 0: game.unmark()
	return Game.yes({ count = n }) if n else Game.no(why)

# ---------- opening a save: things that point nowhere are left out ----------

func checked(s: Dictionary) -> Dictionary:
	var kinds := func(id: Variant) -> bool: return id is String and (game.catalog._own.has(id) or s.kinds.has(id))
	var built := func(d: Dictionary) -> Dictionary: return game.built(d, s.kinds[d.kind] if s.kinds.has(d.kind) else game.catalog._own[d.kind])
	game.bench.clean(s)
	for id in s.racks.keys():
		var r: Variant = s.racks[id]
		if not (id is String and r is Dictionary): s.racks.erase(id); continue
		s.racks[id] = Game.fill(r, { id = id, name = "Rack", room = "", x = 0.0, y = 0.0, facing = "down", units = 24, paint = "" })
		if s.racks[id].units < 1 or s.racks[id].units > 60: s.racks[id].units = 24
	for id in s.devices.keys():
		var d: Variant = s.devices[id]
		if not (id is String and d is Dictionary and kinds.call(d.get("kind"))): s.devices.erase(id); continue
		s.devices[id] = Game.fill(d, { id = id, kind = "", name = "Machine", rack = "", slot = 0, on = false, broken = false, paint = "", light = "", spec = {} })
		d = s.devices[id]
		d.id = id
		if d.spec and not game.catalog.good(built.call(d)): d.spec = {}
		if built.call(d).sort == "strip" and (not d.get("side") is String or not s.racks.has(d.rack)): s.devices.erase(id)
		elif d.rack and not s.racks.has(d.rack): d.rack = ""
	var taken := {}
	for d: Dictionary in s.devices.values(): # two machines in one place: the second goes on the trolley
		if not d.rack or built.call(d).sort == "strip": continue
		var u: int = built.call(d).u
		var spots := range(d.slot, d.slot + u).map(func(i: int) -> String: return "%s %d" % [d.rack, i])
		if d.slot < 0 or d.slot + u > s.racks[d.rack].units or spots.any(func(k: String) -> bool: return taken.has(k)): d.rack = ""; d.slot = 0; d.on = false
		else: for k in spots: taken[k] = true
	var homes := BenchPart._homes(s.devices)
	var used := {}
	for id in s.cables.keys():
		var c: Variant = s.cables[id]
		var ends := []
		if c is Dictionary: for ref in [c.get("a"), c.get("b")]:
			if ref is String and not used.has(ref):
				var first: String = ref.get_slice(":", 0)
				var d: Dictionary = s.devices.get(homes[first][0] if homes.has(first) else first, {})
				if d: for p: Dictionary in built.call(d).ports: if ref_of(d, p) == ref: ends.append(p.type)
		if not (id is String and ends.size() == 2 and c.a != c.b and Catalog.cable_for(ends[0], ends[1]) != ""): s.cables.erase(id); continue
		s.cables[id] = Game.fill(c, { id = id, type = "", a = "", b = "", tidy = false, paint = "", label = "", spec = {} })
		s.cables[id].type = Catalog.cable_for(ends[0], ends[1])
		used[c.a] = true
		used[c.b] = true
	return s
