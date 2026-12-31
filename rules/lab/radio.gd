class_name LabRadio extends RefCounted
## The radio gadgets of the Lab. They send real bytes through the same air as Wi-Fi, see Ether, so a jammer here also slows
## the phones in the building. Nothing is scripted: noise, walls, aim and everyone else on the frequency decide what arrives.

const BANDS := { 433: { name = "433 MHz", mhz = 433.5, width = 0.025, step = 0.025 }, 868: { name = "868 MHz", mhz = 868.3, width = 0.125, step = 0.125 },
	2450: { name = "2.4 GHz", mhz = 2412.0, width = 2.0, step = 8.0 }, 5500: { name = "5 GHz", mhz = 5190.0, width = 20.0, step = 85.0 } } ## eight channels each, across every Wi-Fi channel
const FAINT := -6.0 ## dB. Below this it is only hiss
const PIECE := 8 ## bytes that share one hop
## Television satellites stand still in the sky to the south. Which way to point, in degrees from the top of the plan.
const SATELLITES := { "Levant" = 152.0, "Meridian" = 180.0, "Ponant" = 208.0 }
const DISH := 2.1 ## degrees an 80 cm dish sees at 12 GHz
const SKY := 0.24 ## seconds up to 36,000 km and down again, at the speed of light

var lab: LabPart
var _on_way: Array = [] # messages by satellite: { m, sat, snr, from, left }
var _sent := {} # emitter id -> what the Ether knows, to see changes

func _init(l: LabPart) -> void:
	lab = l
	var g := Gadgets
	var tuning := [g.choice("band", "Frequency", 433, BANDS.keys().map(func(b: int) -> Array: return [b, BANDS[b].name]) + [[0, "Your own"]]),
		g.number("ch", "Channel", 1, 1, 8).merged({ unless = ["band", 0] }), g.number("mhz", "Centre", 446, 1, 30000, "MHz").merged({ when = ["band", 0] }), g.number("khz", "Width", 100, 1, 80000, "kHz").merged({ when = ["band", 0] })]
	var antenna := [g.choice("beam", "Antenna", 0, [[0, "All round"], [60, "Panel"], [12, "Dish"]]), g.number("aim", "Points to", 90, 0, 359, "°").merged({ unless = ["beam", 0], turns = true })]
	var power := g.choice("pw", "Power", 10, [[-60, "1 nW"], [-30, "1 µW"], [0, "1 mW"], [10, "10 mW"], [20, "100 mW"], [30, "1 W"]])
	var hop := g.words("hop", "Hop between channels with this key", "", 24).merged({ unless = ["band", 0] })
	var flick := func(t: Dictionary) -> void: t.p.on = 0 if t.p.on else 1; lab.now(t).blink = lab.clock; lab.game.touch("lab")
	var flicked := func(t: Dictionary, _m: Dictionary, _f: String) -> void: flick.call(t)
	var now_on := func(yes: String) -> Dictionary: return g.choice("on", "Now", 1, [[1, yes], [0, "Off"]])

	lab.gadget("tx", { name = "Radio sender", group = "Radio", about = "Puts messages on the air", takes = true, take = _queue, tick = _talk,
		settings = tuning + [power, g.choice("mod", "Speed", "qpsk", [["bpsk", "Careful"], ["qpsk", "Normal"], ["qam16", "Fast"]])] + antenna + [hop] })
	lab.gadget("rx", { name = "Radio receiver", group = "Radio", about = "Picks up a frequency, noise and all. A number sent to it changes the channel", takes = true, sends = true, settings = tuning + antenna + [hop],
		take = func(t: Dictionary, m: Dictionary, _f: String) -> void:
			var v := Bits.number(m)
			if is_nan(v): return lab.say(t, "Send it a channel, 1 to 8")
			t.p.ch = clampi(roundi(v), 1, 8)
			lab.say(t, "Now on channel %d" % t.p.ch) })
	lab.gadget("scan", { name = "Scanner", group = "Radio", about = "Shows eight channels at once and passes on the number of the loudest", sends = true, settings = [g.choice("band", "Frequency", 433, BANDS.keys().map(func(b: int) -> Array: return [b, BANDS[b].name]))] + antenna, tick = _scan })
	lab.gadget("meter", { name = "Radio meter", group = "Radio", about = "Measures how loud a frequency is, every second", sends = true, settings = tuning + antenna, tick = _measure })
	lab.gadget("jam", { name = "Jammer", group = "Radio", about = "Drowns out a frequency. A message switches it", takes = true, settings = tuning + [power, now_on.call("On")] + antenna, act = ["Switch", flick], take = flicked })
	lab.gadget("oven", { name = "Microwave oven", group = "Radio", about = "Leaks a little on 2.4 GHz, right on top of Wi-Fi", takes = true, settings = [now_on.call("Cooking")], act = ["Switch", flick], take = flicked })
	lab.gadget("wall", { name = "Wall", group = "Radio", about = "Blocks radio. Concrete blocks the most", settings = [g.choice("mat", "Made of", "brick", [["glass", "Glass"], ["dry", "Plaster"], ["brick", "Brick"], ["conc", "Concrete"]]), g.number("len", "Length", 2, 1, 20, "m"), g.choice("dir", "Direction", "v", [["v", "Upright"], ["h", "Across"]])] })
	lab.gadget("sat", { name = "Satellite dish", group = "Radio", about = "Stands on the roof. Turn it south until it finds a satellite. Any dish on the same one hears you, in any room", takes = true, sends = true,
		settings = [g.number("aim", "Points to", 170, 0, 359, "°").merged({ turns = true })], take = _uplink, tick = func(t: Dictionary, _s: float) -> void: lab.now(t).snr = sky(t).snr })
	lab.game.part("wireless").more_walls.append(walls)
	lab.game.changed.connect(func(_w: String) -> void: sync())

