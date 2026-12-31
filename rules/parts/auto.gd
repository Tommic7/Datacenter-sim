class_name AutoPart extends Part
## Rules the player makes: "when the air in Rack 1 passes 27 degrees, switch off every machine nobody uses".
##
## A rule is plain data: { id, on, when = { k, t, v }, act = { k, t }, back }.
## `k` names a sense or a deed below, `t` the thing it is about, `v` a limit. `back` puts things as they were when it is over.
## Every part can add its own senses and deeds in begin(), with sense(), deed() and switch_deeds().

const SPARE := "spare" ## as a target: every machine nobody would miss
const MOST := 40 ## rules
const LOG := 12 ## lines remembered

var senses: Dictionary = {} # name -> what a rule can watch, see sense()
var deeds: Dictionary = {} # name -> what a rule can do, see deed()
var _users: Array[Callable] = []
var _late := 0.0

func order() -> int: return 90 # after everything it watches

func rules() -> Dictionary:
	return {
		rule_after = 1.0, ## seconds something must last before a rule acts
		rule_over = 4.0, ## seconds it must be over before a rule lets go
		rule_times = 3, ## a rule that acted this often…
		rule_window = 120.0, ## …in this many seconds waits before it lets go again, so two rules cannot chase each other
		rule_stagger = 2.0, ## seconds between machines coming back, so they do not trip a breaker together
	}

## rules: what the player made. live: what each rule is doing now, which an undo leaves alone.
func fresh() -> Dictionary: return { rules = {}, live = {}, log = [], queue = [], wait = 0.0, clock = 0.0 }

func begin() -> void:
	var racks := func() -> Array: return game.state.racks.keys()
	var a_rack := func(t: String) -> bool: return game.state.racks.has(t)
	sense("feed", { group = "Power", all = game.power.feeds, there = func(t: String) -> bool: return t in game.power.feeds(),
		text = func(t: String, _v: float) -> String: return "%s goes dead" % feed_name(t),
		bad = func(t: String, _v: float, _l: Dictionary) -> bool: return not game.power.feed_up(t) })
	sense("load", { group = "Power", limit = [85.0, 30.0, 110.0, 5.0, "%"], all = _strips, there = func(t: String) -> bool: return (not game.device(t).is_empty() and game.gear.is_strip(game.device(t))),
		text = func(t: String, v: float) -> String: return "%s passes %d%% of its breaker" % [strip_name(t), v],
		now = func(t: String) -> float: return _percent(t),
		bad = func(t: String, v: float, _l: Dictionary) -> bool: return _percent(t) > v,
		clear = func(t: String, v: float, l: Dictionary) -> bool: return _percent(t) + _coming_back(t, l) < v - 5.0 }) # only when there is room for what it switched off
	sense("heat", { group = "Racks", limit = [27.0, 18.0, 45.0, 1.0, "°C"], all = racks, there = a_rack,
		text = func(t: String, v: float) -> String: return "the air in %s passes %d°C" % [rack_name(t), v],
		now = func(t: String) -> float: return hottest(t),
		bad = func(t: String, v: float, _l: Dictionary) -> bool: return hottest(t) > v,
		clear = func(t: String, v: float, _l: Dictionary) -> bool: return hottest(t) < v - 2.0 })
	sense("down", { group = "Machines", all = func() -> Array: return machines().map(func(d: Dictionary) -> String: return d.id), there = func(t: String) -> bool: return not game.device(t).is_empty(),
		text = func(t: String, _v: float) -> String: return "%s goes offline" % device_name(t),
		bad = func(t: String, _v: float, l: Dictionary) -> bool: return _went_down(t, l) })

	deed("off", { group = "Machines", many = true, spare = true, back = "Put it back when it is over",
		text = func(t: Variant) -> String: return "switch off " + many_name(t), run = _switch_off, undo = _switch_back_on })
	deed("on", { group = "Machines", many = true, back = "Put it back when it is over",
		text = func(t: Variant) -> String: return "switch on " + many_name(t), run = _switch_on, undo = _switch_back_off })
	deed("light", { group = "Tell me", back = "Stop when it is over", all = racks, there = a_rack,
		text = func(t: Variant) -> String: return "blink the light on " + rack_name(t),
		run = func(r: Dictionary, l: Dictionary) -> String: l.lit = true; return "lit the light on " + rack_name(r.act.t),
		undo = func(_r: Dictionary, l: Dictionary) -> String: l.lit = false; return "" })
	deed("pause", { group = "Tell me", text = func(_t: Variant) -> String: return "stop the clock and tell me",
		run = func(_r: Dictionary, _l: Dictionary) -> String: game.state.speed = 0.0; return "stopped the clock" })

