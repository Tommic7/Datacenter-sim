class_name PowerPart extends Part
## Which outlets are live, which machines run, what they draw, and the breaker in every power strip.
## Grid, generators and batteries are in supply.gd. What is inside a machine is in hardware.gd, heat in air.gd.

const VOLTS := 230.0

func order() -> int: return 10

func rules() -> Dictionary:
	return {
		start_seconds = 5.0, ## from pressing the button until the machine works
		busy = 0.55, ## share of full load a machine works at when nobody says otherwise
		breakers = true, ## false: a breaker never opens
		instant_trip = false, ## true: it opens the moment it is overloaded. false: it warms up first, as in life
		breaker_hold = 1.13, ## times its amps a breaker carries for ever
		breaker_seconds = 22.0, ## how slowly it warms up
		breaker_short = 7.0, ## times its amps that open it at once
		breaker_cool = 0.6, ## how far it must cool down before it stays in: 1 is steady at full load
		surge_amps = 20.0, ## what each cord draws for an instant when power comes back. 0: nothing special
		surge_gap = 1.0, ## seconds between machines that start one by one
	}

func choices() -> Dictionary:
	return {
		breakers = { group = "Power", name = "Breakers", about = "Off: they never open." },
		instant_trip = { group = "Power", name = "Breakers open at once", about = "Off: they warm up first, as in life." },
		surge_amps = { group = "Power", name = "Everything starting together", options = [[0.0, "does no harm"], [20.0, "can open a breaker"]] },
		start_seconds = { group = "Power", name = "Machines start", options = [[0.0, "at once"], [5.0, "as usual"], [20.0, "slowly"]] },
	}

func fresh() -> Dictionary:
	return {
		down = {}, ## feeds that are cut off
		tripped = {}, ## strips with an open breaker
		surge = {}, ## of those, the ones that opened because too much started at once
		heat = {}, ## strip -> how warm its breaker is
		starting = {}, ## machine -> seconds until it works
		lit = {}, ## machine -> true: has power. false: is switched on without power
		waiting = {}, ## machines that wait for their turn to start
		order = {}, ## racks that start their machines one by one
		turn = {}, ## rack -> seconds until the next one may start
	}

var _built := -1 # the revision these belong to:
var _plan: Array = [] # [device, spec, strips, share of the load]
var _watts: Dictionary = {} # machine -> W
var _loads: Dictionary = {} # strip -> W
var _racks: Dictionary = {} # rack -> W
var _feeds: Dictionary = {} # feed -> W
var _wanted: Dictionary = {} # place -> W
var _total := 0.0
var _noticed := -1

func begin() -> void:
	game.faults.add("feed", func(f: String) -> bool:
		if f not in feeds(): return false
		set_feed(f, false)
		return true, func(f: String) -> void: set_feed(f, true), { title = "A feed goes off", group = "power", on = "feed", targets = feeds })
	game.faults.add("breaker", func(s: String) -> bool:
		if not game.device(s) or not game.gear.is_strip(game.device(s)) or tripped(s): return false
		_trip(s, 0.0, [])
		return true, func(s: String) -> void: _close(s), { title = "A breaker opens", group = "power", on = "strip", targets = func() -> Array:
			return game.devices().filter(func(d: Dictionary) -> bool: return game.gear.is_strip(d)).map(func(d: Dictionary) -> String: return d.id) })

func loaded() -> void:
	_built = -1
	_noticed = -1
	for list: String in ["down", "tripped", "surge", "waiting", "order", "lit"]: for k in data[list].keys(): if not k is String or not data[list][k] is bool: data[list].erase(k)
	for list: String in ["heat", "starting", "turn"]: for k in data[list].keys(): if not k is String or not data[list][k] is float or not is_finite(data[list][k]) or data[list][k] < 0.0: data[list].erase(k)
	for k: String in data.down.keys(): if k not in feeds(): data.down.erase(k)

## An open breaker stays open, and a machine that lost its power has to start again.
func undone(was: Dictionary) -> void:
	was.order = data.order
	game.state.parts[id] = was

# ---------- questions ----------

## A feed is written "p1:A": the room and the line that comes in.
func feeds() -> Array:
	var out := []
	for r: Dictionary in game.room.rooms(): for f: String in r.feeds: out.append("%s:%s" % [r.id, f])
	return out
