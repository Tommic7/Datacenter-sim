class_name AirPart extends Part
## Heat. Air handlers push cold air through a duct to outlets above the front of the racks, machines warm it.
## A rack that gets too little cold air, or has open gaps, breathes its own warm air again.
## A place without air handlers only loses heat through its walls and door.

const RISE := 13.0 ## degrees a machine adds to the air that goes through it
const FRONT := 0.9 ## metres in front of a rack where it takes its air from
const MOST := 90.0
const CURVE_AT := [20.0, 27.0, 34.0, 41.0] ## degrees in front of a machine
const CURVE := [0.4, 0.46, 0.82, 1.0] ## how fast its fans turn there, as they come from the factory: 0 to 1

func order() -> int: return 15

func rules() -> Dictionary:
	return {
		heat = true, ## false: it is the wanted temperature everywhere
		slow_at = 36.0, ## degrees in front of a machine at which it slows down
		stop_at = 45.0, ## at which it switches itself off
		again_at = 32.0, ## at which it starts again
		warm_at = 30.0, ## at which the player is told
		outside = 22.0, ## degrees around the place
		wall_loss = 0.12, ## kW that leaves through walls and door for each degree of difference
		air_mass = 6.5, ## kJ that warm one square metre of the place by a degree
		room_air = 10.0, ## m3 an hour for each square metre that racks can draw from the room itself, without any cooling
		vent_air = 900.0, ## m3 an hour through one air outlet
		cooler_air = 7500.0, ## m3 an hour from one air handler
		cooler_kw = 30.0, ## heat it can take away
		cooler_rest = 60.0, ## seconds a compressor waits before it starts again
		cooler_fails = 0.2, ## chance in a year that one breaks, times the rule `breakdowns`
		filter_years = 2.5, ## until a filter is full, if breakdowns are on
		air_carries = 1206.0, ## J that warm a cubic metre of air by a degree. The sandbox may bend it
		gap_leak = 0.006, ## share of warm air that comes round for each open rack unit
		cable_leak = 0.004, ## and for each metre of cable that hangs loose behind the rack
		belt_price = 90, compressor_price = 900, filter_price = 40,
	}

func choices() -> Dictionary:
	return {
		heat = { group = "Heat", name = "Heat", about = "Off: it is the same temperature everywhere." },
		outside = { group = "Heat", name = "Around the building it is", options = [[12.0, "cold"], [22.0, "mild"], [30.0, "hot"]] },
	}

func fresh() -> Dictionary:
	return {
		places = {}, ## place -> degrees
		racks = {}, ## rack -> { bottom, top }: degrees in front of it
		temps = {}, ## machine -> degrees of the air it takes in
		heat = {}, ## machine -> "slow" or "off"
		curves = {}, ## machine -> how fast its fans turn at each of CURVE_AT
		coolers = {}, ## air handler -> { off, fan, comp, clog, wait }. fan, comp: true when broken
	}

static func _new_cooler() -> Dictionary: return { off = false, fan = false, comp = false, clog = 0.0, wait = 0.0 }

func begin() -> void:
	var coolers := func() -> Array:
		var out := []
		for r: Dictionary in game.room.rooms(): out.append_array(r.coolers.keys())
		return out
	var broken := func(key: String) -> Array: return [
		func(c: String) -> bool:
			if not game.room.cooler(c): return false
			cooler(c)[key] = true
			return true,
		func(c: String) -> void: cooler(c)[key] = false]
	game.faults.add("cooler-fan", broken.call("fan")[0], broken.call("fan")[1], { title = "The fan of an air handler stops", group = "cooling", on = "cooler", targets = coolers })
	game.faults.add("cooler-compressor", broken.call("comp")[0], broken.call("comp")[1], { title = "An air handler blows warm air", group = "cooling", on = "cooler", targets = coolers })
	game.faults.add("filter", func(c: String, strength: float) -> bool:
		if not game.room.cooler(c): return false
		cooler(c).clog = 0.5 + 0.5 * strength
		return true, func(c: String) -> void: cooler(c).clog = 0.0, { title = "A clogged air filter", group = "cooling", on = "cooler", targets = coolers })
	game.faults.add("heatwave", func(_t: String) -> void: pass, func(_t: String) -> void: pass, { title = "A heatwave outside", group = "cooling" })
	var noise := game.part("noise")
	if noise: noise.source("filters", func() -> Array: return coolers.call().filter(func(c: String) -> bool: return cooler(c).clog >= 0.5 and cooler_flow(c) > 0.0).map(func(c: String) -> Dictionary: return { sort = "filter_clogged", id = c, level = cooler(c).clog, room = _place_of(c) }))
	var story := game.part("story")
	if story and story.has_method("explain"): story.explain("machine", _story)

