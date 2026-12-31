class_name SupplyPart extends Part
## Where the electricity of each place comes from: the grid, generators, and a set of batteries behind each feed.
## A place is a room id, "p1". A feed is "p1:A". The air handlers hang on the grid and the generators, never on batteries.

const NAMES := ["No batteries", "Small batteries", "Medium batteries", "Large batteries"]
const PLACES := { closet = { battery = 0.0, generators = 0, most = 0 }, room = { battery = 0.6, generators = 0, most = 2 } } ## what a new place comes with, and how many generators fit

func order() -> int: return 8

func rules() -> Dictionary:
	return {
		physics_speed = 5.0, ## heat, batteries and fuel run this many times faster than in life
		grid_cuts = 0.0, ## power cuts in 1,000 game hours
		grid_cut_least = 40.0, grid_cut_most = 160.0, ## seconds one lasts
		start_battery_kw = -1.0, ## what a set of batteries in a new place keeps up. -1: as the place says
		start_generators = -1, ## generators in a new place. -1: as the place says
		battery_minutes = 5.0, ## how long a set keeps up the load it is made for
		battery_kw = [0.0, 0.6, 1.8, 4.5], ## the sizes in the shop
		battery_price = [0, 900, 1800, 4200],
		battery_new_share = 0.5, ## new cells in the same cabinet, as a share of its price
		generator_kw = 8.0,
		generator_price = 6500,
		generator_seconds = 9.0, ## from the grid failing until it carries the place
		generator_fails = 0.0, ## chance that it does not start by itself
		generator_minutes = 120.0, ## one tank
		generator_repair_price = 350,
		tank_price = 320,
		ups_repair_price = 400,
		cooling_power = 0.29, ## what cooling asks for every watt the machines use
	}

func choices() -> Dictionary:
	return {
		grid_cuts = { group = "Trouble", name = "The grid fails by itself", options = [[0.0, "never"], [1.0, "now and then"], [6.0, "often"]] },
		generator_fails = { group = "Trouble", name = "Generators do not start", options = [[0.0, "never"], [0.1, "one time in ten"], [0.35, "one time in three"]] },
		battery_minutes = { group = "Power", name = "Batteries last", options = [[2.5, "half as long"], [5.0, "as usual"], [15.0, "three times as long"]] },
	}

func fresh() -> Dictionary: return { places = {}, cut = 0.0 } ## cut: seconds until the grid is back, for a cut that came by itself

## Batteries that carry a feed beep, faster when they are nearly empty. A generator rumbles.
func _sounds() -> Array:
	var out := []
	for r: Dictionary in game.room.rooms():
		for f: String in r.feeds.map(func(s: String) -> String: return "%s:%s" % [r.id, s]):
			if (not bus(r.id) or short(r.id) > 0.0) and feed(f).kw > 0.0 and feed(f).batt > 0.0 and game.power.feed_watts(f) > 0.0: out.append({ sort = "battery_low" if feed(f).batt < 0.25 else "battery", id = f, level = 1.0, room = r.id })
		for i in generators(r.id).size(): if generators(r.id)[i].state == "on": out.append({ sort = "generator", id = "%s:%d" % [r.id, i], level = 1.0, room = r.id })
	return out

func _new_feed(kw: float) -> Dictionary: return { kw = kw, batt = 1.0, health = 1.0, bad = false }
func _new_generator(kw: float) -> Dictionary: return { kw = kw, state = "idle", t = 0.0, fuel = 1.0, bad = false, hand = false } ## idle crank on stuck