func feed_of(strip: Dictionary) -> String: return "%s:%s" % [game.rack(strip.rack).room, strip.side]
func feed_up(feed: String) -> bool: return not data.down.has(feed) and game.supply.feed_on(feed)
## What one strip may carry, in watts.
func limit(strip: Dictionary) -> float: return game.room.room_of(strip.rack).amps * VOLTS
func tripped(strip: String) -> bool: return data.tripped.has(strip)

## Is there voltage on this outlet?
func live(ref: String) -> bool:
	var d := game.gear.owner(ref)
	return not d.is_empty() and game.gear.is_strip(d) and not tripped(d.id) and feed_up(feed_of(d))

## The machine's power inlets: [{ ref, from, dead }]. `from` is the outlet it is plugged into, or "". dead: its power supply is broken.
func inlets(d: Dictionary) -> Array:
	return game.remember("inlets " + d.id, func() -> Array:
		return game.kind(d).ports.filter(func(p: Dictionary) -> bool: return p.type == "c14").map(func(p: Dictionary) -> Dictionary:
			var ref := game.gear.ref_of(d, p)
			return { ref = ref, from = game.gear.far_end(ref), dead = p.get("broken", false) or game.hardware.dead(d, p.id) }))

## The inlets with voltage on them and a power supply that works.
func live_inlets(d: Dictionary) -> Array:
	return game.remember("live " + d.id, func() -> Array: return inlets(d).filter(func(i: Dictionary) -> bool: return i.from != "" and not i.dead and live(i.from)))
func powered(d: Dictionary) -> bool: return game.network.fed(d) if game.kind(d).get("by_cable", false) else inlets(d).is_empty() or not live_inlets(d).is_empty()

## "off", "starting", "running", "dark" (switched on, no power) or "broken" (has power and does not work, see trouble).
func condition(d: Dictionary) -> String:
	if d.broken: return "broken"
	if not d.on or not game.network.placed(d): return "off"
	if not powered(d): return "dark"
	if trouble(d): return "broken"
	if data.starting.has(d.id) or data.waiting.has(d.id): return "starting"
	return "starting" if game.rules.start_seconds > 0.0 and inlets(d) and data.lit.get(d.id) != true else "running"
func running(d: Dictionary) -> bool: return condition(d) == "running"

## Why a machine with power does not work: "repair", "heat", "parts" (something is missing), "data", "restoring" or "".
func trouble(d: Dictionary) -> String:
	if d.broken: return "repair"
	if game.air.shut(d.id): return "heat"
	return game.hardware.trouble(d)
## The same in one short sentence.
func trouble_text(d: Dictionary) -> String:
	return { repair = "Needs a repair", heat = "Too hot to run", parts = game.kind(d).lacks.trim_suffix("."), data = "Lost its data, needs its backup", restoring = "Copying its backup back" }.get(trouble(d), "")
## How much of its full speed a machine gives, 0 to 1. Heat and dead memory slow it down.
func work(d: Dictionary) -> float: return (0.6 if game.air.slow(d.id) else 1.0) * game.hardware.memory(d) if running(d) else 0.0

## The feeds this machine gets power from right now: ["p1:A"], ["p1:A", "p1:B"] or [].
func feeds_of(d: Dictionary) -> Array:
	var out := []
	for i: Dictionary in live_inlets(d):
		var feed := feed_of(game.gear.owner(i.from))
		if feed not in out: out.append(feed)
	return out
func on_both_feeds(d: Dictionary) -> bool: return feeds_of(d).size() > 1

func busy(d: Dictionary) -> float: return 1.0 if game.part("hackers").borrowed(d.id) else game.rules.busy
func _base(d: Dictionary, k: Dictionary) -> float: return lerpf(k.idle, k.max, busy(d))

func watts(d: Dictionary) -> float:
	_look()
	return _watts.get(d.id, 0.0)
func total() -> float:
	_look()
	return _total
## Watts on every strip, id -> watts.
func loads() -> Dictionary:
	_look()
	return _loads
func rack_watts(rack: String) -> float:
	_look()
	return _racks.get(rack, 0.0)
func feed_watts(feed: String) -> float:
	_look()
	return _feeds.get(feed, 0.0)
## Watts that leave through one outlet of a strip.
func outlet_watts(ref: String) -> float:
	if not live(ref): return 0.0
	var d := game.gear.owner(game.gear.far_end(ref))
	var from := live_inlets(d) if d else []
	return watts(d) / from.size() if from.any(func(i: Dictionary) -> bool: return i.from == ref) else 0.0