# ---------- what other parts can add ----------

## Something a rule can watch.
##   group                a heading in the list
##   text(t, v) -> String the end of "When …"
##   bad(t, v, live) -> bool    is it happening? `live` is a dictionary the sense may keep notes in
##   all() -> Array, there(t) -> bool   the things it can be about. Leave both out if there is only one
##   limit = [usual, lowest, highest, step, unit], now(t) -> float   for a sense with a number
##   clear(t, v, live) -> bool  is it safely over? Without it: when it is no longer bad
func sense(name: String, s: Dictionary) -> void: senses[name] = s

## Something a rule can do.
##   group, all, there    as above
##   text(t) -> String    the end of the sentence
##   run(rule, live) -> String    does it, puts what it changed in live.took, and says so in the past tense, or "" if nothing changed
##   undo(rule, live) -> String   puts back live.took. Without it the deed cannot be put back
##   back = "Put it back when it is over"   what the choice for undo is called
##   many = true          t is a list of machine ids. spare = true: or SPARE
func deed(name: String, d: Dictionary) -> void: deeds[name] = d

## Two deeds at once, for a thing that is on or off: "fan on" and "fan off".
##   group, all, there, called(t) -> String, is_on(t) -> bool, turn(t, on)
func switch_deeds(name: String, s: Dictionary) -> void:
	for on: bool in [true, false]:
		var word := "on" if on else "off"
		var other := "off" if on else "on"
		var mine := "%s %s" % [name, word]
		deed(mine, { group = s.group, all = s.all, there = s.there, back = "Put it back when it is over",
			text = func(t: Variant) -> String: return "switch %s %s" % [word, s.called.call(t)],
			run = func(r: Dictionary, l: Dictionary) -> String:
				if s.is_on.call(r.act.t) == on: return ""
				l.took = [r.act.t]
				s.turn.call(r.act.t, on)
				return "switched %s %s" % [word, s.called.call(r.act.t)],
			undo = func(r: Dictionary, l: Dictionary) -> String:
				if not l.took or s.is_on.call(r.act.t) != on: return ""
				for id: String in _others(r.id, mine): # another rule still wants it so: that one puts it back later
					if data.rules[id].act.t == r.act.t: data.live[id].took = l.took; return ""
				s.turn.call(r.act.t, not on)
				return "switched %s back %s" % [s.called.call(r.act.t), other] })

## Tell the rules who needs a machine: fn(device) -> bool. A machine nobody needs is spare.
func add_user(fn: Callable) -> void: _users.append(fn)

# ---------- names ----------

static func low(s: String) -> String: ## for the middle of a sentence
	for w: String in ["A ", "An ", "The "]: if s.begins_with(w): return s[0].to_lower() + s.substr(1)
	return s
static func cap(s: String) -> String: return s[0].to_upper() + s.substr(1) if s else s
static func listed(names: Array) -> String: return "".join(names) if names.size() < 2 else "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]
func device_name(id: String) -> String: return low(game.device(id).get("name", "a machine that is gone"))
func rack_name(id: String) -> String: return low(game.rack(id).get("name", "a rack that is gone"))
func strip_name(id: String) -> String:
	var d := game.device(id)
	return "strip %s in %s" % [d.side, rack_name(d.rack)] if d else "a strip that is gone"
func feed_name(t: String) -> String:
	var r := game.room.get_room(t.get_slice(":", 0))
	return "feed %s%s" % [t.get_slice(":", 1), " in %s" % low(r.name) if r and game.room.rooms().size() > 1 else ""]
func some_name(ids: Array) -> String: return "%d machines" % ids.size() if ids.size() > 3 else listed(ids.map(device_name))
func many_name(t: Variant) -> String:
	if t is String: return "every machine nobody uses"
	return some_name(t) if t else "the machines you pick"

# ---------- questions ----------

