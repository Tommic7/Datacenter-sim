class_name LabPart extends Part
## The Lab: small gadgets on the sandbox floor, joined by wires that carry real bytes.
##
## Nothing is scripted. Every message has the same shape, see Bits, so anything can feed anything: a picture can be scrambled,
## sent through a bad cable, repaired by majority vote and played as a tune. New gadgets come from gadget() and join in at once.

const TRAVEL := 0.5 ## seconds a message takes along a wire, long enough to watch
const BUSY := 250 ## messages moving at once. After that new ones are dropped, so a loop cannot freeze the game
const LONGEST := 20000 ## bytes in one message
const MOST := 400 ## gadgets

var gadgets: Dictionary = {} # id -> gadget, see gadget()
var sensors: Dictionary = {} # id -> { name, read() -> String }: more than the room's own
var flying: Array[Dictionary] = [] # { wire, m, k }: k goes from 0 to 1. Not saved
var clock := 0.0
var full := false ## messages were dropped
var chance := RandomNumberGenerator.new()
var radio: LabRadio
var _now: Dictionary = {} # gadget id -> what it is doing, not saved

func order() -> int: return 92
func fresh() -> Dictionary: return { things = {}, wires = {} } ## things: { id, kind, room, x, y, p }. wires: { id, a, b }

func begin() -> void:
	Gadgets.add_to(self)
	LabPost.add_to(self)
	radio = LabRadio.new(self)
	game.changed.connect(func(why: String) -> void: if why in ["new", "restore"]: _now.clear(); flying.clear(); radio.clear())

## Add a gadget.
##   name, group, about, settings   see Gadgets. A setting has a sort: choice, number, words, hex, disks, machine, sensor, action
##   takes, sends                   true if a wire may end or start here
##   take(g, message, from_id)      a message arrives. Answer with emit(g, message), or not at all
##   tick(g, seconds)               for a gadget that does something by itself
##   act = ["Press", fn(g)]         what its button does
func gadget(kind: String, g: Dictionary) -> void: gadgets[kind] = { takes = false, sends = false, settings = [] }.merged(g, true)

# ---------- questions ----------

func thing(id: String) -> Dictionary: return data.things.get(id, {})
func now(g: Dictionary) -> Dictionary: return _now.get_or_add(g.id, {}) ## { say, show, lit, blink … }
func wires_from(id: String) -> Array: return data.wires.values().filter(func(w: Dictionary) -> bool: return w.a == id)
## What a setting can be: [{ id, name }].
func options(sort: String) -> Array:
	var machines := game.devices().filter(func(d: Dictionary) -> bool: return d.rack != "" and game.kind(d).max > 0)
	var out := []
	match sort:
		"machine": for d: Dictionary in machines: out.append({ id = d.id, name = d.name })
		"sensor":
			out = [{ id = "watts", name = "Power in watts" }, { id = "online", name = "Machines online" }, { id = "hour", name = "Hours played" }]
			for r: Dictionary in game.room.rooms(): out.append({ id = "air " + r.id, name = "Air in %s" % AutoPart.low(r.name) })
			for f: String in game.power.feeds(): out.append({ id = "feed " + f, name = "Feed " + f.get_slice(":", 1) })
			for d: Dictionary in machines: out.append({ id = "is " + d.id, name = d.name })
			for s: String in sensors: out.append({ id = s, name = sensors[s].name })
		"action":
			for d: Dictionary in machines: out.append({ id = "switch " + d.id, name = "Switch " + d.name })
			for f: String in game.power.feeds(): out.append({ id = "feed " + f, name = "Cut feed " + f.get_slice(":", 1) })
	return out

func measure(what: String) -> String: ## a real value as text, or "" if there is nothing to read
	var t := what.get_slice(" ", 1)
	match what.get_slice(" ", 0):
		"watts": return str(roundi(game.power.total()))
		"online": return str(game.devices().filter(func(d: Dictionary) -> bool: return game.kind(d).max > 0 and game.network.online(d)).size())
		"hour": return str(floori(game.state.hours))
		"air": return String.num(game.air.room(t), 1) if game.room.get_room(t) else ""
		"feed": return ("on" if game.power.feed_up(t) else "off") if t in game.power.feeds() else ""
		"is": return ("online" if game.network.online(game.device(t)) else "offline") if game.device(t) else ""
	return sensors[what].read.call() if sensors.has(what) else ""

