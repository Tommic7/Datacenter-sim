class_name Bot extends RefCounted
## Plays the game by itself, to see whether the rules make choosing matter. It spends about as long on each action as
## a person would (HANDS), but it never hesitates or forgets. Ways to play:
## yes: signs everybody. first: signs whoever can be served. pick: waits for the best pay for the space they take.

const HANDS := { install = 25.0, sign = 10.0, prove = 5.0 } ## seconds. GUESS

var g: Game
var _owe := 0.0 # seconds the last action still takes
var way: String
var notes: Array[String] = [] ## what happened, with the minute
var counts := { signed = 0, lost = 0, declined = 0, moments = 0, longest = 0.0 }
var _last := 0.0 # hour of the last thing worth doing
var _moved := {}

func _init(game: Game, how: String) -> void:
	g = game
	way = how
	g.happened.connect(_on)
	for d: Dictionary in g.gear.loose(): _install(d.id)

func _on(what: String, info: Dictionary) -> void:
	match what:
		"signed": counts.signed += 1; moment("signs %s, %s now" % [info.client, MoneyPart.euro(info.now)])
		"live": moment("live: %s %d" % [info.client, info.n + 1])
		"customer_left": counts.lost += 1; moment("LEFT: %s (%s)" % [info.name, info.why])
		"too_late": counts.lost += 1; moment("too late for %s" % info.name)
		"test_over": moment("%s %s. %s" % ["PROVED" if info.passed else "failed", info.test, info.why])
		"learned": moment("learns %s" % info.item)
		"hackers_warn", "hackers_in": moment("HACKERS %s %s" % [info.text, info.fix])
		"moved_in": moment("MOVES to %s" % info.sort)
		"delivered": moment("buys %s" % g.device(info.device).kind)

func moment(text: String) -> void:
	var minutes: float = g.state.hours / 60.0
	counts.moments += 1
	counts.longest = maxf(counts.longest, minutes - _last)
	_last = minutes
	notes.append("%5.1f  %s" % [minutes, text])

func people() -> CustomersPart: return g.part("customers")
func record() -> RecordPart: return g.part("record")
func cash() -> float: return g.money.data.cash
func bad() -> bool: return cash() < 0

## Rack units still free, everywhere.
func space(u := 1) -> int:
	var n := 0
	for r: Dictionary in g.racks():
		var free := 0
		for s: int in r.units:
			if g.gear.fits(r.id, s, 1): free += 1
		n += free if g.gear.free_slot(r.id, u) >= 0 else 0
	return n

func _install(id: String) -> bool:
	var u: int = g.kind(g.device(id)).u
	var racks := g.racks()
	racks.reverse() # newest place first
	for r: Dictionary in racks:
		if g.gear.free_slot(r.id, u) < 0 or not power_for(r.id, g.kind(g.device(id)).max): continue
		if not g.gear.mount(id, r.id).ok: continue
		if not g.gear.cable_up(id).ok and g.network.is_wall(g.device(id)): g.gear.unmount(id); continue
		_second_switch(id)
		g.power.switch_on(id, true)
		_owe += HANDS.install
		return true
	return false

func switches(room := "") -> Array:
	return g.devices().filter(func(d: Dictionary) -> bool: return g.kind(d).passes == "network" and d.rack and (not room or g.rack(d.rack).room == room))

func _second_switch(id: String) -> void: # a second way out, and switches on both feeds
	var d := g.device(id)
	var mine := switches(g.rack(d.rack).room)
	if g.kind(d).passes:
		if mine.size() > 1 and g.gear.strip(d.rack, "B"):
			var c := g.gear.cable_at(id + ":psu1")
			var side: String = "B" if mine.find(d) % 2 else "A"
			if c and g.gear.owner(g.gear.other(c, id + ":psu1")).side != side:
				g.gear.unplug(c.id)
				for i in range(1, 11): if g.gear.connect_ports(id + ":psu1", "%s:o%d" % [g.gear.strip(d.rack, side).id, i]).ok: break
		for s: Dictionary in g.devices(): if g.kind(s).gives and s.rack and g.rack(s.rack).room == g.rack(d.rack).room: _second_switch(s.id)
		return
	var ports := g.gear.refs(d, "net")
	if mine.size() < 2 or ports.size() < 2 or g.gear.cable_at(ports[1]): return
	var first := g.gear.far_end(ports[0])
	for s: Dictionary in mine:
		if first and g.gear.owner(first).id == s.id: continue
		for ref: String in g.gear.refs(s, "net"): if g.gear.connect_ports(ports[1], ref).ok: return

## Could this rack carry these watts more, with everything at full load on one strip? A careful builder keeps to that.
func power_for(rack: String, more: float) -> bool:
	var sum := more
	for d: Dictionary in g.gear.in_rack(rack): sum += g.kind(d).max
	return sum <= g.room.room_of(rack).amps * PowerPart.VOLTS or way == "yes"

func room_for(kind: String) -> bool:
	var k := g.catalog.kind(kind)
	return g.racks().any(func(r: Dictionary) -> bool: return g.gear.free_slot(r.id, k.u) >= 0 and power_for(r.id, k.max) and outlet(r.id))