func machines() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return d.rack != "" and game.kind(d).max > 0)
func hottest(rack: String) -> float: return game.gear.in_rack(rack).reduce(func(n: float, d: Dictionary) -> float: return maxf(n, game.air.inlet(d)) if game.power.running(d) else n, 0.0)
func _strips() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return game.gear.is_strip(d)).map(func(d: Dictionary) -> String: return d.id)
func _percent(strip: String) -> float: return game.power.loads().get(strip, 0.0) / game.power.limit(game.device(strip)) * 100.0
func _coming_back(strip: String, l: Dictionary) -> float: # percent the strip would get on top
	var w := 0.0
	for id: String in l.took:
		var from := game.power.live_inlets(game.device(id)) if game.device(id) else []
		for i: Dictionary in from: if game.gear.owner(i.from).id == strip: w += l.watts.get(id, 0.0) / from.size()
	return w / game.power.limit(game.device(strip)) * 100.0
func _went_down(id: String, l: Dictionary) -> bool: # starting up for the first time is not a failure, and neither is switching it off
	var d := game.device(id)
	if not d.on: l.up = false
	elif game.network.online(d): l.up = true; return false
	return l.get("up", false)

## Machines nobody would miss, that are on now.
func spare() -> Array:
	return machines().filter(func(d: Dictionary) -> bool: return game.kind(d).gives and (d.on or d.id in data.queue) and not _users.any(func(fn: Callable) -> bool: return fn.call(d)))
## The machines a deed is about, as they are now.
func picked(t: Variant) -> Array:
	if t is String: return spare()
	return t.map(game.device).filter(func(d: Dictionary) -> bool: return not d.is_empty() and d.rack != "")
## What switching these off would save now, in watts.
func saves(t: Variant) -> float: return picked(t).reduce(func(n: float, d: Dictionary) -> float: return n + game.power.watts(d), 0.0)

func get_rule(id: String) -> Dictionary: return data.rules.get(id, {})
func list() -> Array: return data.rules.values()
func tell(r: Dictionary) -> String: return "When %s, %s." % [senses[r.when.k].text.call(r.when.t, r.when.v), deeds[r.act.k].text.call(r.act.t)]
## The thing it watches or acts on is no longer here.
func missing(r: Dictionary) -> bool: return not _there(senses[r.when.k], r.when.t) or not _there(deeds[r.act.k], r.act.t)
func _there(what: Dictionary, t: Variant) -> bool:
	if t is Array: return t.any(func(id: String) -> bool: return not game.device(id).is_empty())
	return not what.has("there") or (t == SPARE and what.get("spare", false)) or what.there.call(t)
func happening(id: String) -> bool: return data.live.get(id, {}).get("hot", false)
## Rules that watch this thing or act on it, for its card.
func about(thing: String) -> Array: return list().filter(func(r: Dictionary) -> bool: return r.when.t == thing or (thing in r.act.t if r.act.t is Array else r.act.t == thing))
## A rule keeps this machine switched off now.
func holds(device: String) -> bool: return data.rules.keys().any(func(id: String) -> bool: return happening(id) and data.rules[id].act.k == "off" and device in data.live[id].took)
func lit(rack: String) -> bool: return data.rules.keys().any(func(id: String) -> bool: return data.rules[id].act.k == "light" and data.rules[id].act.t == rack and data.live[id].get("lit", false))
## The player looked at this rack: a lamp whose cause is over goes out.
func seen(rack: String) -> void: for id: String in data.rules: if not happening(id) and data.rules[id].act.t is String and data.rules[id].act.t == rack: data.live[id].lit = false

# ---------- what the player does ----------

## Anything may come in here: from a sheet, a save or a shared code. A good rule comes out, or {}.
func clean(q: Variant) -> Dictionary:
	if not q is Dictionary or not q.get("when") is Dictionary or not q.get("act") is Dictionary: return {}
	var s: Variant = senses.get(q.when.get("k"))
	var a: Variant = deeds.get(q.act.get("k"))
	var about_what: Variant = q.when.get("t", "")
	if s == null or a == null or not _word(about_what): return {}
	var t: Variant = q.act.get("t", "")
	if a.get("many", false) and not (t is String and t == SPARE and a.get("spare", false)):
		if not t is Array: return {}
		t = t.filter(_word).slice(0, 200)
	elif not _word(t): return {}
	var v := 0.0
	if s.has("limit"):
		var given: Variant = q.when.get("v", s.limit[0])
		v = clampf(given, s.limit[1], s.limit[2]) if (given is float or given is int) and is_finite(given) else s.limit[0]
	return { id = "", on = q.get("on") != false, when = { k = q.when.k, t = about_what, v = v }, act = { k = q.act.k, t = t }, back = q.get("back") != false }