## Work the room. The words "on" and "off" choose, anything else turns it over.
func do_in_room(what: String, said: String) -> String:
	if game.state.mode != "sandbox": return "That works in the sandbox only"
	var t := what.get_slice(" ", 1)
	var words := said.to_lower()
	match what.get_slice(" ", 0) if what else "":
		"switch":
			var d := game.device(t)
			if not d: return "That machine is gone"
			var on: bool = false if "off" in words else true if "on" in words else not d.on
			var r: Dictionary = game.act_as("lab", game.power.switch_on.bind(t, on))
			return ("Switched on" if on else "Switched off") if r.ok else r.why
		"feed":
			if t not in game.power.feeds(): return "That feed is gone"
			var back: bool = true if "on" in words and "off" not in words else false if "off" in words else game.faults.on("feed", t)
			game.act_as("lab", (game.faults.stop if back else game.faults.start).bind("feed", t))
			return "Feed on" if back else "Feed cut"
	return "Choose what to do first"

# ---------- what the player does ----------

func add(kind: String, at: Vector2, settings := {}, room := "") -> Dictionary:
	if not gadgets.has(kind): return Game.no("There is no such gadget.")
	if data.things.size() >= MOST: return Game.no("%d gadgets is the most." % MOST)
	game.mark()
	var g := _make(kind, at, settings, room)
	game.touch("lab")
	return Game.yes({ thing = g.id })
func _make(kind: String, at: Vector2, settings: Dictionary, room := "") -> Dictionary:
	var r := game.room.get_room(room)
	var g := { id = game.new_id("g"), kind = kind, room = r.id if r else "", x = 0.0, y = 0.0, p = {} }
	for s: Dictionary in gadgets[kind].settings:
		var usual: Variant = s.usual
		if s.sort in ["machine", "sensor", "action"]:
			var o := options(s.sort)
			if o: usual = o[mini(s.get("nth", 0), o.size() - 1)].id
		g.p[s.k] = _fit(s, settings.get(s.k, usual), usual)
	_put(g, at)
	data.things[g.id] = g
	return g
func _put(g: Dictionary, at: Vector2) -> void:
	var size := game.room.size(g.room) if game.room.get_room(g.room) else Vector2(20, 12)
	g.x = clampf(at.x, 0.0, size.x) if is_finite(at.x) else 0.0
	g.y = clampf(at.y, 0.0, size.y) if is_finite(at.y) else 0.0

func move(id: String, at: Vector2) -> void: ## marks as one drag. Call game.end_group() when the finger lifts
	if not thing(id): return
	game.mark("lab " + id)
	_put(thing(id), at)
	game.touch("lab")

func change(id: String, k: String, value: Variant) -> void:
	for s: Dictionary in gadgets[thing(id).kind].settings if thing(id) else []:
		if s.k != k: continue
		game.mark("lab %s %s" % [id, k])
		thing(id).p[k] = _fit(s, value, thing(id).p[k])
		game.touch("lab")

func remove(id: String) -> void:
	if not thing(id): return
	game.mark()
	data.things.erase(id)
	_now.erase(id)
	for w: Dictionary in data.wires.values(): if id in [w.a, w.b]: data.wires.erase(w.id)
	flying = flying.filter(func(f: Dictionary) -> bool: return data.wires.has(f.wire))
	game.touch("lab")

func clear() -> void:
	game.mark()
	_empty()
	game.touch("lab")
func _empty() -> void:
	data.things.clear()
	data.wires.clear()
	_now.clear()
	flying.clear()

func cannot_wire(a: String, b: String) -> String:
	if not thing(a) or not thing(b) or a == b: return "Pick two gadgets."
	if not gadgets[thing(a).kind].sends: return "%s has nothing to send." % gadgets[thing(a).kind].name
	if not gadgets[thing(b).kind].takes: return "%s cannot take anything in." % gadgets[thing(b).kind].name
	return "They are joined already." if data.wires.has("%s>%s" % [a, b]) else ""
func wire(a: String, b: String) -> Dictionary:
	var why := cannot_wire(a, b)
	if why: return Game.no(why)
	game.mark()
	var id := "%s>%s" % [a, b]
	data.wires[id] = { id = id, a = a, b = b }
	game.touch("lab")
	return Game.yes({ wire = id })
func cut(id: String) -> void:
	if not data.wires.has(id): return
	game.mark()
	data.wires.erase(id)
	flying = flying.filter(func(f: Dictionary) -> bool: return f.wire != id)
	game.touch("lab")

func act(id: String) -> void: ## press its button
	var g := thing(id)
	if g and gadgets[g.kind].has("act"): gadgets[g.kind].act[1].call(g)

