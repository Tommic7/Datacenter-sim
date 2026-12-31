class_name StoryPart extends Part
## What went wrong: remembers why things stopped, and turns an outage into a short chain of causes.
## Causes come from how the room is wired, not from what happened to come first: a machine is dark because of the
## strips behind its own cords, a breaker opened because of what the other feed stopped carrying, and so on back to
## something that has no cause. Two separate faults give two chains.
##   game.part("story").chains()   -> [{ steps, hurt, left, seconds, over, tip }], worst first
##   happened "outage" when one starts, "outage_over" { seconds } when everything is back
## A part that knows more about its own system teaches it here with explain() and note(). See the README.

const MOST := 5 ## steps shown at most
const JUST := 3.0 ## seconds that count as "just now"
const LATELY := 120.0 ## seconds in which something added to a strip can be why its breaker opened
const KEEP := 60 ## notes kept when an outage is over
const TIP_FEEDS := "A cord to each feed keeps a machine running when one feed fails."
const TIP_SWITCH := "%s has one power cord, so one feed takes it down. Join your servers to a second switch on the other feed as well."
const TIP_LOAD := "Load each strip to less than half of its breaker. Then one strip can carry everything when the other goes."
const TIP_START := "Start machines one by one. Each one draws the most while it starts."
const TIP_CABLE := "Tidy and label cables, so nobody pulls the wrong one."

var _explain: Dictionary = {} # what -> [Callable]
var _seen := -1

func order() -> int: return 90 # after everything that can stop a machine

func fresh() -> Dictionary:
	return {
		t = 0.0, n = 0, ## seconds this has been watching, and the number of the last note
		notes = {}, ## n -> one thing that happened, see note()
		marks = {}, ## key -> n: the notes that are still true
		up = {}, ## machine -> its name, for all that were online
		downs = {}, ## machine -> n: why it is not online any more
		half = {}, ## machine -> 0 while on two feeds, or n: why it is left on one
		pulled = [], ## the last cables taken out
		added = {}, ## machine -> { t, strip, verb }: switched on or plugged in
		on = {}, ## machine -> true: switched on, last time we looked
		off = {}, ## customer -> true: offline now
		undone = -1000.0, ## when the player last used undo
		now = {}, last = {}, ## the outage going on, and the one before: { t, end, downs, hurt, left }
	}

func begin() -> void: game.happened.connect(_on)

func loaded() -> void:
	_seen = -1
	if not _sound(data): game.state.parts[id] = fresh()

## Taking back a move does not change what happened.
func undone(was: Dictionary) -> void:
	game.state.parts[id] = was
	data.undone = data.t
	_seen = -1

func tick(_hours: float, seconds: float) -> void:
	data.t += seconds
	look()

# ---------- what others use ----------

## Is something down that should not be?
func on() -> bool: return not data.now.is_empty()
## Is there anything to tell?
func any() -> bool: return on() or not data.last.is_empty()
## Does the story going on, or one that ended a short while ago, have this machine in it?
func tells_about(id: String) -> bool:
	var o: Dictionary = data.now if data.now else data.last
	if not o or (o.end >= 0.0 and data.t - o.end > LATELY): return false
	return _family(o.downs + o.hurt).any(func(n: int) -> bool: return data.notes[n].at.get("id") == id)
## The player has read it.
func forget() -> void: data.last = {}

## Teach the story about your own system. It asks `why` when it needs to know, and takes the first answer that is not empty:
##   "feed" (feed) -> [note, …]      why this feed has no power
##   "breaker" (strip id) -> [note, …]      why this breaker opened
##   "network" (device) -> [note, …]      why this running machine is not online
##   "machine" (device) -> { sort, one, many, because }      why this machine stopped, for what the wiring cannot tell
func explain(what: String, why: Callable) -> void: _explain.get_or_add(what, []).append(why)