static func _word(t: Variant) -> bool: return t is String and t.length() < 40

func _cannot(r: Dictionary) -> String:
	var why := game.lock_reason("rules")
	if why: return why
	if not r: return "That rule is not complete."
	return "Pick at least one machine." if r.act.t is Array and not r.act.t else ""

func add(q: Dictionary) -> Dictionary:
	var r := clean(q)
	var why := _cannot(r)
	if not why and data.rules.size() >= MOST: why = "%d rules is the most." % MOST
	if why: return Game.no(why)
	game.mark()
	r.id = game.new_id("a")
	data.rules[r.id] = r
	data.live[r.id] = _still()
	game.touch("auto")
	return Game.yes({ rule = r.id })

func change(id: String, q: Dictionary) -> Dictionary:
	var r := clean(q)
	var why := _cannot(r) if data.rules.has(id) else "That rule is gone."
	if why: return Game.no(why)
	game.mark()
	_drop(id)
	r.id = id
	data.rules[id] = r
	game.touch("auto")
	return Game.yes({ rule = id })

func remove(id: String) -> Dictionary:
	if not data.rules.has(id): return Game.no("That rule is gone.")
	game.mark()
	_drop(id)
	data.rules.erase(id)
	data.live.erase(id)
	game.touch("auto")
	return Game.yes()

func turn(id: String, on: bool) -> Dictionary:
	if not data.rules.has(id): return Game.no("That rule is gone.")
	game.mark()
	_drop(id)
	data.rules[id].on = on
	game.touch("auto")
	return Game.yes()

# ---------- running them ----------

func _still() -> Dictionary: return { hot = false, held = 0.0, took = [], watts = {}, times = [] }

func tick(_hours: float, seconds: float) -> void:
	if not data.rules and not data.queue: return
	_late += seconds
	if _late < 0.25: return
	var s := _late
	_late = 0.0
	data.clock += s
	data.wait -= s
	if data.queue and data.wait <= 0.0:
		var id: String = data.queue.pop_front()
		if game.device(id) and not game.device(id).on:
			_turn([id], true)
			data.wait = game.rules.rule_stagger
	for id: String in data.rules.keys(): if data.rules.has(id): _look(data.rules[id], data.live[id], s)

func _look(r: Dictionary, l: Dictionary, s: float) -> void:
	if not r.on or missing(r):
		if l.hot: _drop(r.id)
		return
	var w: Dictionary = senses[r.when.k]
	var bad: bool = w.bad.call(r.when.t, r.when.v, l)
	if not l.hot:
		l.held = l.held + s if bad else 0.0
		if l.held < game.rules.rule_after: return
		l.hot = true
		l.held = 0.0
		l.times = l.times.filter(func(t: float) -> bool: return data.clock - t < game.rules.rule_window) + [data.clock]
		_note(r, game.act_as("rule", deeds[r.act.k].run.bind(r, l)))
		game.touch("auto")
		return
	var over: bool = w.clear.call(r.when.t, r.when.v, l) if w.has("clear") else not bad
	l.held = l.held + s if over else 0.0
	if l.held >= game.rules.rule_over and (l.times.size() < game.rules.rule_times or data.clock - l.times[0] >= game.rules.rule_window): _release(r, l)

func _release(r: Dictionary, l: Dictionary, quiet := false) -> void:
	if l.hot and r.back and deeds[r.act.k].has("undo"):
		var text: String = game.act_as("rule", deeds[r.act.k].undo.bind(r, l))
		if not quiet: _note(r, text)
	l.hot = false
	l.held = 0.0
	l.took = []
	l.watts = {}
	game.touch("auto")
func _drop(id: String) -> void: # stop at once, and give back what it took
	_release(data.rules[id], data.live[id], true)
	data.live[id] = _still()

