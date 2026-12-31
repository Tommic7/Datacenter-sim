class_name FirewallPart extends Part
## The firewalls themselves: what each one knows, and how they wear. A cable goes in at IN and the checked signal comes
## out at OUT. They have no address and no settings. What is behind them is worked out in network.gd: exposure(), guarded().
## A better box stops more, checks faster and survives more. Nothing breaks by chance: only warm air wears them.

func rules() -> Dictionary:
	return {
		firewall_warm = 27.0, ## degrees above which a firewall wears
		firewall_life = 1000.0, ## hours a Basic one lasts at 10 degrees above that
		firewall_updates = "self", ## "self": the software keeps itself fresh. "hand": it gets old, see OLD
	}

## After how many days without new software a firewall no longer knows a trick. Hackers think of new ones all the time.
const OLD := { clever = 90.0, flood = 180.0, breakin = 365.0 }
## What strangers try all day long, everywhere on the internet. Harmless as long as something stops it. [port, what they want]
const KNOCKS := [[22, "remote control of a server"], [23, "an old kind of remote control"], [80, "a page that only broken websites have"], [443, "the way into a website’s back office"], [445, "shared folders"],
	[3389, "somebody’s Windows desktop"], [25, "a server that sends their junk mail"], [1433, "a database without a password"], [5060, "free phone calls"], [8080, "a camera that nobody ever set up"]]
const KEEP := 60 ## lines of the list that are kept for each box

func fresh() -> Dictionary:
	return {
		wear = {}, half = {}, ## machine -> 0 to 1, and boxes that run on their last half
		soft = {}, ## machine -> the hour it got its newest software. Missing: the hour the game began
		auto = {}, ## machine -> true: puts new software in by itself
		own = {}, ## machine -> { on, list: [{ who, way, let }] }: the player's own rules, the first that fits counts
		log = {}, ## machine -> [{ at, port, from, text }], the newest last
		count = {}, ## machine -> how many it stopped in all
	}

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
		"firewall-quad" = make.call("Holdfast Quad", "From another maker. Checks four lines for the price of two, but knows only break-ins and wears faster.",
			{ price = 1500, idle = 45.0, max = 70.0, kg = 6.0, cords = 1, lines = 4, checks = 2.0, stops = ["breakin"], wears = 1.5, tier = 1, maker = "Holdfast" }),
		"firewall-solo" = make.call("Nightwatch Solo", "From another maker. One line, and it stops floods too. One power cord. Its software lasts twice as long.",
			{ price = 1700, idle = 30.0, max = 45.0, kg = 3.0, cords = 1, lines = 1, checks = 10.0, stops = ["breakin", "flood"], wears = 0.5, tier = 2, fresh_for = 2.0, maker = "Nightwatch", lock = "kind:firewall-2" }),
	}

func loaded() -> void:
	for k in data.wear.keys(): if not (k is String and data.wear[k] is float and data.wear[k] >= 0.0 and data.wear[k] <= 1.0): data.wear.erase(k)
	for part: String in ["soft", "count"]: for k in data[part].keys(): if not (k is String and (data[part][k] is float or data[part][k] is int)): data[part].erase(k)
	for k in data.log.keys():
		if not (k is String and data.log[k] is Array): data.log.erase(k); continue
		data.log[k] = data.log[k].filter(func(l: Variant) -> bool: return l is Dictionary and l.get("at") is float and l.get("port") is int and l.get("from") is String and l.get("text") is String).slice(-KEEP)
	for k in data.own.keys():
		var o: Variant = data.own[k]
		if not (k is String and o is Dictionary and o.get("on") is bool and o.get("list") is Array): data.own.erase(k); continue
		o.list = o.list.filter(func(r: Variant) -> bool: return r is Dictionary and r.get("who") is String and r.get("way") in ["in", "out"] and r.get("let") is bool)
func undone(was: Dictionary) -> void: # wear, new software and visits are not undone
	for k: String in ["wear", "half", "soft", "log", "count"]: data[k] = was[k]

## The cheapest box in the shop that stops this attack, or {}.
func cheapest(attack: String) -> Dictionary:
	var list := game.catalog.for_sale().filter(func(k: Dictionary) -> bool: return k.passes == "pairs" and attack in k.get("stops", []))
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.price < b.price)
	return list[0] if list else {}