## Write down one thing that happened. Returns its number, to use in `because`.
## `who` and `one` make the line, `many` is the verb for several. Notes of the same `sort` melt together: "4 machines went dark".
## Give also, where it helps: many, group ("generators"), at { on, id }, because [numbers], own (somebody did it on purpose), tip.
func note(key: String, sort: String, who: String, one: String, more := {}) -> int:
	data.n += 1
	var x := { key = key, sort = sort, who = who, one = one, many = one, group = "", at = {}, because = [], own = false, tip = "", t = data.t }
	x.merge(more, true)
	x.because = _real(x.because)
	data.notes[data.n] = x
	data.marks[key] = data.n
	return data.n

## The note with this key if it is still true, or else the one `make` writes.
func known(key: String, make: Callable) -> int: return data.marks[key] if data.marks.has(key) else make.call()
## It is not true any more. If it happens again, that is a new note.
func clear(key: String) -> void: data.marks.erase(key)

func _real(list: Array) -> Array:
	var out := []
	for n: int in list: if n > 0 and n not in out: out.append(n)
	return out

func _ask(what: String, about: Variant) -> Variant:
	for f: Callable in _explain.get(what, []):
		var got: Variant = f.call(about)
		if got: return got
	return []

# ---------- following notes back ----------

func _family(from: Array) -> Array: ## these notes and everything behind them, oldest first
	var seen := {}
	var todo := from.duplicate()
	while todo:
		var n: int = todo.pop_back()
		if seen.has(n) or not data.notes.has(n): continue
		seen[n] = true
		todo.append_array(data.notes[n].because)
	var out := seen.keys()
	out.sort_custom(func(a: int, b: int) -> bool: return a < b if data.notes[a].t == data.notes[b].t else data.notes[a].t < data.notes[b].t)
	return out
func _firsts(n: int) -> Array: return _family([n]).filter(func(m: int) -> bool: return data.notes[m].because.is_empty())
func _on_purpose(n: int) -> bool: ## somebody did this, and nothing gave way because of it
	var x: Dictionary = data.notes[n]
	return x.own or (x.sort != "strip" and not x.because.is_empty() and x.because.all(_on_purpose))
func _first(list: Array) -> Array: ## only the oldest of these
	var all := _family(_real(list)).filter(func(n: int) -> bool: return n in list)
	return all.slice(0, 1)

# ---------- why there is no power ----------

func _place(room: String) -> String: return " in " + game.room.get_room(room).name if game.room.rooms().size() > 1 else ""

func _grid() -> int: return known("grid", func() -> int: return note("grid", "grid", "The grid", "failed", { at = { on = "grid" } }))

func _feed_why(feed: String) -> Array:
	if game.power.feed_up(feed): return []
	var told: Array = _ask("feed", feed)
	if told: return told
	if game.faults.on("grid"): return [_grid()]
	return [known("feed " + feed, func() -> int:
		var room := feed.get_slice(":", 0)
		return note("feed " + feed, "feed", "Feed %s%s" % [feed.get_slice(":", 1), _place(room)], "failed",
			{ group = "feeds", at = { on = "feed", id = feed }, tip = TIP_FEEDS if game.room.get_room(room).get("feeds", []).size() > 1 else "" }))]

func _strip_why(s: Dictionary) -> Array:
	if not s: return []
	var out := _feed_why(game.power.feed_of(s))
	if game.power.tripped(s.id): out.append(known("strip " + s.id, func() -> int: return _breaker(s, _ask("breaker", s.id))))
	return _first(out)

func _breaker(s: Dictionary, because := [], more := "", tip := TIP_LOAD) -> int:
	return note("strip " + s.id, "strip", "The breaker of " + s.name, "opened" + more, { many = "opened", group = "breakers", at = { on = "strip", id = s.id }, because = because, tip = tip })

