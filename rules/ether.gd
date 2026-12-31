class_name Ether extends RefCounted
## Everything that transmits besides Wi-Fi: beacons, walkie-talkies, microwave ovens, jammers. It carries real bytes as
## real symbols with real noise. An emitter is { id, x, y, mhz, width, pw, on } with pw in dBm and width in MHz.

const MOD := { bpsk = { name = "BPSK", bits = 1 }, qpsk = { name = "QPSK", bits = 2 }, qam16 = { name = "16-QAM", bits = 4 } }

var walls: Array = []
var list := {} ## id -> emitter
var chance := RandomNumberGenerator.new()

func add(e: Dictionary) -> Dictionary:
	var q := { x = 0.0, y = 0.0, mhz = 446.0, width = 0.0125, pw = 20.0, on = true }.merged(e, true)
	list[q.id] = q
	return q
func remove(id: String) -> void: list.erase(id)

## What a wall costs at any frequency, from its 2.4 and 5 GHz figures.
static func wall_loss(sort: String, mhz: float) -> float:
	var w: Dictionary = Wifi.WALL[sort]
	return w[2] * pow(mhz / 2437.0, minf(log(w[5] / w[2]) / log(5500.0 / 2437.0), 1.2))
## What an antenna adds towards something `off` degrees from where it points, in dB. beam is its width in degrees, 0 for all round.
## A narrow beam is a strong one, and behind it there is next to nothing.
static func gain(beam: float, off: float) -> float:
	if beam <= 0: return 0.0
	var best := 10.0 * Wifi.log10(26000.0 / (beam * beam))
	return best - minf(12.0 * pow(off / beam, 2.0), best + 15.0)
## Degrees from the top of the plan, clockwise, between where something points and where b is.
static func off_aim(aim: float, a: Vector2, b: Vector2) -> float: return absf(rad_to_deg(angle_difference(deg_to_rad(aim), (b - a).angle() + PI / 2)))
## dBm arriving at x, y. An emitter may have { aim, beam }, and so may whoever listens: ear.
func level(e: Dictionary, x: float, y: float, ear := {}) -> float:
	var a := Vector2(e.x, e.y)
	var b := Vector2(x, y)
	var p: float = e.pw - Wifi.path_loss(e.mhz, a.distance_to(b))
	if e.get("beam", 0): p += gain(e.beam, off_aim(e.aim, a, b))
	if ear.get("beam", 0): p += gain(ear.beam, off_aim(ear.aim, b, a))
	for w: Array in Wifi.through(a, b, walls): p -= wall_loss(w[4], e.mhz)
	return p
## Total milliwatts falling inside a slice of spectrum { mhz, width }, leaving out one emitter.
func power(x: float, y: float, slice: Dictionary, skip := "", ear := {}) -> float:
	var mw := 0.0
	for e: Dictionary in list.values():
		if not e.on or e.id == skip: continue
		var lap := minf(slice.mhz + slice.width / 2.0, e.mhz + e.width / 2.0) - maxf(slice.mhz - slice.width / 2.0, e.mhz - e.width / 2.0)
		if lap > 0: mw += Wifi.milliwatts(level(e, x, y, ear)) * minf(1.0, lap / e.width)
	return mw
## How well x, y hears an emitter: thermal noise in its bandwidth, a 6 dB receiver, and everyone else on the frequency.
## { rssi, snr, jammed }, or {} when it is silent.
func hear(id: String, x: float, y: float, ear := {}) -> Dictionary:
	var e: Dictionary = list.get(id, {})
	if not e or not e.on: return {}
	var ground := Wifi.milliwatts(-174.0 + 10.0 * Wifi.log10(e.width * 1e6) + 6.0)
	var others := power(x, y, e, id, ear)
	var p := level(e, x, y, ear)
	return { rssi = p, snr = p - 10.0 * Wifi.log10(ground + others), jammed = others > ground }
## The signals at a spot, strongest first, for a spectrum display.
func scan(x: float, y: float) -> Array:
	var out := []
	for e: Dictionary in list.values(): if e.on: out.append({ id = e.id, mhz = e.mhz, width = e.width, rssi = level(e, x, y) })
	return Net.ordered(out, func(s: Dictionary) -> float: return -s.rssi)

## Send bytes from an emitter to x, y. Each group of bits becomes a point, noise moves the point, and the receiver reads
## the nearest one. Nothing is scripted: a weak or jammed signal garbles the message by itself.
## { bytes, flips, ok, ber, dots: [[i, q, read right]] } on top of what hear gives, or {}.
func send(id: String, x: float, y: float, bytes: PackedByteArray, mod := "qpsk", show := 256, ear := {}) -> Dictionary:
	var h := hear(id, x, y, ear)
	return h.merged(noisy(bytes, h.snr, mod, show)) if h else {}
## The same for any link of which the signal-to-noise ratio is known: { bytes, flips, ok, ber, dots }.
func noisy(bytes: PackedByteArray, snr: float, mod := "qpsk", show := 256) -> Dictionary:
	var out := PackedByteArray()
	out.resize(bytes.size())
	var dots := []
	var sd := sqrt(pow(10.0, -snr / 10.0) / 2.0)
	var b: int = MOD[mod].bits
	var flips := 0
	var steps := [-3.0, -1.0, 3.0, 1.0]
	var unit := sqrt(10.0)
	for n in bytes.size():
		var s := 8 - b
		while s >= 0:
			var g := (bytes[n] >> s) & ((1 << b) - 1)
			var i := 0.0
			var q := 0.0
			match b:
				1: i = 1.0 if g else -1.0
				2:
					i = sqrt(0.5) if g & 2 else -sqrt(0.5)
					q = sqrt(0.5) if g & 1 else -sqrt(0.5)
				4:
					i = steps[g >> 2] / unit
					q = steps[g & 3] / unit
			i += chance.randfn() * sd
			q += chance.randfn() * sd
			var r := 0
			match b:
				1: r = 1 if i > 0 else 0
				2: r = (2 if i > 0 else 0) | (1 if q > 0 else 0)
				4: r = (_near(i * unit) << 2) | _near(q * unit)
			out[n] |= r << s
			var d := r ^ g
			while d:
				flips += d & 1
				d >>= 1
			if dots.size() < show: dots.append([i, q, r == g])
			s -= b
	return { bytes = out, flips = flips, ok = flips == 0, ber = float(flips) / maxf(1, bytes.size() * 8), dots = dots }
static func _near(v: float) -> int: return 0 if v < -2 else 1 if v < 0 else 3 if v < 2 else 2
