class_name FirewallPart extends Part
## The firewalls themselves: what each one knows, and how they wear. A cable goes in at IN and the checked signal comes
## out at OUT. They have no address and no settings. What is behind them is worked out in network.gd: exposure(), guarded().
## A better box stops more, checks faster and survives more. Nothing breaks by chance: only warm air wears them.

func rules() -> Dictionary:
	return {
		firewall_warm = 27.0, ## degrees above which a firewall wears
		firewall_life = 1000.0, ## hours a Basic one lasts at 10 degrees above that
	}

func fresh() -> Dictionary: return { wear = {}, half = {} } ## machine -> 0 to 1, and boxes that run on their last half

func kinds() -> Dictionary:
	var make := func(name: String, about: String, more: Dictionary) -> Dictionary:
		var out := { name = name, about = about, sort = "network", passes = "pairs", ports = [], pairs = [] }
		out.merge(more, true)
		for i: int in more.cords: out.ports.append({ id = "psu%d" % (i + 1), type = "c14", x = 34.0 + i * 78, y = 12.0, label = "power supply %d" % (i + 1) if more.cords > 1 else "power inlet" })
		for i: int in more.lines:
			for side: Array in [["in", 0.0, "IN"], ["out", 22.0, "OUT"]]: out.ports.append({ id = "%s%d" % [side[0], i + 1], type = "sfp", x = 220.0 + i * 58 + side[1], y = 17.0, label = "%s %d" % [side[2], i + 1] })
			out.pairs.append(["in%d" % (i + 1), "out%d" % (i + 1)])
		return out
	return {
		"firewall-1" = make.call("Basic firewall", "Checks one line from the street. Stops break-ins. One power cord.",
			{ price = 700, idle = 15.0, max = 25.0, kg = 2.5, cords = 1, lines = 1, checks = 1.0, stops = ["breakin"], wears = 1.0, tier = 1 }),
		"firewall-2" = make.call("Better firewall", "Checks two lines, ten times as fast. Stops break-ins and floods. Two power cords, so one feed may fail.",
			{ price = 2600, idle = 60.0, max = 90.0, kg = 5.0, cords = 2, lines = 2, checks = 10.0, stops = ["breakin", "flood"], wears = 0.5, tier = 2, lock = "kind:firewall-2" }),
		"firewall-3" = make.call("Best firewall", "Checks four lines and knows every trick. Two halves inside: when one stops, the other goes on.",
			{ price = 9000, idle = 160.0, max = 260.0, kg = 14.0, u = 2, cords = 2, lines = 4, checks = 100.0, stops = ["breakin", "flood", "clever"], wears = 0.25, halves = 2, tier = 3, lock = "kind:firewall-3" }),
	}

func loaded() -> void:
	for k in data.wear.keys(): if not (k is String and data.wear[k] is float and data.wear[k] >= 0.0 and data.wear[k] <= 1.0): data.wear.erase(k)
func undone(was: Dictionary) -> void: # wear is not undone
	data.wear = was.wear
	data.half = was.half

## The cheapest box in the shop that stops this attack, or {}.
func cheapest(attack: String) -> Dictionary:
	var list := game.catalog.for_sale().filter(func(k: Dictionary) -> bool: return k.passes == "pairs" and attack in k.get("stops", []))
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.price < b.price)
	return list[0] if list else {}

func wear(id: String) -> float: return data.wear.get(id, 0.0)
func on_last_half(id: String) -> bool: return data.half.has(id)

func tick(hours: float, _seconds: float) -> void:
	for d: Dictionary in game.devices():
		if game.gear.is_strip(d) or not game.network.is_wall(d) or not d.rack or not game.power.running(d): continue
		var over := game.air.inlet(d) - float(game.rules.firewall_warm)
		if over <= 0.0: continue
		var was := wear(d.id)
		data.wear[d.id] = minf(1.0, was + over / 10.0 * hours / game.rules.firewall_life * game.kind(d).get("wears", 1.0))
		if was < 0.7 and data.wear[d.id] >= 0.7: game.happened.emit("firewall_worn", { device = d.id })
		if data.wear[d.id] < 1.0: continue
		if game.kind(d).get("halves", 1) > 1 and not data.half.has(d.id):
			data.half[d.id] = true
			data.wear[d.id] = 0.0
			game.happened.emit("firewall_half", { device = d.id })
		else:
			d.broken = true
			game.touch("broken")
			game.happened.emit("firewall_dead", { device = d.id })
	for id: String in data.wear.keys(): if not game.device(id): data.wear.erase(id); data.half.erase(id)

## Put new insides in: as good as new, for a part of its price.
func service_price(id: String) -> int: return roundi(game.kind(game.device(id)).price * 0.15) if game.device(id) else 0
func service(id: String) -> Dictionary:
	var d := game.device(id)
	if not d or not game.network.is_wall(d): return Game.no("That is not a firewall.")
	if not d.broken and not data.half.has(id) and wear(id) < 0.05: return Game.no("It is as good as new.")
	var why := game.money.cannot(service_price(id))
	if why: return Game.no(why)
	game.mark()
	game.money.pay(service_price(id), "Firewall parts")
	data.wear.erase(id)
	data.half.erase(id)
	d.broken = false
	game.touch("broken")
	return Game.yes()