## A breaker opens because it carried too much. Why it did: the other feed stopped helping, something was added,
## or everything started at the same moment.
func _tripped(info: Dictionary) -> void:
	var s := game.device(info.device)
	var watts: float = info.get("watts", 0.0)
	var limit: float = game.power.limit(s)
	var because: Array = _ask("breaker", s.id)
	if because or watts <= limit: _breaker(s, because); return
	var more := _amps(watts, limit)
	var users := game.devices().filter(func(d: Dictionary) -> bool: return game.power.inlets(d).any(func(i: Dictionary) -> bool: return i.from != "" and game.gear.owner(i.from).id == s.id))
	for d: Dictionary in users: for i: Dictionary in game.power.inlets(d):
		if i.from and game.gear.owner(i.from).id != s.id: because.append_array(_strip_why(game.gear.owner(i.from)))
	if because: _breaker(s, _first(because), more); return
	var starting: Array = info.get("starting", [])
	var new: Array = users.filter(func(d: Dictionary) -> bool: return _added(d, s.id).size() > 0)
	new.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _added(a, s.id).t > _added(b, s.id).t)
	var at_once: int = users.filter(func(d: Dictionary) -> bool: return d.id in starting).size()
	if at_once > 1 and (new.is_empty() or new.filter(func(d: Dictionary) -> bool: return d.id in starting).size() > 1): _breaker(s, [], ". Too many machines started at once", TIP_START); return
	if new:
		var a := _added(new[0], s.id)
		because = [note("added " + new[0].id, "added", new[0].name, a.verb, { at = { on = "machine", id = new[0].id }, own = true, t = a.t })]
	_breaker(s, because, more)

func _added(d: Dictionary, strip: String) -> Dictionary: ## when this machine lately began to draw from this strip
	if d.on and not data.on.has(d.id): return { t = data.t, verb = "was switched on" } # since we last looked
	var a: Dictionary = data.added.get(d.id, {})
	return a if a and data.t - a.t < LATELY and a.strip in ["", strip] else {}

static func _amps(watts: float, limit: float) -> String:
	var a := watts / PowerPart.VOLTS
	var b := limit / PowerPart.VOLTS
	if roundi(a) != roundi(b): return ". It carried %d A and is made for %d A" % [roundi(a), roundi(b)]
	return ". It carried a little more than the %s A it is made for" % String.num(b, 1).trim_suffix(".0")

func _inlets_why(d: Dictionary) -> Array:
	var out := []
	for i: Dictionary in game.power.inlets(d):
		if i.from: out.append_array(_strip_why(game.gear.owner(i.from)))
		else: out.append_array(_pulls(func(p: Dictionary) -> bool: return i.ref in [p.a, p.b]).slice(-1))
	return out

# ---------- why there is no network ----------

func _pulls(which: Callable) -> Array: ## notes of cables that were taken out
	return data.pulled.filter(which).map(func(p: Dictionary) -> int:
		if not p.n: p.n = note("pull " + p.id, "pull", p.who, "was pulled out", { group = "cables", at = { on = "machine", id = p.at }, own = true, t = p.t, tip = TIP_CABLE })
		return p.n)

func _network_why(d: Dictionary) -> Array:
	var told: Array = _ask("network", d)
	if told: return told
	var seen := { d.id: true } # walk outwards over everything that still hands traffic on
	var todo := [d]
	var stopped := []
	var unlit := []
	while todo:
		for c: Dictionary in game.gear.cables_of(todo.pop_back().id):
			if c.type == "power": continue
			var dark := game.network.dark(c)
			if dark: unlit.append(known("dark " + c.id, func() -> int: return note("dark " + c.id, "dark", dark.trim_suffix("."), "", { at = { on = "cable", id = c.id } })))
			for o: Dictionary in [game.gear.owner(c.a), game.gear.owner(c.b)]:
				if seen.has(o.id) or not game.kind(o).passes: continue
				seen[o.id] = true
				if game.power.running(o): todo.append(o)
				elif data.up.has(o.id): stopped.append(_down(o))
	if stopped: return stopped
	if unlit: return unlit
	return _pulls(func(p: Dictionary) -> bool:
		return p.type != "power" and data.t - p.t < JUST and not game.gear.cable_at(p.a) and not game.gear.cable_at(p.b) and (seen.has(game.gear.owner(p.a).get("id")) or seen.has(game.gear.owner(p.b).get("id"))))

# ---------- why one machine stopped ----------

func _down(d: Dictionary) -> int:
	if data.downs.has(d.id): return data.downs[d.id]
	var told: Variant = _ask("machine", d)
	var why: Dictionary = told if told else _stopped(d)
	if not why.because and data.t - data.undone < JUST and not why.get("own", false): why.because = [known("undo", func() -> int: return note("undo", "undo", "Undo", "took back an earlier step", { own = true }))]
	data.downs[d.id] = note("down " + d.id, why.sort, d.name, why.one, { many = why.get("many", why.one), at = { on = "machine", id = d.id }, because = why.because, own = why.get("own", false), tip = why.get("tip", "") })
	return data.downs[d.id]

