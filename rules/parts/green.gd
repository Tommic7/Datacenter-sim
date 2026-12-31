class_name GreenPart extends Part
## Electricity the player makes, keeps for the night and sells, and the meter that counts it all by the hour.
## None of it can cause an outage: what is missing always comes from the grid, and when the grid is out it simply rests.
## A place is "p1". A thing outside is "p1:sun", "p1:wind", "p1:water", "p1:store" or "p1:homes".

const SORTS := {
	sun = { name = "Solar panels", one = "a row of panels", about = "Four panels on the roof. They make the most around noon and nothing at night." },
	wind = { name = "Wind turbines", one = "a turbine", about = "Turns day and night, but only as hard as the wind blows." },
	water = { name = "Water wheel", one = "a wheel", about = "The stream never stops. It makes a little, all day and all night." },
	store = { name = "Night battery", one = "a cabinet", about = "Keeps what is left over by day and gives it back after dark. It is only for the bill; the batteries in the power room are for outages." },
	homes = { name = "Heat for homes", one = "the pipe", about = "Pipes the warm air of your machines to the houses down the road. They pay a little for it." },
}
const ROOM := { closet = { sun = 2, wind = 0, water = 0, store = 1, homes = 0 }, room = { sun = 12, wind = 2, water = 1, store = 4, homes = 1 } } ## how many fit
const DAY := 24

func order() -> int: return 9

func rules() -> Dictionary:
	return {
		green_kw = { sun = 1.7, wind = 5.0, water = 1.2 }, ## the most one of each makes
		green_price = { sun = 1400, wind = 9500, water = 5200, store = 3600, homes = 4800 },
		store_kwh = 10.0, ## one cabinet
		store_kw = 4.0, ## how fast one fills and empties
		store_loss = 0.08, ## what is lost on the way in
		price_by_hour = true, ## false: a kWh costs the same day and night
		sell_share = 0.45, ## what the grid pays for a kWh, as a share of what it asks
		heat_price = 0.05, ## what the homes pay for one kWh of heat
		clouds = 0.5, ## how much the weather matters: 0 is always clear with a steady wind
	}

func choices() -> Dictionary:
	return {
		price_by_hour = { group = "Power", name = "Electricity costs more at busy hours", about = "Off: the same price day and night." },
		sell_share = { group = "Power", name = "Power you sell back is worth", options = [[0.0, "nothing"], [0.45, "about half"], [1.0, "the full price"]] },
		clouds = { group = "Power", name = "Weather for sun and wind", options = [[0.0, "always good"], [0.5, "mild"], [1.0, "changing"]] },
	}

func fresh() -> Dictionary:
	return {
		places = {}, ## place -> { sun, wind, water, store, homes, kwh, night }. night: true also fills the battery when power is cheap
		hours = [], ## the last day, hour by hour: { hour, used, made, bought, sold, cost }
		sold = 0.0, ## euro, ever
		heat = 0.0, ## euro from the homes, ever
	}

static func _new_place() -> Dictionary: return { sun = 0, wind = 0, water = 0, store = 0, homes = 0, kwh = 0.0, night = false }
static func _new_hour(h: int) -> Dictionary: return { hour = h, used = 0.0, made = 0.0, bought = 0.0, sold = 0.0, cost = 0.0 }

func loaded() -> void:
	for p in data.places.keys():
		if not (p is String and data.places[p] is Dictionary and game.room.data.rooms.has(p)): data.places.erase(p); continue
		var x := Game.fill(data.places[p], _new_place())
		for s: String in SORTS: x[s] = clampi(x[s], 0, 1000)
		x.kwh = clampf(x.kwh, 0.0, x.store * game.rules.store_kwh) if is_finite(x.kwh) else 0.0
		data.places[p] = x
	data.hours = data.hours.filter(func(h: Variant) -> bool: return h is Dictionary).slice(-DAY).map(func(h: Dictionary) -> Dictionary:
		var o := Game.fill(h, _new_hour(0))
		for k: String in ["used", "made", "bought", "sold", "cost"]: if not is_finite(o[k]): o[k] = 0.0
		return o)
	for k: String in ["sold", "heat"]: if not is_finite(data[k]): data[k] = 0.0

