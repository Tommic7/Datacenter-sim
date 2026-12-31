class_name PowerPart extends Part
## Which outlets are live and which machines run. A simple version: the power and cooling thread replaces the
## inside of this file, and keeps these questions with the same names and answers.

func order() -> int: return 10

func rules() -> Dictionary:
	return {
		start_seconds = 5.0, ## from pressing the button until the machine works
		busy = 0.55, ## share of full load a machine works at when nobody says otherwise
		instant_trip = true, ## a breaker opens the moment it is overloaded
	}

func fresh() -> Dictionary: return { down = {}, tripped = {}, starting = {} } # down: feeds without power. starting: id -> seconds left

const VOLTS := 230.0

## A feed is written "p1:A": the room and the line that comes in.
func feeds() -> Array:
	var out := []
	for r: Dictionary in game.room.rooms(): for f: String in r.feeds: out.append("%s:%s" % [r.id, f])
	return out
func feed_of(strip: Dictionary) -> String: return "%s:%s" % [game.rack(strip.rack).room, strip.side]
func feed_up(feed: String) -> bool: return not data.down.has(feed)
## What one strip may carry, in watts.
func limit(strip: Dictionary) -> float: return game.room.room_of(strip.rack).amps * VOLTS
func tripped(strip: String) -> bool: return data.tripped.has(strip)

## Is there voltage on this outlet?
func live(ref: String) -> bool:
	var d := game.gear.owner(ref)
	return not d.is_empty() and game.gear.is_strip(d) and feed_up(feed_of(d)) and not tripped(d.id)

## The machine's power inlets: [{ ref, from }]. `from` is the outlet it is plugged into, or "".
func inlets(d: Dictionary) -> Array:
	return game.remember("inlets " + d.id, func() -> Array:
		return game.kind(d).ports.filter(func(p: Dictionary) -> bool: return p.type == "c14").map(func(p: Dictionary) -> Dictionary:
			var ref := game.gear.ref_of(d, p)
			return { ref = ref, from = game.gear.far_end(ref) }))

func live_inlets(d: Dictionary) -> Array: return inlets(d).filter(func(i: Dictionary) -> bool: return i.from != "" and live(i.from))
func powered(d: Dictionary) -> bool: return game.network.fed(d) if game.kind(d).get("by_cable", false) else inlets(d).is_empty() or not live_inlets(d).is_empty()

## "off", "starting", "running", "dark" (switched on, no power) or "broken".
func condition(d: Dictionary) -> String:
	if d.broken: return "broken"
	if not d.on or not game.network.placed(d) or game.kind(d).lacks: return "off"
	if not powered(d): return "dark"
	return "starting" if data.starting.has(d.id) else "running"
func running(d: Dictionary) -> bool: return condition(d) == "running"

## The feeds this machine gets power from right now: ["p1:A"], ["p1:A", "p1:B"] or [].
func feeds_of(d: Dictionary) -> Array:
	var out := []
	for i: Dictionary in live_inlets(d):
		var feed := feed_of(game.gear.owner(i.from))
		if feed not in out: out.append(feed)
	return out
func on_both_feeds(d: Dictionary) -> bool: return feeds_of(d).size() > 1

func busy(d: Dictionary) -> float: # a server works as hard as its customers do, or harder when somebody else uses it
	if game.part("hackers").borrowed(d.id): return 1.0
	return game.part("customers").load_of(d) if game.rules.customers and game.kind(d).gives else game.rules.busy
func watts(d: Dictionary) -> float:
	var k := game.kind(d)
	if k.get("by_cable", false): return 0.0 # the switch at the other end pays for it
	match condition(d):
		"running": return lerpf(k.idle, k.max, busy(d)) + game.network.given(d)
		"starting": return k.max
	return 0.0
func total() -> float: return game.devices().reduce(func(n: float, d: Dictionary) -> float: return n + watts(d), 0.0)

## Watts on every strip, id -> watts.
func loads() -> Dictionary:
	var out := {}
	for d: Dictionary in game.devices():
		var w := watts(d)
		if w <= 0: continue
		var from := live_inlets(d)
		for i: Dictionary in from:
			var s: String = game.gear.owner(i.from).id
			out[s] = out.get(s, 0.0) + w / from.size()
	return out

func tick(_hours: float, seconds: float) -> void:
	for id: String in data.starting.keys():
		var d := game.device(id)
		if not d or not d.on or not powered(d): data.starting.erase(id); continue
		data.starting[id] -= seconds
		if data.starting[id] <= 0.0:
			data.starting.erase(id)
			game.touch("power")
			game.happened.emit("started", { device = id })
	if game.rules.instant_trip:
		var now := loads()
		for s: String in now:
			if now[s] > limit(game.device(s)) and not tripped(s):
				data.tripped[s] = true
				game.touch("power")
				game.happened.emit("tripped", { device = s, watts = now[s], starting = data.starting.keys() }) # what it carried, and who was starting

# ---------- what the player does ----------

func switch_on(id: String, on: bool) -> Dictionary:
	var d := game.device(id)
	if on and d.broken: return Game.no("It needs a repair first.")
	if on and game.kind(d).lacks: return Game.no(game.kind(d).lacks)
	if on and not powered(d): return Game.no("Its power strip is off." if inlets(d).any(func(i: Dictionary) -> bool: return i.from != "") else "It has no power cord yet.")
	game.mark()
	d.on = on
	if on and game.rules.start_seconds > 0 and inlets(d): data.starting[id] = game.rules.start_seconds
	else: data.starting.erase(id)
	game.touch("power")
	game.happened.emit("switched", { device = id, on = on })
	return Game.yes()

func reset(strip: String) -> Dictionary:
	game.mark()
	data.tripped.erase(strip)
	game.touch("power")
	return Game.yes()

func set_feed(feed: String, up: bool) -> void:
	if up: data.down.erase(feed)
	else: data.down[feed] = true
	game.touch("power")
	if up: for d: Dictionary in game.devices(): # whatever went dark starts up again
		if d.on and not game.gear.is_strip(d) and feeds_of(d) == [feed] and inlets(d) and game.rules.start_seconds > 0: data.starting[d.id] = game.rules.start_seconds
	game.touch("power")

static func text(w: float) -> String: return "%.1f kW" % (w / 1000.0) if w >= 1000 else "%d W" % roundi(w)