func begin() -> void:
	var places := func() -> Array: return [""] + game.room.rooms().map(func(r: Dictionary) -> String: return r.id)
	game.faults.add("grid", func(p: String) -> bool: return p == "" or not game.room.get_room(p).is_empty(), func(_p: String) -> void: data.cut = 0.0,
		{ title = "The grid fails", group = "power", on = "place", targets = places })
	game.faults.add("ups", func(f: String) -> bool: return _change(f, "bad", true), func(f: String) -> void: _change(f, "bad", false), { title = "A battery cabinet fails", group = "power", on = "feed", targets = func() -> Array: return game.power.feeds() })
	game.faults.add("battery", func(f: String, strength: float) -> bool: return _change(f, "health", 1.0 - 0.9 * maxf(0.6, strength)), func(f: String) -> void: _change(f, "health", 1.0), { title = "Batteries are worn out", group = "power", on = "feed", targets = func() -> Array: return game.power.feeds() })
	game.faults.add("generator", _break_generator, func(t: String) -> void: _heal(_generator(t)), { title = "A generator does not start", group = "power", on = "generator", targets = func() -> Array:
		var out := []
		for r: Dictionary in game.room.rooms(): for i in generators(r.id).size(): out.append("%s:%d" % [r.id, i])
		return out })
	var noise := game.part("noise")
	if noise: noise.source("batteries", _sounds)
	var story := game.part("story")
	if story and story.has_method("explain"): story.explain("feed", _story)

func loaded() -> void:
	for p in data.places.keys():
		var given: Variant = data.places[p]
		if not (p is String and given is Dictionary and game.room.data.rooms.has(p)): data.places.erase(p); continue
		var x: Dictionary = Game.fill(given, { feeds = {}, gens = [], short = 0.0 })
		x.short = clampf(x.short, 0.0, 1.0) if is_finite(x.short) else 0.0
		for f in x.feeds.keys():
			if not (f is String and x.feeds[f] is Dictionary): x.feeds.erase(f); continue
			var b := Game.fill(x.feeds[f], _new_feed(0.0))
			for k in ["batt", "health"]: b[k] = clampf(b[k], 0.0, 1.0) if is_finite(b[k]) else 1.0
			b.kw = clampf(b.kw, 0.0, 10000.0) if is_finite(b.kw) else 0.6
			x.feeds[f] = b
		x.gens = x.gens.filter(func(g: Variant) -> bool: return g is Dictionary).slice(0, 12).map(func(g: Dictionary) -> Dictionary:
			var o := Game.fill(g, _new_generator(game.rules.generator_kw))
			if o.state not in ["idle", "crank", "on", "stuck"]: o.state = "idle"
			for k in ["kw", "t", "fuel"]: if not is_finite(o[k]) or o[k] < 0.0: o[k] = _new_generator(game.rules.generator_kw)[k]
			return o)
		data.places[p] = x
	if not is_finite(data.cut): data.cut = 0.0

## Buying and selling can be taken back. What was used or broken in the meantime stays so.
func undone(was: Dictionary) -> void:
	data.cut = was.cut
	for p: String in data.places:
		if not was.places.has(p): continue
		var now: Dictionary = data.places[p]
		var old: Dictionary = was.places[p]
		now.short = old.short
		for f: String in now.feeds: if old.feeds.has(f): for k in ["batt", "health", "bad"]: now.feeds[f][k] = old.feeds[f][k]
		for i in mini(now.gens.size(), old.gens.size()): for k in ["state", "t", "fuel", "bad", "hand"]: now.gens[i][k] = old.gens[i][k]

# ---------- questions ----------

func place(p: String) -> Dictionary: ## { feeds, gens, short }
	if not data.places.has(p):
		var sort: Dictionary = PLACES.get(game.room.get_room(p).get("sort", ""), PLACES.room)
		var n: int = game.rules.start_generators if game.rules.start_generators >= 0 else sort.generators
		data.places[p] = { feeds = {}, gens = range(mini(n, 12)).map(func(_i: int) -> Dictionary: return _new_generator(game.rules.generator_kw)), short = 0.0 }
	return data.places[p]
## The batteries of a feed: { kw, batt, health, bad }. kw: the load they are made for, 0 means there are none. batt: 1 is full.
func feed(f: String) -> Dictionary:
	var p := place(f.get_slice(":", 0))
	var side := f.get_slice(":", 1)
	if not p.feeds.has(side):
		var kw: float = game.rules.start_battery_kw
		p.feeds[side] = _new_feed(kw if kw >= 0.0 else PLACES.get(game.room.get_room(f.get_slice(":", 0)).get("sort", ""), PLACES.room).battery)
	return p.feeds[side]