## Undo takes back what was bought, not the hours that went by.
func undone(was: Dictionary) -> void:
	for k: String in ["hours", "sold", "heat"]: data[k] = was[k]
	for p: String in data.places: if was.places.has(p): data.places[p].kwh = minf(was.places[p].kwh, most_kwh(p))

# ---------- questions ----------

func knows(t: String) -> bool: return ":" in t and SORTS.has(t.get_slice(":", 1)) and game.room.data.rooms.has(t.get_slice(":", 0))
func place(p: String) -> Dictionary: return data.places.get_or_add(p, _new_place())
func count(t: String) -> int: return place(t.get_slice(":", 0))[t.get_slice(":", 1)]
## How many of this fit here. A room may say so itself: green = { sun = 40 }.
func most(t: String) -> int:
	var r := game.room.get_room(t.get_slice(":", 0))
	var sort := t.get_slice(":", 1)
	return maxi(r.get("green", {}).get(sort, ROOM.get(r.get("sort", ""), ROOM.room)[sort]), count(t))
func most_kwh(p: String) -> float: return place(p).store * game.rules.store_kwh

func hour() -> float: return fposmod(game.state.hours, DAY)
## How high the sun stands: 0 at night, 1 at noon.
static func daylight(h: float) -> float: return maxf(0.0, sin((h - 6.0) / 12.0 * PI))
## Soft weather that is the same every time for the same hour: 0 to 1.
static func _drift(h: float, slow: float, seed: float) -> float:
	var x := h / slow
	var a := floorf(x)
	var dice := func(n: float) -> float: return fposmod(sin(n * 91.7 + seed) * 43758.5453, 1.0)
	return lerpf(dice.call(a), dice.call(a + 1.0), smoothstep(0.0, 1.0, x - a))
## Clouds, 0 to 1.
func cloud(h := -1.0) -> float: return _drift(game.state.hours if h < 0.0 else h, 9.0, 3.1) * game.rules.clouds
## Wind, 0 to 1.
func wind(h := -1.0) -> float: return lerpf(0.72, 0.15 + 0.85 * _drift(game.state.hours if h < 0.0 else h, 7.0, 8.7), game.rules.clouds)

func rules_kw(sort: String) -> float: return float(game.rules.green_kw[sort])
## Kilowatts one sort makes now.
func makes(t: String) -> float:
	var n := count(t)
	match t.get_slice(":", 1):
		"sun": return n * game.rules.green_kw.sun * daylight(hour()) * (1.0 - 0.75 * cloud())
		"wind": return n * game.rules.green_kw.wind * pow(wind(), 3.0)
		"water": return n * float(game.rules.green_kw.water)
	return 0.0
func made(p: String) -> float: return makes(p + ":sun") + makes(p + ":wind") + makes(p + ":water")
## What the machines and their cooling take from the grid side: nothing while batteries or generators carry the place.
func used(p: String) -> float:
	if not game.supply.grid_up(p): return 0.0
	var kw := 0.0
	for f: String in game.room.get_room(p).feeds: kw += game.power.feed_watts("%s:%s" % [p, f]) / 1000.0
	return kw * (1.0 + game.supply.cooling(p))

## Euro for one kWh at this hour of the day. Cheap at night, dear in the morning and the evening. The day's average is the rule energy_price.
func price(h := -1.0) -> float:
	var at := hour() if h < 0.0 else fposmod(h, DAY)
	if not game.rules.price_by_hour: return game.rules.energy_price
	return game.rules.energy_price * (1.0 + 0.55 * exp(-pow((at - 8.0) / 2.0, 2.0)) + 0.8 * exp(-pow((at - 19.0) / 2.4, 2.0)) - 0.3 * exp(-pow((at - 13.5) / 2.2, 2.0)) - 0.42 * exp(-pow((at - 2.5) / 3.0, 2.0)) - 0.0917)
func sell_price(h := -1.0) -> float: return price(h) * game.rules.sell_share

