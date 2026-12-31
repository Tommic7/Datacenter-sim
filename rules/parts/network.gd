class_name NetworkPart extends Part
## What can reach the internet. A simple version: the networking thread replaces the inside of this file,
## and keeps these questions with the same names and answers.

func order() -> int: return 20
func fresh() -> Dictionary: return { online = {}, been = {} } ## who is online, and who ever was

var _seen := -1

## Tells everyone when a machine goes on or off line: "online" { device, first } and "offline" { device }.
func tick(_hours: float, _seconds: float) -> void:
	if game.revision == _seen: return
	_seen = game.revision
	var now := {}
	for d: Dictionary in game.devices(): if not game.gear.is_strip(d) and online(d): now[d.id] = true
	var was: Dictionary = data.online
	data.online = now
	for id: String in was: if not now.has(id): game.happened.emit("offline", { device = id })
	for id: String in now:
		if was.has(id): continue
		var first: bool = not data.been.has(id)
		data.been[id] = true
		game.happened.emit("online", { device = id, first = first })

## Every machine the carrier's signal gets to, id -> the way there as a list of ids.
func reach() -> Dictionary:
	return game.remember("reach", func() -> Dictionary:
		var way := {} # machine -> ids on the way there
		var seen := {} # ports the signal came in at
		var todo: Array = [] # [port it leaves from]
		for d: Dictionary in game.devices(): if game.kind(d).source == "network" and d.rack:
			way[d.id] = []
			for p: Dictionary in game.kind(d).ports: todo.append(game.gear.ref_of(d, p))
		while todo:
			var out: String = todo.pop_front()
			var c := game.gear.cable_at(out)
			if not c or c.type == "power" or dark(c): continue
			var into := game.gear.other(c, out)
			if seen.has(into): continue
			seen[into] = true
			var d := game.gear.owner(into)
			var from: String = game.gear.owner(out).id
			if not way.has(d.id): way[d.id] = way[from] + [from]
			for next: String in exits(d, game.gear.port(into).id): todo.append(next)
		return way)

## The ports, as refs, where traffic that comes in at `port` (the port's id) leaves again.
func exits(d: Dictionary, port: String) -> Array:
	var k := game.kind(d)
	if not k.passes or not game.power.running(d): return []
	if k.passes == "pairs":
		for p: Array in k.pairs: if port in p: return [game.gear.ref_of(d, game.gear.ports_of(d)[p[1] if p[0] == port else p[0]])]
		return []
	return k.ports.filter(func(p: Dictionary) -> bool: return p.type != "c14" and p.id != port and p.id != "mgmt").map(func(p: Dictionary) -> String: return game.gear.ref_of(d, p))

## Can customers use this machine now?
func online(d: Dictionary) -> bool: return game.power.running(d) and reach().has(d.id)

## The switches between this machine and the carrier.
func switches_of(d: Dictionary) -> Array: return reach().get(d.id, []).filter(func(id: String) -> bool: return game.kind(game.device(id)).passes != "")

## Why no signal gets through this cable, or "".
func dark(cable: Dictionary) -> String: return "Its wires are in the wrong order." if game.wiring.wire_speed(cable) == 0.0 else ""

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
