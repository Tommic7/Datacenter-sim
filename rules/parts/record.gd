class_name RecordPart extends Part
## The record: what the player has shown to work, live, on their own machines and with customers watching.
## A test breaks something on purpose. If every customer stays online, it goes on the record.
## Another part can add a test with add().

const BLINK := 0.8 ## seconds a customer may be gone without it counting

## sort -> { name, about, watchers, hold (seconds each step lasts), steps(): [[fault, target], …], check(): what is wrong after them, or "" (optional),
## cannot(): why it cannot start now, back (true: everybody may go down, and must be back within `hold`) }
var tests: Dictionary = {}

func order() -> int: return 70
func fresh() -> Dictionary:
	return {
		proofs = {}, ## test -> game hours when it was first passed
		running = {}, ## { test, steps, step, left, gone = { deal: seconds } }
		last = {}, ## { test, passed, why } of the latest one
		tried = 0,
	}

func begin() -> void:
	game.faults.add("machine", func(id: String) -> void: game.device(id).broken = true, _mend)
	add("server", { name = "A server can die", about = "Your busiest compute server stops. The others have to take over.", watchers = 2, hold = 15.0,
		steps = func() -> Array: return [["machine", busiest("cores")]],
		cannot = func() -> String: return "You need a second compute server first." if _servers("cores").size() < 2 else "" })
	add("files", { name = "A storage server can die", about = "Your fullest storage server stops. Every file has to be somewhere else too.", watchers = 2, hold = 15.0,
		steps = func() -> Array: return [["machine", busiest("disks")]],
		cannot = func() -> String: return "You need a second storage server first." if _servers("disks").size() < 2 else "No customer has files here yet." if not game.part("customers").live().any(func(d: Dictionary) -> bool: return d.disks > 0) else "" })
	add("switch", { name = "A switch can die", about = "The switch most servers hang on stops.", watchers = 3, hold = 15.0,
		steps = func() -> Array: return [["machine", busiest_switch()]],
		cannot = func() -> String: return "You need a second switch first." if _switches().size() < 2 else "" })
	add("feed", { name = "A power feed can fail", about = "First one feed goes off, then the other.", watchers = 3, hold = 12.0,
		steps = func() -> Array: return _all_feeds(),
		cannot = func() -> String: return "Your servers stand in a place with one power feed." if _rooms().any(func(r: Dictionary) -> bool: return r.feeds.size() < 2) else "" })
	add("guard", { name = "Nobody gets in", about = "A friend tries every line from the street, to see how far they come.", watchers = 3, hold = 0.0,
		steps = func() -> Array: return [], check = func() -> String:
			for l: Dictionary in game.part("hackers").test().lines: if not l.ok: return ("%s %s" % [l.text, l.fix]).strip_edges()
			return "",
		cannot = func() -> String: return "" })
	add("restart", { name = "Back from nothing", about = "All power goes off for a moment. Everybody has to be back within a minute, without your help.", watchers = 3, hold = 60.0, back = true,
		steps = func() -> Array: return [["grid", ""]],
		cannot = func() -> String: return "" })

func add(test: String, spec: Dictionary) -> void: tests[test] = { back = false }.merged(spec, true)

func _mend(id: String) -> void:
	var d := game.device(id)
	if not d: return
	d.broken = false
	if d.on and game.rules.start_seconds > 0: game.power.data.starting[id] = game.rules.start_seconds

func undone(was: Dictionary) -> void: for k in was: data[k] = was[k]

func passed(test: String) -> bool: return data.proofs.has(test)
func running() -> String: return data.running.get("test", "")

func _servers(what: String) -> Array: return game.part("customers").online_servers().filter(func(d: Dictionary) -> bool: return game.part("customers").gives(d, what) > 0)
func _switches() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return game.kind(d).passes == "network" and game.network.online(d))
func _rooms() -> Array:
	var out := []
	for d: Dictionary in game.part("customers").online_servers():
		var r := game.room.room_of(d.rack)
		if r not in out: out.append(r)
	return out