func loaded() -> void:
	for list: String in ["places", "temps"]: for k in data[list].keys():
		if not k is String or not data[list][k] is float or not is_finite(data[list][k]): data[list].erase(k)
		else: data[list][k] = clampf(data[list][k], -30.0, MOST)
	for k in data.heat.keys(): if not k is String or not (data.heat[k] is String and data.heat[k] in ["slow", "off"]): data.heat.erase(k)
	for k in data.curves.keys(): if not (k is String and good_curve(data.curves[k])): data.curves.erase(k)
	for k in data.racks.keys():
		var r: Variant = data.racks[k]
		if not (k is String and r is Dictionary and r.get("bottom") is float and r.get("top") is float and is_finite(r.bottom) and is_finite(r.top)): data.racks.erase(k)
	for k in data.coolers.keys():
		if not (k is String and data.coolers[k] is Dictionary): data.coolers.erase(k); continue
		var c := Game.fill(data.coolers[k], _new_cooler())
		for f in ["clog", "wait"]: if not is_finite(c[f]) or c[f] < 0.0: c[f] = 0.0
		c.clog = minf(c.clog, 1.0)
		data.coolers[k] = c

func undone(was: Dictionary) -> void: # undo does not cool a room
	was.curves = data.curves
	game.state.parts[id] = was

# ---------- questions ----------

## Degrees in the room.
func room(id := "") -> float:
	var r := game.room.get_room(id)
	if not r: return 22.0
	return data.places.get(r.id, r.target)
## Degrees in front of this rack: { bottom, top }.
func rack(id: String) -> Dictionary:
	var t := room(game.rack(id).get("room", ""))
	return data.racks.get(id, { bottom = t, top = t })
## Degrees in front of this machine.
func inlet(d: Dictionary) -> float:
	var r := game.rack(d.rack)
	if not r: return room()
	var air := rack(r.id)
	return lerpf(air.bottom, air.top, clampf(float(r.units - d.slot) / r.units, 0.0, 1.0))
## Degrees inside it, where dead fans make themselves felt.
func temp(d: Dictionary) -> float: return data.temps.get(d.id, inlet(d))
func shut(machine: String) -> bool: return data.heat.get(machine, "") == "off"
func slow(machine: String) -> bool: return data.heat.get(machine, "") == "slow"
## How much more power its fans make a machine use. Fans follow the cube of their speed.
func fans(machine: String) -> float:
	var d := game.device(machine)
	if not d: return 1.0
	return 0.93 if game.water.in_bath(d) else 1.0 + 0.128 * (pow(fan_speed(d), 3.0) - 0.064)

static func good_curve(c: Variant) -> bool: return c is Array and c.size() == CURVE.size() and c.all(func(v: Variant) -> bool: return v is float and v >= 0.1 and v <= 1.0)
func curve(machine: String) -> Array: return data.curves.get(machine, CURVE)
static func on_curve(c: Array, degrees: float) -> float:
	for i in range(1, CURVE_AT.size()): if degrees < CURVE_AT[i]: return lerpf(c[i - 1], c[i], clampf((degrees - CURVE_AT[i - 1]) / (CURVE_AT[i] - CURVE_AT[i - 1]), 0.0, 1.0))
	return c[-1]