func outlet(rack: String) -> bool:
	return g.devices().any(func(d: Dictionary) -> bool: return d.rack == rack and g.gear.is_strip(d) and g.gear.refs(d).any(func(r: String) -> bool: return not g.gear.cable_at(r)))

func _more_racks(kind: String) -> void:
	var last: Dictionary = g.room.rooms()[-1]
	var at := g.room.free_spot(last.id)
	if last.sort != "closet" and at.x >= 0 and cash() > 1350 + g.catalog.kind(kind).price: g.room.buy_rack(at, "down", RoomPart.PLACES[last.sort].units, last.id)

func buy(kind: String) -> bool:
	if g.lock_reason(g.catalog.kind(kind).lock) if g.catalog.kind(kind).lock else "": return false
	if not room_for(kind): _more_racks(kind)
	if not room_for(kind): return false
	for d: Dictionary in g.gear.loose(): if d.kind == kind: return _install(d.id)
	if cash() < g.catalog.kind(kind).price + 60: return false
	var got := g.gear.buy(kind)
	return got.ok and _install(got.device)

func cores_kind() -> String: return "compute16" if g.unlocked("part:cpu-16") and cash() > 6000 else "compute"

## What it would take to make this fit, as a list of machines, or null when it cannot be done here.
func answer(why: String) -> String:
	if why.contains("terabytes") or why.contains("No storage"): return "storage"
	if why.contains("cores") or why.contains("No compute") or why.contains("Every server") or why.begins_with("If "): return cores_kind()
	if why.contains("firewall"): return "firewall-1"
	if why.contains("two switches") or why.contains("feed fails"): return "switch" if switches().size() < 2 * g.room.rooms().size() else ""
	return ""

func turn() -> void:
	for s: String in g.power.data.tripped.keys():
		if g.power.data.surge.has(s): g.power.one_by_one(g.device(s).rack, true) # what the game tells you to do
		g.power.reset(s)
	for d: Dictionary in g.devices(): if not d.on and d.rack and not g.gear.is_strip(d) and g.power.powered(d): g.power.switch_on(d.id, true)
	if record().running(): return
	_sign()
	_build()
	_learn()
	_prove()
	_guard()
	_move()

func _open_jobs() -> Array: return people().deals().filter(func(d: Dictionary) -> bool: return not d.live or d.next)

func _build() -> void:
	for d: Dictionary in _open_jobs():
		var why := people().why_not(people().job_of(d, not d.next.is_empty()))
		if why and not g.devices().any(func(x: Dictionary) -> bool: return g.power.condition(x) == "starting"):
			var what := answer(why)
			if what: buy(what)

## Could this be served, buying at most what there is money and space for?
func possible(o: Dictionary) -> bool:
	var why := people().offer_fits(o)
	if not why: return true
	if _open_jobs(): return false
	var t := people().terms(o)
	var c := people()
	var free_cores := 0.0
	var free_disks := 0
	for d: Dictionary in c.online_servers():
		free_cores += c.gives(d, "cores") * (1.0 - c.filled())
		free_disks += c.gives(d, "disks") - c.now().on[d.id].reduce(func(n: int, x: Dictionary) -> int: return n + (x.n if x.what == "disks" else 0), 0)
	var copies := 2 if "copies" in t.needs else 1
	var cores_wanted: float = t.cores - (0.0 if "own" in t.needs else free_cores) + (8 if "spare" in t.needs else 0)
	var servers := ceili(maxf(0, cores_wanted) / 8.0)
	var stores := ceili(maxf(0, t.disks * copies - free_disks) / 160.0)
	if "copies" in t.needs and c.online_servers().filter(func(d: Dictionary) -> bool: return c.gives(d, "disks") > 0).size() + stores < 2: stores += 1
	var sw := 1 if ("switches" in t.needs or "feeds" in t.needs) and switches().size() < 2 * g.room.rooms().size() else 0
	if "near" in t.needs and not people().proved("place:tower"): return false
	if "checked" in t.needs and not people().online_servers().any(func(d: Dictionary) -> bool: return people().meets(d, "checked")): return false
	if "feeds" in t.needs and g.room.rooms().all(func(r: Dictionary) -> bool: return r.feeds.size() < 2): return false
	if servers and not room_for(cores_kind()) and g.room.rooms().size() < 2: return false
	if stores and not room_for("storage") and g.room.rooms().size() < 2: return false
	return servers * 3250 + stores * 5450 + sw * 1500 < cash() + t.now

func value(o: Dictionary) -> float: # pay for the space they take, in cores and disks at their busiest shared moment
	var t := people().terms(o)
	var day := Clients.day(o.client)
	var busy := 0.0
	for v in day: busy += v
	busy = busy / 48.0
	var spread: float = t.cores * (1.0 if "own" in t.needs else 0.35 + 0.65 * busy) / 8.0
	return t.pays / (spread + t.disks * (2 if "copies" in t.needs else 1) / 80.0 + 0.1)