## What a place would draw with power on every feed. It does not change when the power goes.
func wanted(place: String) -> float:
	_look()
	return _wanted.get(place, 0.0)

## Seconds until this breaker opens at this load (or the load of now). INF: never.
func trips_in(strip: Dictionary, load_now := -1.0) -> float:
	if not game.rules.breakers or tripped(strip.id): return INF
	var x: float = (loads().get(strip.id, 0.0) if load_now < 0.0 else load_now) / maxf(limit(strip), 1.0)
	if x >= game.rules.breaker_short or (game.rules.instant_trip and x > 1.0): return 0.0
	var h: float = data.heat.get(strip.id, 0.0)
	return INF if x * x <= _hold() else maxf(0.0, game.rules.breaker_seconds * log((x * x - h) / (x * x - _hold())))
func _hold() -> float: return game.rules.breaker_hold * game.rules.breaker_hold + 0.02
## How many cords on this strip may get their power back in the same instant.
func together(strip: Dictionary) -> int:
	if game.rules.surge_amps <= 0.0: return 1000
	return ceili(game.rules.breaker_short * limit(strip) / VOLTS / game.rules.surge_amps) - 1

## What happens to this rack when one feed goes away:
## { holds, seconds (until a breaker opens), watts (the most a strip gets), strip, single (machines that go dark) }.
func forecast(rack: String) -> Dictionary:
	var out := { holds = true, seconds = INF, watts = 0.0, strip = "", single = [] }
	var all := game.gear.in_rack(rack).filter(func(d: Dictionary) -> bool: return d.on and not inlets(d).is_empty())
	var cords := {} # machine -> strips it hangs on
	for d: Dictionary in all:
		cords[d.id] = inlets(d).filter(func(i: Dictionary) -> bool: return i.from != "" and not i.dead).map(func(i: Dictionary) -> Dictionary: return game.gear.owner(i.from))
	var sides := {}
	for d: Dictionary in all: for s: Dictionary in cords[d.id]: sides[feed_of(s)] = true
	for gone: String in sides:
		var got := {}
		for d: Dictionary in all:
			var left: Array = cords[d.id].filter(func(s: Dictionary) -> bool: return feed_of(s) != gone and not tripped(s.id))
			if not left and cords[d.id] and d.id not in out.single: out.single.append(d.id)
			for s: Dictionary in left: got[s.id] = got.get(s.id, 0.0) + _base(d, game.kind(d)) * game.air.fans(d.id) / left.size()
		for s: String in got:
			var t := trips_in(game.device(s), got[s])
			if got[s] > out.watts: out.merge({ watts = got[s], strip = s }, true)
			out.seconds = minf(out.seconds, t)
	out.holds = out.seconds == INF
	return out

# ---------- the clock ----------

func tick(_hours: float, seconds: float) -> void:
	for r: String in data.turn.keys():
		data.turn[r] -= seconds
		if data.turn[r] <= 0.0: data.turn.erase(r)
	if _noticed != game.revision or data.waiting: _notice()
	var up := []
	for m: String in data.starting.keys():
		data.starting[m] -= seconds
		if data.starting[m] <= 0.0001: up.append(m)
	if up:
		for m: String in up: data.starting.erase(m)
		game.touch("power")
		for m: String in up: game.happened.emit("started", { device = m })
	if each_second():
		_built = -1
		_warm(1.0)
	elif game.rules.instant_trip and _built != game.revision: _warm(0.0)

## Who got power and who lost it since we last looked. Machines that get it back all draw a surge at the same moment.
func _notice() -> void:
	var changed := _noticed != game.revision and _forget_gone()
	_noticed = game.revision
	var surge := {} # strip -> machines that start on it now
	for d: Dictionary in game.devices():
		if game.gear.is_strip(d) or inlets(d).is_empty(): continue
		var was: Variant = data.lit.get(d.id)
		if d.on and d.rack and powered(d) and trouble(d) in ["", "data", "restoring"]:
			if was == true: continue
			if was == false and data.order.has(d.rack):
				if not data.waiting.has(d.id): changed = true
				data.waiting[d.id] = true
			else: changed = true; _light(d, surge, was == false)
		elif d.on and d.rack:
			if was == false: continue
			data.lit[d.id] = false
			data.starting.erase(d.id)
			data.waiting.erase(d.id)
			changed = true
		elif was != null or data.starting.has(d.id):
			for list: Dictionary in [data.lit, data.starting, data.waiting]: list.erase(d.id)
			changed = true
	var next := {} # rack -> the machine whose turn it is
	for m: String in data.waiting.keys():
		var d := game.device(m)
		if not d or not data.order.has(d.rack): data.waiting.erase(m); continue
		if not data.turn.has(d.rack) and (not next.has(d.rack) or _before(d, next[d.rack])): next[d.rack] = d
	for r: String in next:
		_light(next[r], surge, true)
		data.turn[r] = game.rules.surge_gap
		changed = true
	if changed: game.touch("power")
	if changed and game.rules.start_seconds <= 0.0: for s: Array in surge.values(): for m: String in s: game.happened.emit("started", { device = m })
	for s: String in surge:
		var a: float = surge[s].size() * game.rules.surge_amps
		if game.rules.breakers and a >= game.rules.breaker_short * limit(game.device(s)) / VOLTS and a > 0.0: _trip(s, a * VOLTS, surge[s], true)