func _reads(d: Dictionary) -> float: return inlet(d) + 26.0 * pow(game.hardware.dead_fans(d), 1.5) # the others make up for a dead one
## How fast the fans of a machine turn, 0 to 1, as its curve says.
func fan_speed(d: Dictionary) -> float: return on_curve(curve(d.id), _reads(d))
## The same against how fast they would turn with the curve they came with: 1 is as designed.
func against_factory(d: Dictionary) -> float: return fan_speed(d) / on_curve(CURVE, _reads(d)) if data.curves.has(d.id) else 1.0
## The air that goes through a machine now, 0 to 1.
func airflow(d: Dictionary) -> float: return fan_speed(d) * (1.0 - game.hardware.dead_fans(d)) if game.power.running(d) and not game.water.in_bath(d) else 0.0
## What a curve that is not the factory's adds to the warmth inside, in degrees.
func strain(d: Dictionary) -> float: return clampf(10.0 * (1.0 / against_factory(d) - 1.0), -2.5, 25.0) if data.curves.has(d.id) else 0.0
func outside(place := "") -> float: return game.room.get_room(place).get("outside", game.rules.outside) + (12.0 if game.faults.on("heatwave") else 0.0)

## The state of an air handler: { off, fan, comp, clog, wait }.
func cooler(c: String) -> Dictionary: return data.coolers.get_or_add(c, _new_cooler())
func _place_of(c: String) -> String:
	for r: Dictionary in game.room.rooms(): if r.coolers.has(c): return r.id
	return ""
func cooler_runs(c: String) -> bool: return not cooler(c).off and cooler(c).wait <= 0.0 and game.supply.bus(_place_of(c))
## Cold air it moves, m3 an hour.
func cooler_flow(c: String) -> float: return float(game.room.cooler(c).get("air", game.rules.cooler_air)) * (1.0 - 0.55 * cooler(c).clog) if cooler_runs(c) and not cooler(c).fan else 0.0
## Heat it can take away, kW.
func cooler_kw(c: String) -> float:
	if cooler_flow(c) <= 0.0 or cooler(c).comp: return 0.0
	return float(game.room.cooler(c).get("kw", game.rules.cooler_kw)) * (1.0 - 0.3 * cooler(c).clog) * (0.6 if game.faults.on("heatwave") else 1.0)

## Where a rack takes its air from, and where it blows it out.
static func front(r: Dictionary) -> Rect2: return Rect2(r.x, r.y + RoomPart.RACK.y, RoomPart.RACK.x, FRONT) if r.facing != "up" else Rect2(r.x, r.y - FRONT, RoomPart.RACK.x, FRONT)
static func back(r: Dictionary) -> Rect2: return Rect2(r.x, r.y - 0.6, RoomPart.RACK.x, 0.6) if r.facing != "up" else Rect2(r.x, r.y + RoomPart.RACK.y, RoomPart.RACK.x, 0.6)
static func _shared(a: Rect2, b: Rect2) -> float: return a.intersection(b).get_area()

## How much of the warm air behind other racks blows into the front of this one: 0 to 0.4.
func breath(r: Dictionary) -> float:
	var n := 0.0
	for o: Dictionary in game.room.racks_in(r.room): if o.id != r.id and absf(o.x - r.x) < 2.0 and absf(o.y - r.y) < 4.0: n += _shared(front(r), back(o)) / (RoomPart.RACK.x * 0.6) * 0.2 * (1.0 - game.water.door(o.id))
	return minf(0.4, n) * (0.25 if game.room.get_room(r.room).get("aisle_doors", false) else 1.0)