## Pull one of a disk array's four disks, or put a blank one in.
func swap_disk(id: String, disk: int) -> void: if thing(id) and disk >= 0 and disk < Disks.N: game.mark(); on_disks(thing(id), func(a: Disks) -> void: a.swap(disk)); game.touch("lab")
func flip_bit(id: String, disk: int, byte: int, bit: int) -> void: if thing(id) and disk >= 0 and disk < Disks.N: game.mark(); on_disks(thing(id), func(a: Disks) -> void: a.flip(disk, byte, bit)); game.touch("lab")
func on_disks(g: Dictionary, work: Callable) -> void:
	var a := Disks.from_text(g.p.disks)
	work.call(a)
	g.p.disks = a.to_text()
	say(g, a.say())
	emit(g, { type = a.type, bytes = a.open().bytes })

## Tweezers: change one byte of a message on its way, usually with time stopped. f is one of `flying`.
func tweeze(f: Dictionary, byte: int, value: int) -> void:
	if byte < 0 or byte >= f.m.bytes.size(): return
	f.m = f.m.duplicate(true) # the copies on other wires stay as they were
	f.m.bytes[byte] = value & 255

# ---------- at work ----------

func say(g: Dictionary, text: String) -> void: now(g).say = text
## Send a message down every wire that starts here, or down one of them.
func emit(g: Dictionary, m: Dictionary, only := "") -> void:
	m = { type = m.type, bytes = m.bytes.slice(0, LONGEST) }
	now(g).last = m
	now(g).blink = clock
	for w: Dictionary in wires_from(g.id):
		if only and w.id != only: continue
		if flying.size() >= BUSY: full = true; return
		flying.append({ wire = w.id, m = m, k = 0.0 })

func tick(_hours: float, seconds: float) -> void:
	if not data.things: return
	clock += seconds
	if flying.size() < BUSY / 2: full = false
	var here: Array[Dictionary] = []
	for f in flying:
		f.k += seconds / TRAVEL
		if f.k >= 1.0: here.append(f)
	if here: flying = flying.filter(func(f: Dictionary) -> bool: return f.k < 1.0)
	for f in here:
		var w: Dictionary = data.wires.get(f.wire, {})
		var g := thing(w.b) if w else {}
		if not g: continue
		now(g).got = f.m
		now(g).blink = clock
		gadgets[g.kind].take.call(g, f.m, w.a)
	radio.step(seconds)
	for g: Dictionary in data.things.values(): if gadgets[g.kind].has("tick"): gadgets[g.kind].tick.call(g, seconds)

# ---------- saves ----------

## A setting as it may be, whatever comes in.
func _fit(s: Dictionary, v: Variant, usual: Variant) -> Variant:
	match s.sort:
		"number":
			if not (v is int or (v is float and is_finite(v))): return usual
			return clampi(roundi(clampf(v, -1.0e9, 1.0e9)), s.least, s.most)
		"choice":
			for o: Array in s.list: if typeof(o[0]) == typeof(v) and o[0] == v: return v
			return s.usual
		"hex":
			var h: String = v.to_lower() if v is String else ""
			return "".join(Array(h.left(9999).split("")).filter(func(c: String) -> bool: return c in "0123456789abcdef" and c != "")).left(s.digits).rpad(s.digits, "0")
		"disks": return Disks.from_text(v if v is String else "").to_text()
	return v.left(s.get("longest", 80)) if v is String else usual if usual is String else ""

func loaded() -> void:
	var things := {}
	for id in data.things:
		var g: Variant = data.things[id]
		if not id is String or not g is Dictionary or not g.get("kind") is String or not gadgets.has(g.kind) or things.size() >= MOST: continue
		var p: Dictionary = g.p if g.get("p") is Dictionary else {}
		var clean := { id = id, kind = g.kind, room = g.room if g.get("room") is String and game.room.get_room(g.room) else (game.room.rooms()[0].id if game.room.rooms() else ""), x = 0.0, y = 0.0, p = {} }
		for s: Dictionary in gadgets[g.kind].settings: clean.p[s.k] = _fit(s, p.get(s.k, s.usual), s.usual)
		_put(clean, Vector2(g.x if g.get("x") is float else 0.0, g.y if g.get("y") is float else 0.0))
		things[id] = clean
	data.things = things
	var wires: Array = data.wires.values()
	data.wires = {}
	for w: Variant in wires.slice(0, 2000):
		if w is Dictionary and w.get("a") is String and w.get("b") is String and not cannot_wire(w.a, w.b): data.wires["%s>%s" % [w.a, w.b]] = { id = "%s>%s" % [w.a, w.b], a = w.a, b = w.b }

# ---------- ready-made setups ----------