# ---------- questions ----------

## The slice of spectrum a gadget uses: { mhz, width }.
static func slice(g: Dictionary, channel := 0) -> Dictionary:
	if g.p.get("band", 0) == 0: return { mhz = float(g.p.get("mhz", 446)), width = g.p.get("khz", 100) / 1000.0 }
	var b: Dictionary = BANDS[g.p.band]
	return { mhz = b.mhz + ((channel if channel else g.p.ch) - 1) * b.step, width = b.width }
static func ear(g: Dictionary) -> Dictionary: return { aim = float(g.p.get("aim", 0)), beam = float(g.p.get("beam", 0)) }
## The channel for one piece of a message. Without a key it stays where it is.
static func channel(g: Dictionary, piece: int) -> int: return 1 + ("%s#%d" % [g.p.hop, piece]).md5_buffer()[0] % 8 if g.p.get("hop") and g.p.band else g.p.ch
## What a gadget transmits now, or {}.
func emitter(g: Dictionary) -> Dictionary:
	var e := { id = "lab " + g.id, x = g.x, y = g.y }.merged(ear(g))
	match g.kind:
		"tx":
			var a: Dictionary = lab.now(g).get("air", {})
			return e.merged(slice(g, channel(g, a.piece if a else 0))).merged({ pw = float(g.p.pw), on = not a.is_empty() })
		"jam": var s := slice(g); return e.merged({ mhz = s.mhz, width = s.width * 3, pw = float(g.p.pw), on = g.p.on == 1 })
		"oven": return e.merged({ mhz = 2450.0, width = 80.0, pw = 20.0, on = g.p.on == 1 })
	return {}
func air(room: String) -> Ether: return lab.game.part("wireless").ether_in(room)
func walls(room: String) -> Array:
	var out := []
	for g: Dictionary in lab.data.things.values():
		if g.kind != "wall" or g.room != room: continue
		var d := ends(g)
		out.append([d[0].x, d[0].y, d[1].x, d[1].y, g.p.mat])
	return out
static func ends(g: Dictionary) -> Array: ## the two ends of a wall
	var half: Vector2 = (Vector2.DOWN if g.p.dir == "v" else Vector2.RIGHT) * g.p.len / 2.0
	return [Vector2(g.x, g.y) - half, Vector2(g.x, g.y) + half]