## Air outlets that serve this rack. One between two racks counts for both, by how much of it they cover.
func tiles(id: String) -> float: return _floor(game.rack(id).room).get(id, 0.0)
func _floor(place: String) -> Dictionary: # rack -> outlets
	return game.remember("tiles " + place, func() -> Dictionary:
		var out := {}
		var racks := game.room.racks_in(place)
		for k: String in game.room.get_room(place).vents:
			var t := Rect2(k.get_slice(",", 0).to_int() * RoomPart.TILE, k.get_slice(",", 1).to_int() * RoomPart.TILE, RoomPart.TILE, RoomPart.TILE)
			var hit := {}
			var sum := 0.0
			for r: Dictionary in racks:
				var a := _shared(front(r), t)
				if a > 0.0: hit[r.id] = a; sum += a
			if sum > 0.02: for r: String in hit: out[r] = out.get(r, 0.0) + hit[r] / sum
		return out)
## The share of its own warm air a rack takes in again because of gaps, loose cables and its neighbours.
func leak(r: Dictionary) -> float:
	return game.remember("leak " + r.id, func() -> float:
		var inside := game.gear.in_rack(r.id)
		if not inside.any(func(d: Dictionary) -> bool: return d.on and game.kind(d).max > 0.0): return 0.0
		var open: float = r.units
		for d: Dictionary in inside:
			open += _open_bays(d) * 0.1 - game.kind(d).u
		var n: float = maxf(0.0, open) * game.rules.gap_leak + minf(0.1, game.wiring.slack_in(r.id) * game.rules.cable_leak)
		return n * (0.25 if game.room.get_room(r.room).get("aisle_doors", false) else 1.0) + breath(r))
func _open_bays(d: Dictionary) -> int: # bays without a block or a cover plate
	var build: Dictionary = game.catalog.kind(d.kind).build
	return BenchPart.CASES[build.case].places.bay - game.kind(d).parts.get("bay", []).size() if build else 0
## Air this much power needs, m3 an hour.
func need(watts: float) -> float: return watts * 3600.0 / (game.rules.air_carries * RISE)

# ---------- the clock ----------

func tick(_hours: float, _seconds: float) -> void:
	if not each_second(): return
	for r: Dictionary in game.room.rooms(): _room(r, 1.0)
	_machines(1.0)
	for list: Array in [[data.places, game.room.data.rooms], [data.racks, game.state.racks], [data.temps, game.state.devices], [data.heat, game.state.devices]]:
		for k: String in list[0].keys(): if not list[1].has(k): list[0].erase(k)

static func _ease(v: float, to: float, slowness: float, seconds: float) -> float: return v + (to - v) * (1.0 - exp(-seconds / slowness))

