class_name NetworkPart extends Part
## What can reach the internet. A simple version: the networking thread replaces the inside of this file,
## and keeps these questions with the same names and answers.

func order() -> int: return 20

## Every machine the carrier's signal gets to, id -> the way there as a list of ids.
func reach() -> Dictionary:
	return game.remember("reach", func() -> Dictionary:
		var way := {} # machine -> ids on the way there
		var seen := {} # ports the signal came in at
		var todo: Array = [] # [port it leaves from]
		for d: Dictionary in game.devices(): if game.kind(d).source == "network" and d.rack:
			way[d.id] = []
			for p: Dictionary in game.kind(d).ports: todo.append("%s:%s" % [d.id, p.id])
		while todo:
			var out: String = todo.pop_front()
			var c := game.gear.cable_at(out)
			if not c or c.type == "power" or dark(c): continue
			var into := game.gear.other(c, out)
			if seen.has(into): continue
			seen[into] = true
			var d := game.gear.owner(into)
			if not way.has(d.id): way[d.id] = way[out.get_slice(":", 0)] + [out.get_slice(":", 0)]
			for next: String in exits(d, into.get_slice(":", 1)): todo.append("%s:%s" % [d.id, next])
		return way)

## The ports where traffic that comes in at `port` leaves again.
func exits(d: Dictionary, port: String) -> Array:
	var k := game.kind(d)
	if not k.passes or not game.power.running(d): return []
	if k.passes == "pairs": return [game.gear.ports_of(d)[port].pair] if game.gear.ports_of(d)[port].get("pair") else []
	return k.ports.filter(func(p: Dictionary) -> bool: return p.type != "c14" and p.id != port and p.id != "mgmt").map(func(p: Dictionary) -> String: return p.id)

## Can customers use this machine now?
func online(d: Dictionary) -> bool: return game.power.running(d) and reach().has(d.id)

## The switches between this machine and the carrier.
func switches_of(d: Dictionary) -> Array: return reach().get(d.id, []).filter(func(id: String) -> bool: return game.kind(game.device(id)).passes != "")

## Why no signal gets through this cable, or "".
func dark(_cable: Dictionary) -> String: return ""

## What this machine needs next, in one short sentence, or "".
func needs(d: Dictionary) -> String:
	var k := game.kind(d)
	if not d.rack: return "Put it in a rack"
	var inl := game.power.inlets(d)
	if not inl: return ""
	match game.power.condition(d):
		"broken": return "Needs a repair"
		"dark": return "Its power strip is off" if inl.any(func(i: Dictionary) -> bool: return i.from != "") else "Needs a power cord"
		"starting": return "Starting up"
		"off":
			if not inl.any(func(i: Dictionary) -> bool: return i.from != ""): return "Needs a power cord"
			return "Ready to switch on" if game.power.powered(d) else "Its power strip is off"
	if not online(d): return "Needs a fibre to the carrier panel" if k.passes else "Needs a network cable to a switch that is online"
	if inl.size() > 1 and not game.power.on_both_feeds(d): return "Works, but one feed failing would stop it"
	return ""