## dBm of everything on a slice of spectrum, Wi-Fi too.
func loud(g: Dictionary, s: Dictionary) -> float:
	var e := air(g.room)
	var mw := e.power(g.x, g.y, s, "", ear(g))
	var w: WirelessPart = lab.game.part("wireless")
	for d: Dictionary in w.aps():
		if not lab.game.power.running(d) or w.place(d.id).room != g.room: continue
		var set := w.settings(d.id)
		var at := Wifi.slice_of(set)
		var lap: float = minf(s.mhz + s.width / 2.0, at.mhz + at.width / 2.0) - maxf(s.mhz - s.width / 2.0, at.mhz - at.width / 2.0)
		if lap > 0: mw += Wifi.milliwatts(e.level({ x = d.floor.x, y = d.floor.y, mhz = at.mhz, pw = set.pw + 3.0 }, g.x, g.y, ear(g))) * minf(1.0, lap / at.width)
	mw += Wifi.milliwatts(-168.0 + 10.0 * Wifi.log10(s.width * 1e6))
	return 10.0 * Wifi.log10(mw)
## Which satellite a dish sees best, and how well: { sat, snr }.
func sky(g: Dictionary) -> Dictionary:
	var best := { sat = "", snr = -30.0 }
	for s: String in SATELLITES:
		var off := absf(angle_difference(deg_to_rad(g.p.aim), deg_to_rad(SATELLITES[s])))
		var snr := 15.0 - 12.0 * pow(rad_to_deg(off) / DISH, 2.0) - (9.0 if lab.game.part("wild").data.rain else 0.0) # heavy rain swallows 12 GHz
		if snr > best.snr: best = { sat = s, snr = snr }
	return best

# ---------- at work ----------

## Tell the air what changed. Wi-Fi notices by itself.
func sync() -> void:
	var next := {}
	for g: Dictionary in lab.data.things.values():
		var e := emitter(g)
		if e: next[e.id] = [g.room, e]
	if next == _sent: return
	var loud_ones := func(all: Dictionary) -> Array: return all.values().filter(func(v: Array) -> bool: return v[1].on)
	var matters: bool = loud_ones.call(next) != loud_ones.call(_sent)
	for id: String in _sent: if not next.has(id) or next[id][0] != _sent[id][0]: air(_sent[id][0]).remove(id)
	for id: String in next: air(next[id][0]).add(next[id][1])
	_sent = next
	if matters: lab.game.part("wireless").refresh()

func _queue(g: Dictionary, m: Dictionary, _from: String) -> void:
	var q: Array = lab.now(g).get_or_add("queue", [])
	if q.size() < 8: q.append(m)
	else: lab.say(g, "Too much to send")

## A message on the air. It goes piece by piece, so what happens halfway only hurts the rest.
func _talk(g: Dictionary, seconds: float) -> void:
	var n := lab.now(g)
	if not n.get("air"):
		if not n.get("queue"): return
		var m: Dictionary = n.queue.pop_front()
		var bits: int = Ether.MOD[g.p.mod].bits
		var real: float = m.bytes.size() * 8 / (slice(g).width * 1e6 * bits)
		var pieces := maxi(1, ceili(m.bytes.size() / float(PIECE)))
		n.air = { m = m, t = 0.0, real = real, long = clampf(real, 0.9, 3.0), pieces = pieces, piece = 0, heard = {} }
		n.show = m
		sync()
		return
	var a: Dictionary = n.air
	a.t += seconds
	while a.piece < a.pieces and a.t >= (a.piece + 0.5) / a.pieces * a.long:
		_piece(g, a)
		a.piece += 1
		if g.p.hop and a.piece < a.pieces: sync()
	if a.t < a.long: return
	n.air = {}
	sync()
	var count := 0
	for id: String in a.heard:
		var r := lab.thing(id)
		var h: Dictionary = a.heard[id]
		if not r: continue
		lab.now(r).heard = h
		if h.snr < FAINT: lab.say(r, "Only noise: something else is on this frequency" if h.jammed else "Too faint to make out"); continue
		count += 1
		lab.say(r, "Received perfectly" if not h.flips else "%d of %d bits arrived wrong" % [h.flips, h.bytes.size() * 8])
		lab.emit(r, { type = a.m.type, bytes = h.bytes })
	lab.say(g, ("Heard by %d" % count if count else "Nobody heard it") + ", took %s" % time(a.real))
static func time(s: float) -> String: return "%.2f s" % s if s >= 1 else "%.1f ms" % (s * 1000) if s >= 0.001 else "%d µs" % ceili(s * 1e6)