func _stopped(d: Dictionary) -> Dictionary:
	if not d.rack: return { sort = "out", one = "was taken out", many = "were taken out", because = [], own = true }
	match game.power.condition(d):
		"off": return { sort = "off", one = "was switched off", many = "were switched off", because = [], own = true }
		"broken": return { sort = "broken", one = "broke down", because = [] }
		"dark": return { sort = "dark", one = "went dark", because = _inlets_why(d), tip = _one_cord(d) }
		"starting":
			if data.added.has(d.id) and data.added[d.id].t >= data.t - JUST: return { sort = "off", one = "was restarted", many = "were restarted", because = [], own = true }
			return { sort = "blip", one = "lost power for a moment", because = data.marks.values().filter(func(n: int) -> bool: return data.notes[n].sort in ["grid", "feed", "strip"] and data.t - data.notes[n].t < JUST) }
	return { sort = "cut", one = "lost the network", because = _network_why(d) }

func _one_cord(d: Dictionary) -> String: ## a tip for a switch that hung on one feed while the other was fine
	if game.kind(d).passes != "network" or game.power.inlets(d).size() != 1: return ""
	var room: String = game.rack(d.rack).room
	var up := game.power.feeds().filter(func(f: String) -> bool: return f.begins_with(room + ":") and game.power.feed_up(f))
	return TIP_SWITCH % d.name if up and not up.size() == game.room.get_room(room).feeds.size() else ""

# ---------- watching ----------

func look() -> void:
	if game.revision == _seen: return
	_seen = game.revision
	for f: String in game.power.feeds(): if game.power.feed_up(f): clear("feed " + f)
	var bad := []
	# what hands traffic on first, so a machine behind a dead switch finds that switch already explained
	var all := game.devices().filter(func(d: Dictionary) -> bool: return game.kind(d).max > 0.0)
	for d: Dictionary in all.filter(func(x: Dictionary) -> bool: return game.kind(x).passes != "") + all.filter(func(x: Dictionary) -> bool: return game.kind(x).passes == ""):
		if d.on and not data.on.has(d.id): data.added[d.id] = { t = data.t, strip = "", verb = "was switched on" }
		if game.network.online(d):
			data.up[d.id] = d.name
			data.downs.erase(d.id)
			if game.power.on_both_feeds(d): data.half[d.id] = 0
			elif data.half.get(d.id) == 0: data.half[d.id] = note("half " + d.id, "half", d.name, "was left on one feed", { many = "were left on one feed", at = { on = "machine", id = d.id }, because = _inlets_why(d) })
		elif data.up.has(d.id) and not data.downs.has(d.id): bad.append(_down(d))
	data.on = {}
	for d: Dictionary in all: if d.on: data.on[d.id] = true
	for gone: String in data.up.keys():
		if game.device(gone): continue
		if not data.downs.has(gone): note("gone " + gone, "gone", data.up[gone], "was removed", { many = "were removed", own = true })
		for list: Dictionary in [data.up, data.downs, data.half, data.added]: list.erase(gone)
	for s: Dictionary in game.devices(): if game.gear.is_strip(s) and not game.power.tripped(s.id): clear("strip " + s.id)
	for key: String in data.marks.keys(): if key.begins_with("dark ") and (not game.cable(key.substr(5)) or game.network.dark(game.cable(key.substr(5))) == ""): clear(key)
	if data.t - data.undone >= JUST: clear("undo")
	_judge(bad.filter(func(n: int) -> bool: return not _on_purpose(n))) # switching something off yourself is no outage, unless a customer notices