func _note(r: Dictionary, text: String) -> void:
	if not text: return
	var why: String = senses[r.when.k].text.call(r.when.t, r.when.v)
	data.log.push_front({ hours = game.state.hours, text = cap(text), why = why })
	data.log = data.log.slice(0, LOG)
	game.happened.emit("rule", { rule = r.id, text = cap(text), why = why })

# ---------- the machine deeds ----------

## Other rules that are doing this now.
func _others(id: String, deed_name: String) -> Array: return data.rules.keys().filter(func(o: String) -> bool: return o != id and happening(o) and data.rules[o].act.k == deed_name)

func _turn(ids: Array, on: bool) -> void:
	game.act_as("rule", func() -> void:
		for id: String in ids:
			var d := game.device(id)
			if d and not game.power.switch_on(id, on).ok and not d.broken: d.on = on # no power now: it starts when the power is back
		game.touch("power"))

func _switch_off(r: Dictionary, l: Dictionary) -> String:
	var ds := picked(r.act.t).filter(func(d: Dictionary) -> bool: return d.on or d.id in data.queue)
	l.took = ds.map(func(d: Dictionary) -> String: return d.id)
	for d: Dictionary in ds: l.watts[d.id] = game.power.watts(d)
	data.queue = data.queue.filter(func(id: String) -> bool: return id not in l.took)
	_turn(l.took, false)
	return "switched off " + some_name(l.took) if l.took else ""

func _switch_back_on(r: Dictionary, l: Dictionary) -> String:
	var ids := []
	for id: String in l.took:
		var d := game.device(id)
		if not d or d.on: continue
		var keeper := ""
		for o: String in _others(r.id, "off"): if data.rules[o].act.t is String or id in data.rules[o].act.t: keeper = o
		if keeper: # another rule still wants it off: that one brings it back later
			if id not in data.live[keeper].took: data.live[keeper].took.append(id)
			data.live[keeper].watts[id] = l.watts.get(id, 0.0)
		else: ids.append(id)
	for id: String in ids: if id not in data.queue: data.queue.append(id)
	return "switched %s back on" % some_name(ids) if ids else ""

func _switch_on(r: Dictionary, l: Dictionary) -> String:
	l.took = picked(r.act.t).filter(func(d: Dictionary) -> bool: return not d.on).map(func(d: Dictionary) -> String: return d.id)
	for id: String in l.took: if id not in data.queue: data.queue.append(id)
	return "switched on " + some_name(l.took) if l.took else ""

func _switch_back_off(_r: Dictionary, l: Dictionary) -> String:
	data.queue = data.queue.filter(func(id: String) -> bool: return id not in l.took)
	var ids: Array = l.took.filter(func(id: String) -> bool: return game.device(id).get("on", false))
	_turn(ids, false)
	return "switched %s back off" % some_name(ids) if ids else ""

# ---------- undo and saves ----------

## Taking back a move does not take back what the rules did in the meantime.
func undone(was: Dictionary) -> void:
	for k in ["log", "queue", "wait", "clock"]: data[k] = was[k]
	data.live = {}
	for id: String in data.rules:
		var same: bool = was.rules.get(id, {}) == data.rules[id]
		data.live[id] = was.live[id] if same else _still()

func loaded() -> void:
	var kept := {}
	var live := {}
	for id in data.rules:
		var r := clean(data.rules[id])
		if not r or not _word(id) or kept.size() >= MOST: continue
		r.id = id
		kept[id] = r
		live[id] = _checked_live(data.live.get(id))
	data.rules = kept
	data.live = live
	data.queue = data.queue.filter(_word)
	data.log = data.log.filter(func(x: Variant) -> bool: return x is Dictionary and x.get("hours") is float and x.get("text") is String and x.get("why") is String).slice(0, LOG)
	for k in ["wait", "clock"]: if not is_finite(data[k]): data[k] = 0.0

func _checked_live(given: Variant) -> Dictionary:
	if not given is Dictionary: return _still()
	var l := Game.fill(given, _still())
	l.took = l.took.filter(_word)
	l.times = l.times.filter(func(t: Variant) -> bool: return t is float and is_finite(t))
	for id in l.watts.keys(): if not _word(id) or not l.watts[id] is float or not is_finite(l.watts[id]): l.watts.erase(id)
	if not is_finite(l.held): l.held = 0.0
	for k in ["lit", "up"]: if l.has(k) and not l[k] is bool: l.erase(k)
	return l