func _room(p: Dictionary, seconds: float) -> void:
	var speed: float = game.rules.physics_speed
	var racks := game.room.racks_in(p.id)
	var got := {} # rack -> cold air, m3 an hour
	var want := {}
	var kw := 0.0
	for r: Dictionary in racks:
		var w := game.power.rack_watts(r.id) - game.water.inside(r.id)
		kw += w * (1.0 - game.water.door(r.id)) / 1000.0
		want[r.id] = need(w)
		got[r.id] = want[r.id] if p.coolers.is_empty() else 0.0
	var cap := 0.0
	var flows := false
	for c: String in p.coolers:
		var state := cooler(c)
		if state.off or not game.supply.bus(p.id): state.wait = game.rules.cooler_rest / speed
		elif state.wait > 0.0: state.wait -= seconds
		_wear(c, state, seconds)
		cap += cooler_kw(c)
		var flow := cooler_flow(c)
		if flow <= 0.0: continue
		flows = true
		var near := {} # near racks take the most
		var sum := 0.0
		var middle := game.room.cooler_box(p.coolers[c]).get_center()
		for r: Dictionary in racks:
			near[r.id] = want[r.id] / (1.0 + front(r).get_center().distance_squared_to(middle) / 36.0)
			sum += near[r.id]
		if sum > 0.0: for r: String in near: got[r] += flow * near[r] / sum
	if p.coolers:
		var spare := 0.0 # half of what a rack cannot use moves on to the others
		var lack := 0.0
		for r: String in got: if got[r] > want[r]: spare += (got[r] - want[r]) / 2.0
		for r: String in got: if got[r] < want[r]: lack += want[r] - got[r]
		var tile := _floor(p.id)
		for r: String in got:
			if got[r] > want[r]: got[r] -= (got[r] - want[r]) / 2.0
			elif lack > 0.0: got[r] += (want[r] - got[r]) * minf(1.0, spare / lack)
			got[r] = minf(got[r], tile.get(r, 0.0) * game.rules.vent_air) # cold air only comes out of an outlet
	var cold: float = data.places.get(p.id, p.target)
	if not game.rules.heat: cold = p.target
	else:
		var mass := maxf(60.0, p.w * p.h * game.rules.air_mass)
		cold += (kw - game.rules.wall_loss * (cold - outside(p.id))) / mass * speed * seconds
		if cap > 0.0 and cold > p.target: cold = maxf(p.target, cold - cap / mass * speed * seconds)
	data.places[p.id] = clampf(cold, -30.0, MOST)
	var all: float = want.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	var free := minf(1.0, p.w * p.h * game.rules.room_air / all) if all > 0.0 else 1.0 # a few machines in a large room always find enough air
	for r: Dictionary in racks:
		var to := { bottom = cold, top = cold }
		var w: float = want[r.id]
		if game.rules.heat and w > 0.0:
			var air := minf(w, maxf(got[r.id] + w * free, w * (0.62 if flows else 0.45)))
			var again := minf(0.75, maxf(0.0, 1.0 - air / w) + leak(r))
			var mix := cold + again / (1.0 - again) * RISE * (1.0 - game.water.door(r.id))
			to = { bottom = lerpf(cold, mix, 0.55), top = mix + game.power.rack_watts(r.id) / 1000.0 * 0.03 }
		var now: Dictionary = data.racks.get_or_add(r.id, { bottom = cold, top = cold })
		if not game.rules.heat: now.merge(to, true); continue
		now.bottom = _ease(now.bottom, to.bottom, 240.0 / speed, seconds)
		now.top = _ease(now.top, to.top, 240.0 / speed, seconds)

func _machines(seconds: float) -> void:
	var changed := []
	for d: Dictionary in game.devices():
		if not d.rack or game.gear.is_strip(d) or game.kind(d).max <= 0.0: continue
		var to: float = inlet(d)
		var wet := game.water.in_bath(d)
		if game.rules.heat and wet: to = game.water.fluid(d.rack) + 2.0
		elif game.rules.heat and d.on: to = _reads(d) + strain(d)
		var t := _ease(data.temps.get(d.id, to), to, 3.0, seconds)
		data.temps[d.id] = t
		var was: String = data.heat.get(d.id, "")
		var now := ""
		if game.rules.heat and d.on: # in a bath everything cools down together, so the machines start again one after the other
			now = "off" if t > (game.rules.bath_stop if wet else game.rules.stop_at) or (was == "off" and t > (game.rules.bath_again - d.slot * 0.4 if wet else game.rules.again_at)) else "slow" if t > (game.rules.bath_slow if wet else game.rules.slow_at) else ""
		if now == was: continue
		if now: data.heat[d.id] = now
		else: data.heat.erase(d.id)
		changed.append([d.id, now, was])
	if not changed: return
	game.touch("heat")
	for c: Array in changed: if c[1] == "off" or (c[1] == "slow" and c[2] == ""): game.happened.emit("too_hot", { device = c[0], stopped = c[1] == "off" })