func _all_feeds() -> Array:
	var out := []
	for r: Dictionary in _rooms(): for f: String in r.feeds: out.append(["feed", "%s:%s" % [r.id, f]])
	return out

func busiest(what: String) -> String:
	var on: Dictionary = game.part("customers").now().on
	var best := ""
	var most := -1
	for d: Dictionary in _servers(what):
		var n: int = on.get(d.id, []).reduce(func(s: int, x: Dictionary) -> int: return s + (x.n if x.what == what else 0), 0)
		if n > most: most = n; best = d.id
	return best
func busiest_switch() -> String:
	var best := ""
	var most := -1
	for s: Dictionary in _switches():
		var n: int = game.part("customers").online_servers().filter(func(d: Dictionary) -> bool: return s.id in game.part("customers").ways(d)).size()
		if n > most: most = n; best = s.id
	return best

## Why this test cannot start now, or "".
func cannot(test: String) -> String:
	if running(): return "One test at a time."
	var t: Dictionary = tests[test]
	var customers: CustomersPart = game.part("customers")
	var up: Array = customers.live().filter(func(d: Dictionary) -> bool: return customers.is_up(d.id))
	if up.size() < t.watchers: return "%d customers have to be online to watch. You have %d." % [t.watchers, up.size()]
	if up.size() < customers.live().size(): return "Get every customer online first."
	return t.cannot.call()

func start(test: String) -> Dictionary:
	if not tests.has(test): return Game.no("There is no such test.")
	var why := cannot(test)
	if why: return Game.no(why)
	data.tried += 1
	data.running = { test = test, steps = tests[test].steps.call(), step = -1, left = 0.0, gone = {} }
	game.happened.emit("test_started", { test = test })
	_next()
	return Game.yes()

func stop() -> void: ## the player calls it off
	if running(): _end(false, "You stopped the test.")

func _next() -> void:
	var r: Dictionary = data.running
	if r.step >= 0: game.faults.stop(r.steps[r.step][0], r.steps[r.step][1])
	r.step += 1
	if r.step >= r.steps.size():
		var why: String = tests[r.test].check.call() if tests[r.test].has("check") else ""
		_end(why == "", why)
		return
	r.left = tests[r.test].hold
	game.faults.start(r.steps[r.step][0], r.steps[r.step][1])

func tick(_hours: float, seconds: float) -> void:
	if not running(): return
	var r: Dictionary = data.running
	if not tests.has(r.test): data.running = {}; return
	var t: Dictionary = tests[r.test]
	var customers: CustomersPart = game.part("customers")
	r.left -= seconds
	var down: Array = customers.live().filter(func(d: Dictionary) -> bool: return not customers.is_up(d.id))
	if t.back:
		if t.hold - r.left >= 5.0 and game.faults.on(r.steps[0][0], r.steps[0][1]): game.faults.stop(r.steps[0][0], r.steps[0][1])
		elif t.hold - r.left > 5.0 and down.is_empty(): _end(true, "")
		elif r.left <= 0.0: _end(false, _why(down[0]))
		return
	for d: Dictionary in down:
		r.gone[d.id] = r.gone.get(d.id, 0.0) + seconds
		if r.gone[d.id] > BLINK: _end(false, _why(d)); return
	if r.left <= 0.0: _next()

func _why(d: Dictionary) -> String: return "%s went offline. %s" % [Clients.who(d.client).name, game.part("customers").now().out.get(d.id, "")]

func _end(good: bool, why: String) -> void:
	var r: Dictionary = data.running
	data.running = {}
	if r.step >= 0 and r.step < r.steps.size(): game.faults.stop(r.steps[r.step][0], r.steps[r.step][1])
	var first: bool = good and not passed(r.test)
	if first: data.proofs[r.test] = game.state.hours
	data.last = { test = r.test, passed = good, why = why }
	if first: game.part("customers").refill()
	game.touch("record")
	game.happened.emit("test_over", { test = r.test, passed = good, first = first, why = why })
