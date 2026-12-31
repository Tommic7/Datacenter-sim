class_name StatsPart extends Part
## The numbers of the company, now and through time. Nothing depends on them.

const EVERY := 12.0 ## hours between two points, at first
const MOST := 240 ## points kept. When it is full, every other one goes and the distance doubles

## What is kept: name, how to write it.
const SERIES := {
	income = { name = "Income a month", unit = "euro" }, cash = { name = "Money", unit = "euro" }, online = { name = "Customers online", unit = "" },
	cores = { name = "Cores", unit = "" }, watts = { name = "Power", unit = "watt" },
}

func order() -> int: return 95
func fresh() -> Dictionary:
	return {
		points = { income = [], cash = [], online = [], cores = [], watts = [] }, every = EVERY, next = 0.0,
		up = 0.0, all = 0.0, ## customer hours online, and all of them
		calm = 0.0, best_calm = 0.0, ## hours in a row with nobody offline
		jobs = 0, lost = 0, tests = 0, rescued = 0, recovered = 0,
	}

func begin() -> void: game.happened.connect(_on)
func _on(what: String, _info: Dictionary) -> void:
	match what:
		"live": data.jobs += 1
		"customer_left", "too_late": data.lost += 1
		"test_over": data.tests += 1
		"rescued_machine": data.rescued += 1
		"recovered": data.recovered += 1

func loaded() -> void:
	for s: String in SERIES:
		if not data.points.get(s) is Array: data.points[s] = []
		data.points[s] = data.points[s].filter(func(v: Variant) -> bool: return v is float and is_finite(v))
	var least: int = SERIES.keys().map(func(s: String) -> int: return data.points[s].size()).min()
	for s: String in SERIES: data.points[s] = data.points[s].slice(data.points[s].size() - least)
	if not is_finite(data.every) or data.every < 1.0: data.every = EVERY
	if not is_finite(data.next): data.next = game.state.hours
func undone(was: Dictionary) -> void: for k in was: data[k] = was[k] # what happened, happened

func now(series: String) -> float:
	var c: CustomersPart = game.part("customers")
	match series:
		"income": return c.income()
		"cash": return game.money.data.cash
		"online": return c.live().filter(func(d: Dictionary) -> bool: return c.is_up(d.id)).size()
		"cores": return c.online_servers().reduce(func(n: int, d: Dictionary) -> int: return n + c.gives(d, "cores"), 0)
		"watts": return game.power.total()
	return 0.0

static func write(series: String, v: float) -> String:
	match SERIES[series].unit:
		"euro": return MoneyPart.euro(v)
		"watt": return PowerPart.text(v)
	return str(roundi(v))

## Share of all customer hours that somebody was online, 0 to 1.
func uptime() -> float: return data.up / data.all if data.all > 0 else 1.0

func tick(hours: float, _s: float) -> void:
	var c: CustomersPart = game.part("customers")
	var live := c.live()
	if live:
		var down: int = live.filter(func(d: Dictionary) -> bool: return not c.is_up(d.id)).size()
		data.all += hours * live.size()
		data.up += hours * (live.size() - down)
		data.calm = 0.0 if down else data.calm + hours
		data.best_calm = maxf(data.best_calm, data.calm)
	if game.state.hours < data.next: return
	data.next = game.state.hours + data.every
	for s: String in SERIES: data.points[s].append(float(now(s)))
	if data.points.cash.size() <= MOST: return
	for s: String in SERIES: data.points[s] = range(0, data.points[s].size(), 2).map(func(i: int) -> float: return data.points[s][i])
	data.every *= 2.0