func _light(d: Dictionary, surge: Dictionary, known: bool) -> void:
	data.lit[d.id] = true
	data.waiting.erase(d.id)
	if game.rules.start_seconds > 0.0: data.starting[d.id] = game.rules.start_seconds
	if known: for i: Dictionary in live_inlets(d): surge.get_or_add(game.gear.owner(i.from).id, []).append(d.id)
func _before(a: Dictionary, b: Dictionary) -> bool: # network first, then storage
	var rank := func(d: Dictionary) -> int: return 0 if game.kind(d).passes else 1 if game.kind(d).gives.has("storage") else 2
	return a.slot < b.slot if rank.call(a) == rank.call(b) else rank.call(a) < rank.call(b)
func _forget_gone() -> bool:
	for list: String in ["lit", "starting", "waiting", "tripped", "surge", "heat"]: for m: String in data[list].keys(): if not game.device(m): data[list].erase(m)
	for list: String in ["order", "turn"]: for r: String in data[list].keys(): if not game.rack(r): data[list].erase(r)
	return false

func _look() -> void:
	if _built != game.revision:
		_built = game.revision
		_weigh()

## What everything draws now.
func _weigh() -> void:
	_watts = {}
	_loads = {}
	_racks = {}
	_feeds = {}
	_wanted = {}
	_total = 0.0
	for d: Dictionary in game.devices():
		if not d.on or not d.rack or game.gear.is_strip(d): continue
		var k := game.kind(d)
		if k.max <= 0.0: continue
		var base := _base(d, k)
		if inlets(d).any(func(i: Dictionary) -> bool: return i.from != "" and not tripped(game.gear.owner(i.from).id)): _wanted[game.rack(d.rack).room] = _wanted.get(game.rack(d.rack).room, 0.0) + base
		var w := 0.0
		match condition(d):
			"running": w = (base if not game.air.slow(d.id) else base * 0.6) * game.air.fans(d.id) + game.network.given(d)
			"starting": w = k.max if not data.waiting.has(d.id) else 0.0
			"broken": w = base * 0.5 if trouble(d) in ["data", "restoring"] else 0.0
		if w <= 0.0: continue
		_watts[d.id] = w
		_total += w
		_racks[d.rack] = _racks.get(d.rack, 0.0) + w
		var from := live_inlets(d)
		for i: Dictionary in from:
			var s: String = game.gear.owner(i.from).id
			_loads[s] = _loads.get(s, 0.0) + w / from.size()
	for s: String in _loads:
		var f := feed_of(game.device(s))
		_feeds[f] = _feeds.get(f, 0.0) + _loads[s]

## A thermal breaker is a strip of metal that bends as it warms: a little too much takes a while, a lot does not.
func _warm(seconds: float) -> void:
	_look()
	var over := []
	for s: String in _loads.keys() + data.heat.keys().filter(func(k: String) -> bool: return not _loads.has(k)):
		var strip := game.device(s)
		if not strip: continue
		var x: float = _loads.get(s, 0.0) / maxf(limit(strip), 1.0)
		var h: float = data.heat.get(s, 0.0)
		h += (x * x - h) * (1.0 - exp(-seconds / game.rules.breaker_seconds))
		if h > 0.001: data.heat[s] = minf(h, _hold())
		else: data.heat.erase(s)
		if game.rules.breakers and not tripped(s) and (h > _hold() or x >= game.rules.breaker_short or (game.rules.instant_trip and x > 1.0)): over.append([s, _loads.get(s, 0.0)])
	for o: Array in over: _trip(o[0], o[1], data.starting.keys())