func _wear(c: String, state: Dictionary, seconds: float) -> void:
	if game.rules.breakdowns <= 0.0 or not cooler_runs(c): return
	var years: float = game.rules.breakdowns * seconds * game.rules.hours_per_second / game.rules.part_year
	var was: float = state.clog
	state.clog = minf(1.0, state.clog + years / game.rules.filter_years)
	if was < 0.5 and state.clog >= 0.5: game.touch("heat")
	if not state.fan and not state.comp and game.faults.roll() < years * game.rules.cooler_fails: game.faults.start("cooler-fan" if game.faults.roll() < 0.6 else "cooler-compressor", c)

# ---------- what the player does ----------

func switch_cooler(c: String, on: bool) -> Dictionary:
	if not game.room.cooler(c): return Game.no("That is already gone.")
	cooler(c).off = not on
	game.touch("heat")
	return Game.yes()

## How fast fans turn at each of CURVE_AT, for these machines. An empty curve is the one they came with.
func set_curve(ids: Array, to: Array) -> Dictionary:
	if to and not good_curve(to): return Game.no("That is not a fan curve.")
	game.mark()
	for m: String in ids:
		if to and to != CURVE: data.curves[m] = to.duplicate()
		else: data.curves.erase(m)
	game.touch("fans")
	return Game.yes()

## A new belt or compressor.
func repair(c: String) -> Dictionary:
	var s := cooler(c)
	if not s.fan and not s.comp: return Game.no("Nothing is wrong with it.")
	return _service(c, (game.rules.belt_price if s.fan else 0) + (game.rules.compressor_price if s.comp else 0), "Air handler repair", { fan = false, comp = false }, ["cooler-fan", "cooler-compressor"])
func clean(c: String) -> Dictionary: return _service(c, game.rules.filter_price, "Air filter", { clog = 0.0 }, ["filter"])

func _service(c: String, price: float, what: String, change: Dictionary, over: Array) -> Dictionary:
	if not game.room.cooler(c): return Game.no("That is already gone.")
	if not cooler(c).off: return Game.no("Switch it off first.")
	var why := game.money.cannot(price)
	if why: return Game.no(why)
	game.act_as(game.who, func() -> void: # work that is done cannot be undone
		game.money.pay(price, what)
		cooler(c).merge(change, true)
		for f: String in over: game.faults.over(f, c))
	game.touch("heat")
	game.happened.emit("repaired", { what = what })
	return Game.yes()

## A free place for one more air outlet in front of this rack, as column and row. (-1, -1): there is none.
func outlet_spot(id: String) -> Vector2i:
	var r := game.rack(id)
	var place := game.room.get_room(r.get("room", ""))
	if not r or place.coolers.is_empty(): return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var most := 0.02
	for x in int(place.w / RoomPart.TILE): for y in int(place.h / RoomPart.TILE):
		var t := Rect2(x * RoomPart.TILE, y * RoomPart.TILE, RoomPart.TILE, RoomPart.TILE)
		if place.vents.has("%d,%d" % [x, y]) or game.room.racks_in(place.id).any(func(o: Dictionary) -> bool: return game.room.box(o).grow(-0.05).intersects(t)): continue
		var a := _shared(front(r), t)
		if a > most: most = a; best = Vector2i(x, y)
	return best
func add_outlet(id: String) -> Dictionary:
	var at := outlet_spot(id)
	if at.x < 0: return Game.no("There is no place left in front of this rack.")
	game.room.set_vent(at, true, game.rack(id).room)
	return Game.yes()
func move_outlet(place: String, from: Vector2i, to: Vector2i) -> Dictionary:
	var r := game.room.get_room(place)
	if r.vents.has("%d,%d" % [to.x, to.y]): return Game.no("There is an outlet already.")
	if to.x < 0 or to.y < 0 or (to.x + 1) * RoomPart.TILE > r.w + 0.01 or (to.y + 1) * RoomPart.TILE > r.h + 0.01: return Game.no("It does not fit there.")
	game.mark()
	r.vents.erase("%d,%d" % [from.x, from.y])
	r.vents["%d,%d" % [to.x, to.y]] = true
	game.touch("floor")
	return Game.yes()

# ---------- what the player is told ----------