func wear(id: String) -> float: return data.wear.get(id, 0.0)
func on_last_half(id: String) -> bool: return data.half.has(id)

# ---------- its software ----------

## Days since it got new software, as long as that matters.
func age(d: Dictionary) -> float: return 0.0 if game.rules.firewall_updates != "hand" else maxf(0.0, (game.state.hours - data.soft.get(d.id, 0.0)) / 24.0)
func _limit(d: Dictionary, attack: String) -> float: return OLD[attack] * game.kind(d).get("fresh_for", 1.0)
## The attacks this box stops today: what its kind can do, less what its software is too old for.
func knows(d: Dictionary) -> Array: return game.kind(d).get("stops", []).filter(func(a: String) -> bool: return age(d) < _limit(d, a))
func missed(d: Dictionary) -> Array: return game.kind(d).get("stops", []).filter(func(a: String) -> bool: return age(d) >= _limit(d, a))
## Days until it forgets the next trick, or INF.
func days_left(d: Dictionary) -> float:
	var left := INF
	for a: String in knows(d): left = minf(left, _limit(d, a) - age(d))
	return left if game.rules.firewall_updates == "hand" else INF
## New software. The box starts again, and what goes through it waits, unless it has a second half.
func update(id: String) -> Dictionary:
	var d := game.device(id)
	if not d or not game.network.is_wall(d): return Game.no("That is not a firewall.")
	if not game.power.running(d): return Game.no("Switch it on first.")
	if age(d) < 1.0: return Game.no("It has the newest software.")
	data.soft[id] = game.state.hours
	if (game.kind(d).get("halves", 1) < 2 or on_last_half(id)) and game.rules.start_seconds > 0: game.power.data.starting[id] = game.rules.start_seconds
	game.touch("power")
	return Game.yes()
func set_auto(id: String, on: bool) -> void:
	if on: data.auto[id] = true
	else: data.auto.erase(id)

# ---------- the player's own rules ----------

func own(id: String) -> Dictionary: return data.own.get(id, { on = false, list = [] })
func _own(id: String) -> Dictionary: return data.own.get_or_add(id, { on = false, list = [] })
func set_own(id: String, on: bool) -> Dictionary:
	if not game.network.is_wall(game.device(id)): return Game.no("That is not a firewall.")
	game.mark()
	_own(id).on = on
	game.touch("network")
	return Game.yes()
## who: a machine, "net:30" for a whole network, or "" for everybody. way: "in" for visitors to it, "out" for what it
## sends first. let: may it pass? Answers always come back, so a machine that lets nobody in can still fetch things.
func add_rule(id: String, who: String, way: String, let: bool) -> Dictionary:
	if not game.network.is_wall(game.device(id)): return Game.no("That is not a firewall.")
	if way not in ["in", "out"]: return Game.no("A rule is about visitors or about what goes out.")
	if who and not who.begins_with("net:") and not game.device(who): return Game.no("That machine is no longer there.")
	var o := own(id)
	if o.list.any(func(r: Dictionary) -> bool: return r.who == who and r.way == way and r.let == let): return Game.no("That rule is already in the list.")
	if o.list.size() >= 20: return Game.no("Twenty rules are the most this box can hold.")
	game.mark()
	o = _own(id)
	o.list = o.list.filter(func(r: Dictionary) -> bool: return r.who != who or r.way != way) # the opposite rule makes way
	var at: int = o.list.size()
	while at > 0 and _wide(o.list[at - 1].who) > _wide(who): at -= 1 # one machine counts before a network, and that before everybody
	o.list.insert(at, { who = who, way = way, let = let })
	o.on = true
	game.touch("network")
	return Game.yes()
static func _wide(who: String) -> int: return 2 if who == "" else 1 if who.begins_with("net:") else 0
func drop_rule(id: String, i: int) -> Dictionary:
	if i < 0 or i >= own(id).list.size(): return Game.no("That rule is already gone.")
	game.mark()
	data.own[id].list.remove_at(i)
	game.touch("network")
	return Game.yes()
## The rules that count now.
func rules_of(id: String) -> Array: return own(id).list if own(id).on else []
func say(r: Dictionary) -> String:
	var who: String = "everybody" if r.who == "" else _name(r.who)
	if r.way == "in": return "Visitors may reach %s" % who if r.let else "No visitors for %s" % who
	return "%s may go outside" % Net.cap(who) if r.let else "%s may not go outside" % Net.cap(who)