func _trip(s: String, carried: float, starting: Array, surge := false) -> void:
	data.tripped[s] = true
	if surge: data.surge[s] = true
	game.touch("power")
	game.happened.emit("tripped", { device = s, watts = carried, starting = starting, surge = surge }) # what it carried, and who was starting
func _close(s: String) -> void:
	data.tripped.erase(s)
	data.surge.erase(s)
	game.touch("power")

# ---------- what the player does ----------

func switch_on(id: String, on: bool) -> Dictionary:
	var d := game.device(id)
	if on and d.broken: return Game.no("It needs a repair first.")
	if on and game.kind(d).lacks: return Game.no(game.kind(d).lacks)
	if on and game.kind(d).lacks: return Game.no(game.kind(d).lacks)
	if on and not powered(d): return Game.no("Its power strip is off." if inlets(d).any(func(i: Dictionary) -> bool: return i.from != "") else "It has no power cord yet.")
	game.mark()
	d.on = on
	for list: Dictionary in [data.lit, data.starting, data.waiting]: list.erase(id)
	if on and inlets(d):
		data.lit[id] = true
		if game.rules.start_seconds > 0.0: data.starting[id] = game.rules.start_seconds
	game.touch("power")
	game.happened.emit("switched", { device = id, on = on })
	return Game.yes()

## Turn it off and on again, without the player: after a crash.
func restart(id: String) -> void:
	data.lit.erase(id)
	game.touch("power")

func reset(strip: String) -> Dictionary:
	if data.heat.get(strip, 0.0) > game.rules.breaker_cool and tripped(strip): return Game.no("Still hot. Give it a moment to cool.")
	_close(strip)
	game.faults.over("breaker", strip)
	return Game.yes()

## Let a rack start its machines one after another when power comes back.
func one_by_one(rack: String, on: bool) -> Dictionary:
	if not game.rack(rack): return Game.no("That rack is gone.")
	game.mark()
	if on: data.order[rack] = true
	else: data.order.erase(rack)
	game.touch("power")
	return Game.yes()

func set_feed(feed: String, up: bool) -> void:
	if up: data.down.erase(feed)
	else: data.down[feed] = true
	game.touch("power")

## The main switch of a feed, thrown by hand.
func switch_feed(feed: String, up: bool) -> Dictionary:
	if feed not in feeds(): return Game.no("That feed is gone.")
	set_feed(feed, up)
	if up: game.faults.over("feed", feed)
	return Game.yes()

# ---------- what the player is told ----------

func alerts() -> Array:
	var out := []
	for s: String in data.tripped:
		var strip := game.device(s)
		if not strip: continue
		var more := { rack = strip.rack, place = game.rack(strip.rack).room, surge = data.surge.has(s) }
		if data.surge.has(s): out.append(AlertsPart.say("breaker " + s, 1, s, "%s tripped on a start-up surge" % strip.name, "Close it. The machines start one by one." if data.order.has(strip.rack) else "Too many machines started at once. Let the rack start them one by one, then close the breaker.", more))
		else: out.append(AlertsPart.say("breaker " + s, 2, s, "The breaker of %s is open" % strip.name, "Take some load off this strip, let it cool, then close it.", more))
	for s: String in loads():
		var left := trips_in(game.device(s))
		if left < 120.0: out.append(AlertsPart.say("near " + s, 2, s, "%s carries too much" % game.device(s).name, "Its breaker is about to open. Take some load off.", { rack = game.device(s).rack, place = game.rack(game.device(s).rack).room, seconds = left }))
	for f: String in data.down: out.append(AlertsPart.say("feed " + f, 2, f, "Feed %s is off" % f.get_slice(":", 1), "Machines with a cord to another feed go on.", { place = f.get_slice(":", 0) }))
	for d: Dictionary in game.devices():
		if not d.on or not d.rack or game.gear.is_strip(d) or condition(d) != "dark" or not inlets(d).any(func(i: Dictionary) -> bool: return i.from != ""): continue
		out.append(AlertsPart.say("dark " + d.id, 1, d.id, d.name + " has no power", "Check its cords, its power supplies and the breaker.", { rack = d.rack, place = game.rack(d.rack).room }))
	return out

static func text(w: float) -> String: return "%.1f kW" % (w / 1000.0) if w >= 1000 else "%d W" % roundi(w)