func generators(p: String) -> Array: return place(p).gens
func _generator(t: String) -> Dictionary: ## "p1:0"
	var i := t.get_slice(":", 1).to_int()
	return generators(t.get_slice(":", 0))[i] if game.room.data.rooms.has(t.get_slice(":", 0)) and t.get_slice(":", 1).is_valid_int() and i >= 0 and i < generators(t.get_slice(":", 0)).size() else {}
## How many generators fit in this place.
func most(p: String) -> int: return maxi(game.room.get_room(p).get("generators", PLACES.get(game.room.get_room(p).get("sort", ""), PLACES.room).most), generators(p).size())

## Is this an id of something in a power room? "p1" the place, "p1:A" a feed, "p1:0" a generator, "p1:new" the space for one.
func knows(t: String) -> bool:
	var r: Dictionary = game.room.data.rooms.get(t.get_slice(":", 0), {})
	if not r: return false
	var what := t.get_slice(":", 1) if ":" in t else ""
	return what == "" or what in r.feeds or not _generator(t).is_empty() or (what == "new" and generators(r.id).size() < most(r.id))

func grid_up(p: String) -> bool: return not game.faults.on("grid") and not game.faults.on("grid", p)
## Is there power before the batteries: from the grid or from a generator?
func bus(p: String) -> bool: return grid_up(p) or generators(p).any(func(g: Dictionary) -> bool: return g.state == "on")
## The share of what is asked that the running generators cannot carry. The batteries give it, as long as they last.
func short(p: String) -> float: return 0.0 if grid_up(p) else place(p).short
## Does this feed carry voltage, as far as the grid, generators and batteries go?
func feed_on(f: String) -> bool:
	if feed(f).bad: return false
	var p := f.get_slice(":", 0)
	return (bus(p) and short(p) <= 0.0) or (feed(f).kw > 0.0 and feed(f).batt > 0.0)
## Kilowatts this place asks for: everything that is switched on, and the cooling that goes with it.
func ask(p: String) -> float: return game.power.wanted(p) / 1000.0 * (1.0 + cooling(p)) + 0.2
## What cooling adds here for every watt of the machines. Without an air handler that is switched on it is nothing.
## Heat that goes into water costs far less to get rid of.
func cooling(p: String) -> float:
	var air: float = game.rules.cooling_power if game.room.get_room(p).coolers.keys().any(func(c: String) -> bool: return not game.air.cooler(c).off) else 0.0
	var wet := game.water.share(p)
	return lerpf(air, game.water.effort(p), wet) if wet > 0.0 else air

## Seconds these batteries last with the load of now. INF without a load on them.
func seconds_left(f: String) -> float:
	var b := feed(f)
	var used := short(f.get_slice(":", 0)) if bus(f.get_slice(":", 0)) else 1.0
	return b.batt * _life(b.kw, f) * b.health / used if used > 0.0 else INF
func _life(kw: float, f: String) -> float: # a lighter load gets more out of a battery
	if kw <= 0.0: return 0.0
	return game.rules.battery_minutes * 60.0 / game.rules.physics_speed * pow(kw / maxf(game.power.feed_watts(f) / 1000.0, kw * 0.02), 1.15)

## The next size in the shop: { kw, price, name, seconds }, or {} when this is the biggest.
func next_battery(f: String) -> Dictionary:
	for i in game.rules.battery_kw.size():
		var kw := float(game.rules.battery_kw[i])
		if kw > feed(f).kw: return { kw = kw, price = _battery_price(kw), name = NAMES[mini(i, NAMES.size() - 1)], seconds = _life(kw, f) }
	return {}
func _battery_price(kw: float) -> float:
	var price := 0.0
	for i in game.rules.battery_kw.size(): if i < game.rules.battery_price.size() and float(game.rules.battery_kw[i]) <= kw: price = float(game.rules.battery_price[i])
	return price