func _judge(bad: Array, hurt := []) -> void:
	if bad or hurt:
		var began: bool = data.now.is_empty()
		if began: data.now = { t = data.t, end = -1.0, downs = [], hurt = [], left = [] }
		data.now.downs.append_array(bad)
		data.now.hurt.append_array(hurt)
		if began: game.happened.emit("outage", {})
	if data.now.is_empty() or data.off: return
	for n: int in data.now.downs:
		var d := game.device(data.notes[n].at.id)
		if d and data.downs.get(d.id) == n and d.on and d.rack: return
	data.last = data.now
	data.last.end = data.t
	data.now = {}
	_tidy()
	game.happened.emit("outage_over", { seconds = data.last.end - data.last.t })

func _tidy() -> void: ## old notes that nobody needs any more
	var keep := {}
	for n: int in _family(data.last.downs + data.last.hurt + data.marks.values() + data.downs.values() + data.half.values()): keep[n] = true
	for n: int in data.notes.keys(): if not keep.has(n) and n <= data.n - KEEP: data.notes.erase(n)
	for p: Dictionary in data.pulled: if not data.notes.has(p.n): p.n = 0

# ---------- listening ----------

func _on(what: String, info: Dictionary) -> void:
	match what:
		"tripped": _tripped(info)
		"fault": if info.name == "grid": _grid()
		"fault_over": if info.name == "grid": clear("grid")
		"unplugged":
			var ends := [game.gear.owner(info.a), game.gear.owner(info.b)]
			var m: Dictionary = ends[1] if game.gear.is_strip(ends[0]) else ends[0]
			var who: String = "A power cord of " + m.name if info.type == "power" else "The cable between %s and %s" % [ends[0].name, ends[1].name]
			data.pulled.append({ id = info.cable, type = info.type, a = info.a, b = info.b, t = data.t, at = m.id, who = who, n = 0 })
			if data.pulled.size() > 16: data.pulled.pop_front()
		"connected":
			var c := game.cable(info.cable)
			if c.type != "power": return
			var ends := [game.gear.owner(c.a), game.gear.owner(c.b)]
			var s: Dictionary = ends[0] if game.gear.is_strip(ends[0]) else ends[1]
			var d: Dictionary = ends[1] if s == ends[0] else ends[0]
			data.added[d.id] = { t = data.t, strip = s.id, verb = "was plugged into " + s.name }
		"customer_off": _customer_off(info)
		"customer_on":
			data.off.erase(info.customer)
			_judge([])
		"customer_left":
			data.off.erase(info.customer)
			var o: Dictionary = data.now if data.now else data.last
			if o: o.left.append(info.name)
			_judge([])

## { customer, name, machines, why }: the machines this customer ran on, and a sentence for when none of those explains it.
func _customer_off(info: Dictionary) -> void:
	if data.off.has(info.customer): return
	_seen = -1
	look()
	var because := []
	for m: String in info.get("machines", []): because.append(data.downs.get(m, data.half.get(m, 0)))
	because = _real(because)
	if not because: because = data.marks.values().filter(func(n: int) -> bool: return data.notes[n].sort == "gone" and data.t - data.notes[n].t < JUST)
	if not because and info.get("why"): because = [note("why " + str(info.customer), "why", info.why.trim_suffix("."), "", { own = true })]
	data.off[info.customer] = true
	_judge([], [note("customer " + str(info.customer), "customer", info.name, "went offline", { group = "customers", at = { on = "customer", id = info.customer }, because = because })])

# ---------- telling ----------

## Each chain: steps [{ text, after, at }] with `after` in seconds since the step before, hurt and left (names of
## customers), seconds, over, and a tip for next time.
func chains() -> Array:
	var o: Dictionary = data.now if data.now else data.last
	if not o: return []
	var groups := {} # first cause -> { downs, hurt }
	for list: String in ["hurt", "downs"]:
		for n: int in o[list]: groups.get_or_add(_firsts(n)[0], { downs = [], hurt = [] })[list].append(n)
	var told := {}
	for g: Dictionary in groups.values(): for n: int in _family(g.hurt): told[n] = true
	var show := groups.values().filter(func(g: Dictionary) -> bool: return g.hurt or g.downs.any(func(n: int) -> bool: return not told.has(n)))
	show.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.hurt.size() != b.hurt.size(): return a.hurt.size() > b.hurt.size()
		if a.downs.size() != b.downs.size(): return a.downs.size() > b.downs.size()
		return (a.downs + a.hurt)[0] < (b.downs + b.hurt)[0])
	return show.map(func(g: Dictionary) -> Dictionary: return _chain(g, o))