## kind, x, y (parts of the room), settings. Then wires, by place in the list.
const EXAMPLES := {
	secret = { name = "Pass a secret", about = "Change one key and the message turns to nonsense", things = [["note", .1, .4, { "text": "Meet me at rack 7" }], ["cipher", .3, .4], ["screen", .5, .2], ["cipher", .7, .4], ["screen", .9, .4]], wires = [[0, 1], [1, 2], [1, 3], [3, 4]] },
	repair = { name = "Beat a bad cable", about = "One screen shows the damage, the other the repair", things = [["draw", .08, .3], ["guard", .25, .3], ["bad", .42, .3, { "per": 60 }], ["guard", .6, .3, { "back": 1 }], ["screen", .8, .3], ["bad", .42, .7, { "per": 60 }], ["screen", .8, .7]], wires = [[0, 1], [1, 2], [2, 3], [3, 4], [0, 5], [5, 6]] },
	disks = { name = "Keep a picture on four disks", about = "Pull one and it still opens. Pull two and parts go missing", things = [["draw", .15, .4], ["array", .45, .4], ["screen", .78, .4]], wires = [[0, 1], [1, 2]] },
	order = { name = "Squeeze or scramble first?", about = "One order makes it short, the other does not", things = [["note", .08, .5, { "text": "tick tick tick tick tick tick tick tick tick tick" }], ["squeeze", .3, .3], ["cipher", .5, .3], ["screen", .7, .3], ["cipher", .3, .7], ["squeeze", .5, .7], ["screen", .7, .7]], wires = [[0, 1], [1, 2], [2, 3], [0, 4], [4, 5], [5, 6]] },
	remix = { name = "Hear what a picture sounds like", about = "The same bytes, played as notes", things = [["draw", .15, .4], ["cast", .4, .4], ["speaker", .65, .3], ["screen", .65, .65]], wires = [[0, 1], [1, 2], [0, 3]] },
	watch = { name = "An alarm for a dead feed", about = "A sensor, a rule and a lamp", things = [["sensor", .12, .4, { "what": "feed p1:A" }], ["only", .34, .4, { "op": "has", "v": "off" }], ["lamp", .6, .3, { "mode": "flash" }], ["speaker", .6, .6]], wires = [[0, 1], [1, 2], [1, 3]] },
	jam = { name = "Get past a jammer", about = "One radio stays on its channel. The other hops with a key", things = [["draw", .1, .5], ["tx", .33, .28], ["rx", .62, .28], ["screen", .88, .28], ["tx", .33, .75, { "hop": "fox" }], ["rx", .62, .75, { "hop": "fox" }], ["screen", .88, .75], ["jam", .5, .93, { "pw": 20 }]], wires = [[0, 1], [2, 3], [0, 4], [5, 6]] },
	aim = { name = "Aim a weak signal", about = "Barely any power. Turn the dish until it gets through", things = [["note", .1, .8, { "text": "Can you read this?" }], ["tx", .33, .8, { "band": 5500, "pw": -60, "beam": 12, "aim": 0 }], ["rx", .8, .25, { "band": 5500, "beam": 60, "aim": 225 }], ["screen", .8, .55]], wires = [[0, 1], [2, 3]] },
	space = { name = "Talk by satellite", about = "Up to space and back in a quarter of a second. One dish still has to find it", things = [["note", .1, .3, { "text": "Hello from space" }], ["sat", .36, .3, { "aim": 180 }], ["sat", .62, .3, { "aim": 172 }], ["screen", .88, .3]], wires = [[0, 1], [2, 3]] },
	spy = { name = "Find a hidden radio", about = "A scanner tunes the receiver by itself", things = [["clock", .1, .3, { "every": 4 }], ["tx", .35, .3, { "ch": 6 }], ["scan", .35, .75], ["rx", .62, .75], ["screen", .88, .75]], wires = [[0, 1], [2, 3], [3, 4]] },
	post = { name = "Send a real file", about = "It travels over your own cables, packet by packet", things = [["draw", .1, .3], ["send", .35, .3], ["screen", .62, .3], ["inbox", .35, .75], ["screen", .62, .75]], wires = [[0, 1], [1, 2], [3, 4]] },
}
func example(name: String, room := "", instead := false) -> Array: ## the ids, in the order of the list. One undo takes it all away. instead: clear the floor first
	if not EXAMPLES.has(name) or data.things.size() + EXAMPLES[name].things.size() > MOST: return []
	game.mark()
	if instead: _empty()
	var size := game.room.size(room)
	var ids: Array = EXAMPLES[name].things.map(func(t: Array) -> String: return _make(t[0], Vector2(t[1], t[2]) * size, t[3] if t.size() > 3 else {}, room).id)
	for w: Array in EXAMPLES[name].wires:
		var id := "%s>%s" % [ids[w[0]], ids[w[1]]]
		data.wires[id] = { id = id, a = ids[w[0]], b = ids[w[1]] }
	game.touch("lab")
	return ids