func battery_name(f: String) -> String:
	var n := 0
	for i in game.rules.battery_kw.size(): if float(game.rules.battery_kw[i]) <= feed(f).kw: n = i
	return NAMES[mini(n, NAMES.size() - 1)]

## A power room that fits any load, for rescues, the sandbox and tests.
func full(p: String) -> void:
	for side: String in game.room.get_room(p).feeds: place(p).feeds[side] = _new_feed(maxf(12.0, game.room.racks_in(p).size() * 8.0))
	place(p).gens = [_new_generator(1000.0), _new_generator(1000.0)]
	game.touch("supply")

# ---------- the clock ----------

func tick(_hours: float, seconds: float) -> void:
	if data.cut > 0.0:
		data.cut -= seconds
		if data.cut <= 0.0: game.faults.stop("grid")
	elif game.rules.grid_cuts > 0.0 and each_second() and not game.faults.on("grid") and game.faults.roll() < game.rules.grid_cuts / 1000.0 * game.rules.hours_per_second:
		game.faults.start("grid")
		data.cut = lerpf(game.rules.grid_cut_least, game.rules.grid_cut_most, game.faults.roll())
	for r: Dictionary in game.room.rooms(): _run(r, seconds)

func _run(r: Dictionary, seconds: float) -> void:
	var p: String = r.id
	var x := place(p)
	var grid := grid_up(p)
	for i in x.gens.size(): _turn("%s:%d" % [p, i], x.gens[i], grid, seconds)
	var speed: float = game.rules.physics_speed
	var before: bool = x.short > 0.0
	x.short = 0.0
	if not grid:
		var carry := 0.0
		for g: Dictionary in x.gens: if g.state == "on": carry += g.kw
		if carry > 0.0: x.short = maxf(0.0, 1.0 - carry / ask(p))
	if before != (x.short > 0.0): game.touch("supply")
	var fed: bool = bus(p) and x.short <= 0.0
	for side: String in r.feeds:
		var b := feed("%s:%s" % [p, side])
		if fed:
			if b.batt < 1.0: b.batt = minf(1.0, b.batt + seconds * speed / 1200.0)
		elif b.batt > 0.0 and b.kw > 0.0 and not b.bad:
			b.batt = maxf(0.0, b.batt - seconds * (x.short if x.short > 0.0 else 1.0) / maxf(_life(b.kw, "%s:%s" % [p, side]) * b.health, 0.1))
			if b.batt <= 0.0:
				game.touch("supply")
				game.happened.emit("battery_empty", { feed = "%s:%s" % [p, side] })

func _turn(t: String, g: Dictionary, grid: bool, seconds: float) -> void:
	g.t += seconds
	if grid:
		if g.state == "idle": return
		if g.state != "stuck" or not g.bad:
			g.state = "idle"
			game.touch("supply")
	elif g.state == "idle" and g.fuel > 0.0:
		g.merge({ state = "crank", t = 0.0, hand = false }, true)
		game.touch("supply")
	elif g.state == "crank" and g.t >= game.rules.generator_seconds:
		var fails: bool = g.bad or (not g.hand and game.rules.generator_fails > 0.0 and game.faults.roll() < game.rules.generator_fails)
		g.state = "stuck" if fails else "on"
		game.touch("supply")
		game.happened.emit("generator_stuck" if fails else "generator_on", { generator = t })
	elif g.state == "on":
		g.fuel = maxf(0.0, g.fuel - seconds * game.rules.physics_speed / (game.rules.generator_minutes * 60.0))
		if g.fuel <= 0.0:
			g.state = "idle"
			game.touch("supply")
			game.happened.emit("generator_empty", { generator = t })

# ---------- what the player does ----------