func _name(who: String) -> String:
	if who.begins_with("net:"): return "the network %s" % game.network.network(who.substr(4).to_int()).get("name", "that is gone")
	return game.device(who).get("name", "a machine that is gone")

# ---------- what it stopped ----------

func stopped(id: String) -> Array: return data.log.get(id, [])
func note(id: String, port: int, from: String, text: String) -> void:
	var l: Array = data.log.get_or_add(id, [])
	l.append({ at = game.state.hours, port = port, from = from, text = text })
	if l.size() > KEEP: l.pop_front()
	data.count[id] = data.count.get(id, 0) + 1
## Did it stop something a moment ago? For its light.
func just_now(id: String) -> bool: return not stopped(id).is_empty() and game.state.hours - stopped(id)[-1].at < 1.5 * game.rules.hours_per_second
## In short: { count, wanted: [[what they were after, how often]], from: how many addresses } of the last `days`.
func report(id: String, days := 7.0) -> Dictionary:
	var tally := {}
	var from := {}
	var n := 0
	for l: Dictionary in stopped(id):
		if game.state.hours - l.at > days * 24: continue
		n += 1
		from[l.from] = true
		tally[l.text] = tally.get(l.text, 0) + 1
	var wanted := tally.keys().map(func(t: String) -> Array: return [t, tally[t]])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return { count = n, wanted = wanted, from = from.size() }
## Addresses from the blocks that are set aside for examples, so they are never anybody's.
static func stranger(n: float) -> String: return "%s.%d" % [["192.0.2", "198.51.100", "203.0.113"][int(_dice(n) * 3)], 1 + int(_dice(n + 0.5) * 254)]
static func _dice(n: float) -> float: return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)
## A real attack that this line's firewalls held back.
func held(attack: String, line: String) -> void:
	for d: Dictionary in game.devices():
		if game.gear.is_strip(d) or not game.network.is_wall(d) or attack not in knows(d) or not game.power.running(d): continue
		for p: Array in game.network.pairs(d):
			if game.gear.far_end(p[0]) and game.gear.owner(game.gear.far_end(p[0])).id == line:
				note(d.id, 0, stranger(game.state.hours), { breakin = "a real break-in", flood = "a flood of rubbish", clever = "a trick hidden in a normal message" }[attack])
				return

func _knock(hours: float) -> void:
	var now: float = game.state.hours
	for d: Dictionary in game.network.racked(game.network.is_wall):
		var seed := float(String(d.id).hash() % 997)
		var every := 2.0 + _dice(seed) * 3.0 # hours between two knocks on the same box
		if floorf(now / every) == floorf((now - hours) / every) or not game.network.online(d): continue
		var k: Array = KNOCKS[int(pow(_dice(floorf(now / every) + seed), 1.6) * KNOCKS.size())]
		note(d.id, k[0], stranger(floorf(floorf(now / every) / 3.0) + seed), k[1]) # the same stranger tries a few doors in a row

func alerts() -> Array:
	var out := []
	for d: Dictionary in game.devices():
		if game.gear.is_strip(d) or not game.network.is_wall(d) or not game.power.running(d) or days_left(d) > 14.0 and not missed(d): continue
		out.append({ id = "old " + d.id, level = 3, target = d.id, title = "%s needs new software" % d.name, fix = "Update it. That takes a moment and costs nothing." })
	return out

func tick(hours: float, _seconds: float) -> void:
	_knock(hours)
	for d: Dictionary in game.devices() if game.rules.firewall_updates == "hand" else []:
		if game.gear.is_strip(d) or not game.network.is_wall(d): continue
		if not data.soft.has(d.id): data.soft[d.id] = game.state.hours # it comes out of its box with the newest
		if data.auto.has(d.id) and age(d) >= 30.0: update(d.id)
		for a: String in game.kind(d).get("stops", []): if age(d) >= _limit(d, a) and age(d) - hours / 24.0 < _limit(d, a): game.touch("network")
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
	for part: String in ["soft", "auto", "own", "log", "count"]: for id: String in data[part].keys(): if not game.device(id): data[part].erase(id)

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