## What happens between the place, its battery and the grid now, in kW: { used, made, store (+ fills, - gives), buy, sell }.
func flow(p: String) -> Dictionary:
	var x := place(p)
	var out := { used = used(p), made = made(p), store = 0.0, buy = 0.0, sell = 0.0 }
	if not game.supply.grid_up(p): out.made = 0.0; return out
	var over: float = out.made - out.used
	var fast: float = x.store * game.rules.store_kw
	var cheap: bool = x.night and price() < game.rules.energy_price * 0.8
	if over > 0.0 or cheap: out.store = minf(fast if cheap else over, fast) if x.kwh < most_kwh(p) - 0.001 else 0.0
	elif x.kwh > 0.001 and not (x.night and price() < game.rules.energy_price * 1.1): out.store = -minf(-over, fast)
	over -= out.store
	out.buy = maxf(0.0, -over)
	out.sell = maxf(0.0, over)
	return out
## Euro an hour at this moment. Below zero: it earns.
func cost_now() -> float:
	var n := 0.0
	for r: Dictionary in game.room.rooms():
		var f := flow(r.id)
		n += f.buy * price() - f.sell * sell_price() - heat_now(r.id) * heat_worth(r.id) * game.rules.heat_price
	return n
## Heat that goes to the homes, kW.
func heat_worth(p: String) -> float: return 1.0 + game.water.share(p) * clampf((game.water.degrees(p) - 20.0) / 15.0, 0.0, 1.0) ## warm water heats a house better than warm air
func heat_now(p: String) -> float: return used(p) * 0.85 if place(p).homes > 0 else 0.0

## Hour by hour, with the hour that is going on last.
func hours() -> Array: return data.hours
func today(key: String) -> float: return data.hours.reduce(func(n: float, h: Dictionary) -> float: return n + h[key], 0.0)

# ---------- the clock ----------

## Count what went through the meter. Money asks this every tick, and pays what it returns.
func settle(hours: float) -> float:
	var h := int(hour())
	if data.hours.is_empty() or data.hours[-1].hour != h:
		data.hours.append(_new_hour(h))
		if data.hours.size() > DAY: data.hours.remove_at(0)
	var now: Dictionary = data.hours[-1]
	var all := 0.0
	for r: Dictionary in game.room.rooms():
		var f := flow(r.id)
		var x := place(r.id)
		if f.store != 0.0: x.kwh = clampf(x.kwh + f.store * hours * ((1.0 - game.rules.store_loss) if f.store > 0.0 else 1.0), 0.0, most_kwh(r.id))
		var heat: float = heat_now(r.id) * heat_worth(r.id) * hours * game.rules.heat_price
		var sold: float = f.sell * hours * sell_price()
		var cost: float = f.buy * hours * price() - sold - heat
		for k: String in ["used", "made"]: now[k] += f[k] * hours
		now.bought += f.buy * hours
		now.sold += f.sell * hours
		now.cost += cost
		data.sold += sold
		data.heat += heat
		all += cost
	return all

# ---------- what the player does ----------

func price_of(sort: String) -> float: return float(game.rules.green_price[sort])
func why_not(t: String) -> String:
	if not knows(t): return "That place is gone."
	var sort := t.get_slice(":", 1)
	if count(t) >= most(t): return "There is no space for more here." if count(t) else "There is no space for that here."
	var why := game.lock_reason("green:" + sort)
	return why if why else game.money.cannot(price_of(sort))
func buy(t: String) -> Dictionary:
	var why := why_not(t)
	if why: return Game.no(why)
	var sort := t.get_slice(":", 1)
	game.mark()
	game.money.pay(price_of(sort), SORTS[sort].name)
	place(t.get_slice(":", 0))[sort] += 1
	game.touch("green")
	game.happened.emit("green_built", { thing = t })
	return Game.yes()
func sell(t: String) -> Dictionary:
	if not knows(t) or count(t) <= 0: return Game.no("That is already gone.")
	var sort := t.get_slice(":", 1)
	var p := t.get_slice(":", 0)
	game.mark()
	place(p)[sort] -= 1
	place(p).kwh = minf(place(p).kwh, most_kwh(p))
	game.money.refund(price_of(sort) / 2)
	game.touch("green")
	return Game.yes()
## Let the battery also fill from the grid when power is cheap, for the dear hours.
func fill_when_cheap(p: String, on: bool) -> Dictionary:
	game.mark()
	place(p).night = on
	game.touch("green")
	return Game.yes()