func buy_battery(f: String) -> Dictionary:
	var next := next_battery(f)
	if not next: return Game.no("These are the biggest there are.")
	if not grid_up(f.get_slice(":", 0)): return Game.no("The batteries are carrying the place. Wait for the grid.")
	var why := game.lock_reason("battery:%d" % game.rules.battery_kw.find(next.kw))
	if not why: why = game.money.cannot(next.price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(next.price, next.name)
	feed(f).merge(_new_feed(next.kw), true)
	game.touch("supply")
	game.happened.emit("battery_fitted", { feed = f })
	return Game.yes()

func buy_generator(p: String) -> Dictionary:
	if generators(p).size() >= most(p): return Game.no("There is no space for a generator here." if most(p) == 0 else "There is no space for another one.")
	var why := game.lock_reason("generator")
	if not why: why = game.money.cannot(game.rules.generator_price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(game.rules.generator_price, "Generator")
	generators(p).append(_new_generator(game.rules.generator_kw))
	game.touch("supply")
	game.happened.emit("generator_fitted", { generator = "%s:%d" % [p, generators(p).size() - 1] })
	return Game.yes()

func sell_generator(p: String, i: int) -> Dictionary:
	if not _generator("%s:%d" % [p, i]): return Game.no("That is already gone.")
	if not grid_up(p): return Game.no("It is carrying the place. Wait for the grid.")
	game.mark()
	for k in range(i, generators(p).size()): game.faults.over("generator", "%s:%d" % [p, k])
	generators(p).remove_at(i)
	game.money.refund(game.rules.generator_price / 2)
	game.touch("supply")
	return Game.yes()

func start_generator(p: String, i: int) -> Dictionary:
	var g := _generator("%s:%d" % [p, i])
	if not g: return Game.no("That is already gone.")
	if g.state in ["on", "crank"]: return Game.no("It is already running.")
	if g.bad: return Game.no("It needs a new starter first.")
	if g.fuel <= 0.0: return Game.no("The tank is empty.")
	if grid_up(p): return Game.no("Not needed while the grid is up.")
	g.merge({ state = "crank", t = 0.0, hand = true }, true)
	game.touch("supply")
	return Game.yes()

func refuel(p: String, i: int) -> Dictionary:
	var g := _generator("%s:%d" % [p, i])
	if not g: return Game.no("That is already gone.")
	return _for_good(game.rules.tank_price * (1.0 - g.fuel), "Fuel", func() -> void: _generator("%s:%d" % [p, i]).fuel = 1.0)

func repair_generator(p: String, i: int) -> Dictionary:
	var g := _generator("%s:%d" % [p, i])
	if not g or not g.bad: return Game.no("Nothing is wrong with it.")
	return _for_good(game.rules.generator_repair_price, "Starter for a generator", func() -> void:
		_heal(_generator("%s:%d" % [p, i]))
		game.faults.over("generator", "%s:%d" % [p, i]))

func repair_ups(f: String) -> Dictionary:
	if not feed(f).bad: return Game.no("Nothing is wrong with it.")
	return _for_good(game.rules.ups_repair_price, "Power module", func() -> void:
		feed(f).bad = false
		game.faults.over("ups", f))

func new_cells(f: String) -> Dictionary:
	if feed(f).kw <= 0.0: return Game.no("There are no batteries on this feed.")
	if not grid_up(f.get_slice(":", 0)): return Game.no("The batteries are carrying the place. Wait for the grid.")
	return _for_good(new_cells_price(f), "Battery cells", func() -> void:
		feed(f).merge({ health = 1.0, batt = 0.5 }, true)
		game.faults.over("battery", f))
func new_cells_price(f: String) -> float: return _battery_price(feed(f).kw) * game.rules.battery_new_share

## Fuel and repairs are used up, so undo does not give them back, nor the money.
func _for_good(price: float, what: String, work: Callable) -> Dictionary:
	var why := game.money.cannot(price)
	if why: return Game.no(why)
	game.act_as(game.who, func() -> void:
		game.money.pay(price, what)
		work.call())
	game.touch("supply")
	game.happened.emit("repaired", { what = what })
	return Game.yes()

func _change(f: String, key: String, value: Variant) -> bool:
	if f not in game.power.feeds(): return false
	if feed(f).kw <= 0.0 and value is float and value < 1.0: return false # no batteries to wear out
	feed(f)[key] = value
	return true
func _break_generator(t: String) -> bool:
	var g := _generator(t)
	if not g: return false
	g.bad = true
	if g.state == "on": g.state = "stuck"
	return true
func _heal(g: Dictionary) -> void:
	if not g: return
	g.bad = false
	if g.state == "stuck": g.merge({ state = "idle", t = 0.0 }, true)
	if g.state == "idle": g.hand = true

# ---------- what the player is told ----------

func alerts() -> Array:
	var out := []
	for r: Dictionary in game.room.rooms():
		var p: String = r.id
		var more := { place = p }
		var sides: Array = r.feeds.map(func(s: String) -> String: return "%s:%s" % [p, s])
		if not grid_up(p):
			var timed: Dictionary = more.merged({ seconds = sides.map(seconds_left).min() if sides else 0.0 })
			if short(p) > 0.0: out.append(AlertsPart.say("grid", 1, p, "Too much for the generators", "The batteries fill the gap. " + ("Buy another generator or switch machines off." if generators(p).size() < most(p) else "Switch machines off."), timed))
			elif bus(p): out.append(AlertsPart.say("grid", 2, p, "Running on generators", "The grid is out. Keep an eye on the fuel.", more))
			elif sides.any(feed_on): out.append(AlertsPart.say("grid", 1, p, "Running on batteries", "The grid is out. Get a generator running before they are empty." if generators(p) else "The grid is out, and there is no generator to take over.", timed))
			else: out.append(AlertsPart.say("grid", 1, p, "The grid is out", "Machines start again when it is back." if not generators(p) else "Get a generator running.", more))
		for i in generators(p).size():
			var g: Dictionary = generators(p)[i]
			var t := "%s:%d" % [p, i]
			if g.bad: out.append(AlertsPart.say("generator " + t, 2 if bus(p) else 1, t, "Generator %d is broken" % (i + 1), "Fit a new starter.", more))
			elif g.state == "stuck": out.append(AlertsPart.say("generator " + t, 2 if bus(p) else 1, t, "Generator %d did not start" % (i + 1), "Start it by hand.", more))
			if g.fuel < 0.25: out.append(AlertsPart.say("fuel " + t, 2, t, "Generator %d is low on fuel" % (i + 1), "Fill the tank.", more))
		for f: String in sides:
			if feed(f).bad: out.append(AlertsPart.say("ups " + f, 2, f, "The battery cabinet of feed %s failed" % f.get_slice(":", 1), "Replace its power module.", more))
			if feed(f).health < 0.5: out.append(AlertsPart.say("cells " + f, 3, f, "The batteries of feed %s are worn out" % f.get_slice(":", 1), "Fit new cells while the grid is up.", more))
	return out

## Why a feed has no power, for "What went wrong".
func _story(f: String) -> Array:
	var story := game.part("story")
	var p := f.get_slice(":", 0)
	var side := f.get_slice(":", 1)
	if game.power.data.down.has(f) or feed_on(f): return []
	if feed(f).bad: return [story.known("ups " + f, func() -> int: return story.note("ups " + f, "ups", "The battery cabinet of feed " + side, "failed", { group = "battery cabinets", at = { on = "feed", id = f } }))]
	if feed(f).kw <= 0.0 and game.faults.on("grid"): return [] # the plain story will do
	var key := "grid" if game.faults.on("grid") else "grid " + p
	var grid: int = story.known(key, func() -> int: return story.note(key, "grid", "The grid", "failed", { at = { on = "grid" } }))
	if feed(f).kw <= 0.0: return [grid]
	return [story.known("empty " + f, func() -> int: return story.note("empty " + f, "empty", "The batteries of feed " + side, "ran out",
		{ group = "sets of batteries", at = { on = "feed", id = f }, because = [grid], tip = "Batteries buy time. A generator carries on after them." }))]