func alerts() -> Array:
	var out := []
	for p: Dictionary in game.room.rooms():
		for c: String in p.coolers:
			var s := cooler(c)
			var name: String = p.coolers[c].name
			var level := 2 if p.coolers.keys().any(func(o: String) -> bool: return o != c and cooler_kw(o) > 0.0) else 1
			var more := { place = p.id }
			if s.fan: out.append(AlertsPart.say("fan " + c, level, c, "The fan of %s stopped" % name, "Switch it off, then fit a new belt.", more))
			if s.comp: out.append(AlertsPart.say("comp " + c, level, c, "%s blows warm air" % name, "Switch it off, then repair the compressor.", more))
			if s.clog >= 0.5: out.append(AlertsPart.say("filter " + c, 3, c, "The filter of %s is clogged" % name, "Switch it off, then clean the filter.", more))
			if s.off: out.append(AlertsPart.say("off " + c, 3, c, "%s is switched off" % name, "Switch it back on when you are done.", more))
		for r: Dictionary in game.room.racks_in(p.id):
			if rack(r.id).top <= game.rules.warm_at or game.power.rack_watts(r.id) <= 0.0: continue
			var fix := "Close the gaps with blanking panels."
			if p.coolers.is_empty(): fix = "This place has no cooling. Run less here, or move to a place that has it."
			elif not p.coolers.keys().any(func(c: String) -> bool: return cooler_kw(c) > 0.0): fix = "No air handler is cooling this place."
			elif tiles(r.id) * game.rules.vent_air < need(game.power.rack_watts(r.id)) * 0.9: fix = "Hang an air outlet in front of it."
			elif breath(r) > 0.05: fix = "It takes in the warm air of the rack in front of it."
			out.append(AlertsPart.say("warm " + r.id, 2, r.id, "It is %d degrees at the top of %s" % [roundi(rack(r.id).top), r.name], fix, { place = p.id, rack = r.id }))
	if game.faults.on("heatwave"): out.append(AlertsPart.say("heatwave", 3, "", "A heatwave outside", "The air handlers can take away less heat until it passes."))
	for m: String in data.heat:
		var d := game.device(m)
		if not d or not d.on: continue
		var more := { rack = d.rack, place = game.rack(d.rack).get("room", "") }
		var fix := "Cool the liquid it lies in." if game.water.in_bath(d) else "Its fans turn too slowly. Give them a faster curve." if strain(d) > 5.0 else "Cool the front of the rack."
		if data.heat[m] == "off": out.append(AlertsPart.say("hot " + m, 1, m, d.name + " switched itself off because of heat", fix + " It starts again by itself.", more))
		else: out.append(AlertsPart.say("hot " + m, 2, m, d.name + " is slowed down by heat", fix, more))
	return out

## Why a machine stopped, for "What went wrong".
func _story(d: Dictionary) -> Dictionary:
	if not shut(d.id): return {}
	var story := game.part("story")
	var because := []
	var place: String = game.rack(d.rack).get("room", "")
	for c: String in game.room.get_room(place).get("coolers", {}):
		var s := cooler(c)
		for part: Array in [["fan", "The fan of ", "stopped"], ["comp", "The compressor of ", "stopped"], ["off", "", "was switched off"]]:
			var key := "cooler %s %s" % [part[0], c]
			if s[part[0]]: because.append(story.known(key, func() -> int: return story.note(key, "cooler", part[1] + game.room.cooler(c).name, part[2], { group = "air handlers", at = { on = "cooler", id = c }, own = part[0] == "off" })))
			else: story.clear(key)
	if not because and game.hardware.dead_fans(d) > 0.4: because = [story.note("fans " + d.id, "fans", "The fans of " + d.name, "stopped", { at = { on = "machine", id = d.id } })]
	return { sort = "hot", one = "got too hot and switched itself off", many = "got too hot and switched themselves off", because = because, tip = "Keep room to spare: one air handler more than you need." }