func _chain(g: Dictionary, o: Dictionary) -> Dictionary:
	var lines := [] # notes of the same sort share a line
	for n: int in _family(g.hurt + g.downs):
		var x: Dictionary = data.notes[n]
		var same := lines.filter(func(l: Array) -> bool: return l[0].sort == x.sort)
		if same: same[0].append(x)
		else: lines.append([x])
	while lines.size() > MOST: # what matters least goes first, and the beginning and the end always stay
		var i := range(1, lines.size() - 1).filter(func(k: int) -> bool: return lines[k][0].sort == "half")
		lines.remove_at(i[0] if i else lines.size() - 2)
	var steps := []
	var tip := ""
	var best := 0
	for i in lines.size():
		var x: Dictionary = lines[i][0]
		steps.append({ text = _line(lines[i]), after = x.t - lines[i - 1][0].t if i else 0.0, at = x.at })
		var says: int = { strip = 3, dark = 2 }.get(x.sort, 1) if x.tip else 0 # the most precise tip wins
		if says > best: best = says; tip = x.tip
	var hurt := []
	for n: int in g.hurt: if data.notes[n].who not in hurt: hurt.append(data.notes[n].who)
	var over: bool = o.end >= 0.0
	return { steps = steps, hurt = hurt, left = hurt.filter(func(w: String) -> bool: return w in o.left), seconds = (o.end if over else data.t) - o.t, over = over, tip = tip }

func _line(list: Array) -> String:
	var x: Dictionary = list[0]
	var names := []
	for y: Dictionary in list: if y.who not in names: names.append(y.who)
	if names.size() == 1: return ("%s %s" % [x.who, x.one]).strip_edges() + "."
	var who: String = " and ".join(names) if names.size() == 2 and not x.group else "%d %s" % [names.size(), x.group if x.group else "machines"]
	return ("%s %s" % [who, x.many]).strip_edges() + "."

# ---------- opening a save ----------

func _sound(d: Dictionary) -> bool: ## one thing out of place and the story starts afresh: it is a memory, not part of the room
	var full := Game.fill(d, fresh())
	if full.t < 0.0 or not is_finite(full.t) or full.n < 0: return false
	var blank := { key = "", sort = "", who = "", one = "", many = "", group = "", at = {}, because = [], own = false, tip = "", t = 0.0 }
	var fits := func(x: Variant, like: Dictionary) -> bool: return x is Dictionary and like.keys().all(func(k: String) -> bool: return x.has(k) and typeof(x[k]) == typeof(like[k]))
	var real := func(n: Variant) -> bool: return n is int and d.notes.has(n)
	for n: Variant in d.notes:
		var x: Variant = d.notes[n]
		if not n is int or n < 1 or n > d.n or not fits.call(x, blank) or not x.because.all(func(m: Variant) -> bool: return real.call(m) and m < n): return false
	for list: Dictionary in [d.marks, d.downs]: if not list.values().all(real): return false
	if not d.half.values().all(func(n: Variant) -> bool: return n is int and (n == 0 or d.notes.has(n))): return false
	if not d.up.values().all(func(x: Variant) -> bool: return x is String): return false
	for list: Dictionary in [d.up, d.downs, d.half, d.marks]: if not list.keys().all(func(k: Variant) -> bool: return k is String): return false
	if not d.added.values().all(func(x: Variant) -> bool: return fits.call(x, { t = 0.0, strip = "", verb = "" })): return false
	if not d.pulled.all(func(x: Variant) -> bool: return fits.call(x, { id = "", type = "", a = "", b = "", t = 0.0, at = "", who = "", n = 0 }) and (x.n == 0 or d.notes.has(x.n))): return false
	for o: Dictionary in [d.now, d.last]:
		if o and not (fits.call(o, { t = 0.0, end = 0.0, downs = [], hurt = [], left = [] }) and (o.downs + o.hurt).all(real) and o.downs.all(func(n: int) -> bool: return d.notes[n].at.get("id") is String)): return false
	return true
