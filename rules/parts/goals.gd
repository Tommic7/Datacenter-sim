class_name GoalsPart extends Part
## Goals the player sets for themselves. None at the start, and nothing depends on them.

## sort -> { text(target), steps to offer, least: true when lower is better }
const SORTS := {
	income = { text = "Earn %s a month", steps = [5000.0, 20000.0, 50000.0, 100000.0, 250000.0, 1000000.0], euro = true },
	online = { text = "%d customers online", steps = [5.0, 10.0, 20.0, 40.0, 80.0] },
	calm = { text = "%d days with nobody offline", steps = [30.0, 90.0, 180.0, 365.0, 1000.0] },
	small = { text = "Ten customers on %d servers or fewer", steps = [10.0, 7.0, 5.0, 4.0, 3.0], least = true },
	thrift = { text = "Ten customers on %d watts each or less", steps = [250.0, 180.0, 120.0, 80.0], least = true },
	proofs = { text = "%d things proved", steps = [3.0, 6.0] },
}

func order() -> int: return 96
func fresh() -> Dictionary: return { list = [] } ## [{ id, sort, target, text, done (hour, or -1) }]
func loaded() -> void:
	data.list = data.list.filter(func(g: Variant) -> bool: return g is Dictionary and g.get("id") is String and g.get("sort") is String and (g.sort == "own" or SORTS.has(g.sort)) and g.get("target") is float and is_finite(g.target) and g.get("text") is String and g.get("done") is float)

func now(sort: String) -> float: ## INF: it does not count yet
	var stats: StatsPart = game.part("stats")
	var c: CustomersPart = game.part("customers")
	match sort:
		"income", "online": return stats.now(sort)
		"calm": return stats.data.calm / 24.0
		"small": return float(c.online_servers().size()) if stats.now("online") >= 10 else INF
		"thrift": return stats.now("watts") / stats.now("online") if stats.now("online") >= 10 else INF
		"proofs": return game.part("record").data.proofs.size()
	return 0.0

static func say(sort: String, target: float) -> String: return SORTS[sort].text % (MoneyPart.euro(target) if SORTS[sort].get("euro", false) else int(target))
static func met(sort: String, value: float, target: float) -> bool: return value <= target if SORTS[sort].get("least", false) else value >= target

## The next step worth trying of each sort that is not on the list: [{ sort, target }].
func ideas() -> Array:
	var out := []
	for s: String in SORTS:
		if data.list.any(func(g: Dictionary) -> bool: return g.sort == s and g.done < 0): continue
		for t: float in SORTS[s].steps: if not met(s, now(s), t) and not data.list.any(func(g: Dictionary) -> bool: return g.sort == s and g.target == t): out.append({ sort = s, target = t }); break
	return out

func add(sort: String, target := 0.0, text := "") -> Dictionary:
	if sort == "own":
		text = text.strip_edges().left(80)
		if not text: return Game.no("Write what you want to reach.")
	elif not SORTS.has(sort): return Game.no("There is no such goal.")
	game.mark()
	data.list.append({ id = game.new_id("g"), sort = sort, target = target, text = text if sort == "own" else say(sort, target), done = -1.0 })
	game.touch("goals")
	return Game.yes()
func remove(id: String) -> void:
	game.mark()
	data.list = data.list.filter(func(g: Dictionary) -> bool: return g.id != id)
	game.touch("goals")
func tick_off(id: String) -> void: ## a goal in the player's own words, which only they can judge
	for g: Dictionary in data.list: if g.id == id and g.sort == "own" and g.done < 0: _done(g)

func tick(_h: float, _s: float) -> void:
	if not data.list or not each_second(): return
	for g: Dictionary in data.list: if g.done < 0 and g.sort != "own" and met(g.sort, now(g.sort), g.target): _done(g)
func _done(g: Dictionary) -> void:
	g.done = game.state.hours
	game.touch("goals")
	game.happened.emit("goal", { text = g.text })