func _sign() -> void:
	var list: Array = people().data.offers.duplicate()
	if way == "yes":
		for o: Dictionary in list:
			people().accept(o.id)
			_owe += HANDS.sign
		return
	if _open_jobs().size() > 1: return
	if way == "pick":
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return value(a) > value(b))
	for o: Dictionary in list:
		if way == "pick":
			for n: String in people().can_promise(o):
				people().promise(o.id, n)
				if not possible(o): people().promise(o.id, n)
		if possible(o):
			people().accept(o.id)
			_owe += HANDS.sign
			return

func _learn() -> void:
	for id in ["part:cpu-16", "kind:switch-2"]: if g.part("research").cannot(id) == "": g.part("research").learn(id)

func _prove() -> void:
	if way != "yes" and not record().passed("files"):
		for d: Dictionary in people().live(): if d.disks and not d.twice: people().keep_twice(d.id, true)
	for test: String in record().tests:
		if record().passed(test) or record().cannot(test): continue
		if way != "yes": # looks before it jumps
			if test == "restart": for r: Dictionary in g.racks(): g.power.one_by_one(r.id, true)
			if test == "guard" and not g.part("hackers").test().ok: continue
			var hit: String = record().busiest("cores") if test == "server" else record().busiest("disks") if test == "files" else ""
			if hit and people().lost_without(hit): continue
			if test in ["feed", "switch"] and not people().online_servers().all(func(d: Dictionary) -> bool: return people().ways(d).size() > 1): continue
		elif g.state.hours < _moved.get(test, 0.0): continue
		_moved[test] = g.state.hours + 48
		record().start(test)
		_owe += HANDS.prove
		return
	# files and server need a second machine: buy it when rich
	if way != "yes" and cash() > 16000 and not _open_jobs():
		if not record().passed("server") and people().online_servers().filter(func(d: Dictionary) -> bool: return g.kind(d).gives.has("compute")).size() < 3: buy("compute")
		elif not record().passed("switch") and switches().size() < 2 * g.room.rooms().size(): buy("switch")
		elif g.room.rooms().size() > 1 and g.unlocked("part:cpu-16"): _leave_closet()
		elif not record().passed("files"): buy("storage")

## The closet has one feed, so nothing there can survive losing it. Carry its machines over once the room is paid for.
func _leave_closet() -> void:
	for d: Dictionary in g.gear.in_rack(g.racks()[0].id):
		if g.kind(d).fixed: continue
		var k := g.kind(d)
		if not g.racks().slice(1).any(func(r: Dictionary) -> bool: return g.gear.free_slot(r.id, k.u) >= 0 and power_for(r.id, k.max)):
			_more_racks(d.kind)
			return
		if k.passes and g.gear.in_rack(g.racks()[0].id).any(func(o: Dictionary) -> bool: return g.kind(o).gives.size() > 0): continue
		for c: Dictionary in g.gear.cables_of(d.id).duplicate(): g.gear.unplug(c.id)
		g.power.switch_on(d.id, false)
		g.gear.unmount(d.id)
		_install(d.id)
		return

## The next bigger place, once there is hardly space left and there is money for the place and something to put in it.
const LADDER := ["closet", "garage", "room", "factory", "tower"]
func _move() -> void:
	var last: Dictionary = g.room.rooms()[-1]
	var at := LADDER.find(last.sort)
	if at + 1 >= LADDER.size(): return
	var rich: bool = way != "yes" and cash() > PlacesPart.OFFER[LADDER[at + 1]].price * 1.6 + 4000
	if not rich and (room_for("compute") or g.room.free_spot(last.id).x >= 0 and last.sort != "closet" and way != "yes" and g.room.racks_in(last.id).size() < 14): return
	if cash() > PlacesPart.OFFER[LADDER[at + 1]].price * 1.1 + 2300:
		if g.part("places").open(LADDER[at + 1]).ok: buy("switch")

func _guard() -> void: # a firewall on every line from the street
	if way == "yes": return
	for l: Dictionary in g.part("hackers").test().lines: if not l.ok and cash() > 3000 and people().live().size() > 2: buy("firewall-1"); return

func play(minutes: float) -> void:
	var until: float = g.state.hours + minutes * 60.0
	while g.state.hours < until:
		turn()
		g.run_seconds(maxf(2.0, _owe))
		_owe = 0.0

func line() -> String:
	var c := people()
	var up := c.live().filter(func(d: Dictionary) -> bool: return c.is_up(d.id)).size()
	return "%5.1f min  cash %8s  a month %7s  online %d of %d  servers %d  proofs %d  picks %d  lost %d  offers %s" % [g.state.hours / 60.0, MoneyPart.euro(cash()), MoneyPart.euro(c.income() - g.money.energy_a_month() - g.part("places").rent()), up, c.deals().size(), c.online_servers().size(), record().data.proofs.size(), g.part("research").data.picks, counts.lost, ",".join(c.data.offers.map(func(o: Dictionary) -> String: return "%s%d" % [o.client, o.n + 1]))]