func _piece(g: Dictionary, a: Dictionary) -> void:
	var e := air(g.room)
	e.walls = lab.game.part("wireless").walls(g.room)
	var mine := slice(g, channel(g, a.piece))
	var part: PackedByteArray = a.m.bytes.slice(a.piece * PIECE, a.piece * PIECE + PIECE)
	for r: Dictionary in lab.data.things.values():
		if r.kind != "rx" or r.room != g.room: continue
		var his := slice(r, channel(r, a.piece))
		var here: bool = absf(his.mhz - mine.mhz) < mine.width / 2.0 and his.width < mine.width * 4 and his.width > mine.width / 4 # tuned to the same place
		if not here and not a.heard.has(r.id) and not (r.p.hop or g.p.hop): continue
		var h: Dictionary = a.heard.get_or_add(r.id, { bytes = PackedByteArray(), flips = 0, snr = -99.0, rssi = -150.0, jammed = false, dots = [], from = g.id })
		var got := e.send("lab " + g.id, r.x, r.y, part, g.p.mod, 48, ear(r)) if here else {}
		if not got: # a piece on another channel: the receiver writes down hiss
			for i in part.size():
				var v := e.chance.randi() & 255
				h.bytes.append(v)
				h.flips += Bits.bits_off(PackedByteArray([v]), PackedByteArray([part[i]]))
			continue
		h.bytes.append_array(got.bytes)
		h.flips += got.flips
		h.jammed = h.jammed or got.jammed
		if got.snr > h.snr: h.snr = got.snr; h.rssi = got.rssi
		if h.dots.size() < 300: h.dots.append_array(got.dots)

func _uplink(g: Dictionary, m: Dictionary, _from: String) -> void:
	var s := sky(g)
	if s.snr < FAINT: return lab.say(g, "No satellite that way")
	if _on_way.size() > 60: return
	lab.say(g, "Up to %s" % s.sat)
	_on_way.append({ m = m, sat = s.sat, snr = s.snr, from = g.id, left = SKY, room = g.room })
func step(seconds: float) -> void:
	for w: Dictionary in _on_way:
		w.left -= seconds
		if w.left > 0: continue
		for g: Dictionary in lab.data.things.values():
			if g.kind != "sat" or g.id == w.from: continue
			var s := sky(g)
			if s.sat != w.sat or s.snr < FAINT: continue
			var snr := -10.0 * Wifi.log10(pow(10, -w.snr / 10.0) + pow(10, -s.snr / 10.0)) # noise on the way up and on the way down
			var h := air(g.room).noisy(w.m.bytes, snr, "qpsk", 256)
			lab.now(g).heard = h.merged({ snr = snr, jammed = false, rssi = 0.0 })
			lab.say(g, "Down from %s%s" % [s.sat, ", %d bits wrong" % h.flips if h.flips else ""])
			lab.emit(g, { type = w.m.type, bytes = h.bytes })
	_on_way = _on_way.filter(func(w: Dictionary) -> bool: return w.left > 0)
func clear() -> void: _on_way.clear()

func _every(g: Dictionary, seconds: float, gap: float) -> bool:
	var n := lab.now(g)
	n.t = n.get("t", gap) + seconds
	if n.t < gap: return false
	n.t = fmod(n.t, gap)
	return true
func _measure(g: Dictionary, seconds: float) -> void:
	if not _every(g, seconds, 1.0): return
	var v := roundi(loud(g, slice(g)))
	lab.now(g).show = Bits.text("%d dBm" % v)
	lab.emit(g, Bits.text(v))
func _scan(g: Dictionary, seconds: float) -> void:
	if not _every(g, seconds, 0.25): return
	var n := lab.now(g)
	n.bars = range(1, 9).map(func(c: int) -> float: return loud(g, slice(g, c)))
	var top: float = n.bars.max()
	var most: int = n.bars.find(top) + 1
	if top < -168.0 + 10.0 * Wifi.log10(BANDS[g.p.band].width * 1e6) + 6.0 or most == n.get("top", 0): return
	n.top = most
	lab.say(g, "Loudest: channel %d" % most)
	lab.emit(g, Bits.text(most))
