class_name Wifi
## Who hears which access point, and how fast.
## Received power = transmit power + antenna gain - path loss - walls. Path loss is the free-space loss at one metre
## plus 10 n log10(distance), with n = 2.2 indoors. Wall losses are typical survey figures, not measurements of a real building.
## Places are in metres. A wall is [x1, y1, x2, y2, sort]. An access point is { id, x, y, band, ch, pw } with pw in dBm.

const WALL := { ## dB lost at 2.4 and 5 GHz
	"glass": { "name": "glass", 2: 2.0, 5: 3.0 }, "dry": { "name": "plasterboard", 2: 3.0, 5: 4.0 }, "brick": { "name": "brick", 2: 7.0, 5: 12.0 },
	"conc": { "name": "concrete", 2: 13.0, 5: 23.0 }, "rack": { "name": "a rack", 2: 9.0, 5: 13.0 },
}
const BAND := {
	2: { "name": "2.4 GHz", "mhz": 2437.0, "ch": [1, 6, 11], "width": 20.0, "floor": -95.0 },
	5: { "name": "5 GHz", "mhz": 5500.0, "ch": [36, 52, 100, 149], "width": 80.0, "floor": -89.0 },
}
const JOIN := -80.0 ## weaker than this and a device does not join
const GAIN := 3.0
## Signal-to-noise needed for each 802.11ax rate, and the rate in Mb/s for two streams in 20 MHz. 80 MHz carries 4.19 times as much.
const RATE := [[4, 17.2], [7, 34.4], [10, 51.6], [13, 68.8], [17, 103.2], [21, 137.6], [23, 154.9], [25, 172.1], [30, 206.5], [32, 229.4], [35, 258.1], [38, 286.8]]

static func log10(x: float) -> float: return log(x) / log(10.0)
static func milliwatts(dbm: float) -> float: return pow(10.0, dbm / 10.0)

static func crosses(w: Array, a: Vector2, b: Vector2) -> bool:
	var r := b - a
	var from := Vector2(w[0], w[1])
	var s := Vector2(w[2], w[3]) - from
	var d := r.cross(s)
	if absf(d) < 1e-9: return false
	var t := (from - a).cross(s) / d
	var u := (from - a).cross(r) / d
	return t > 0 and t < 1 and u >= 0 and u <= 1
static func through(a: Vector2, b: Vector2, walls: Array) -> Array: return walls.filter(func(w: Array) -> bool: return crosses(w, a, b))
static func path_loss(mhz: float, metres: float) -> float: return 20.0 * log10(mhz) - 27.55 + 22.0 * log10(maxf(0.5, metres))
static func rssi(ap: Dictionary, x: float, y: float, walls: Array) -> float:
	var a := Vector2(ap.x, ap.y)
	var b := Vector2(x, y)
	var p: float = ap.pw + GAIN - path_loss(BAND[ap.band].mhz, a.distance_to(b))
	for w: Array in through(a, b, walls): p -= WALL[w[4]][ap.band]
	return p
## The exact slice of spectrum a channel uses.
static func slice_of(ap: Dictionary) -> Dictionary: return { mhz = 2407.0 + 5 * ap.ch if ap.band == 2 else 5030.0 + 5 * ap.ch, width = BAND[ap.band].width }

## Which access point a device joins: { ap, rssi, snr, rate, share }, or {}. `aps` are the powered ones.
## `device` is { x, y, only2 }. `ether`, if given, adds everything else that transmits.
static func join(device: Dictionary, aps: Array, walls: Array, ether: Ether = null) -> Dictionary:
	var best := {}
	var top := -INF
	var heard := []
	for a: Dictionary in aps:
		if a.band == 5 and device.get("only2", false): continue
		var p := rssi(a, device.x, device.y, walls)
		heard.append([a, p])
		var liking := p + (8.0 if a.band == 5 and p > -70 else 0.0) # 5 GHz is faster, so a device picks it when it is strong enough
		if liking > top: top = liking; best = { a = a, p = p }
	if not best or best.p < JOIN: return {}
	var noise := milliwatts(BAND[best.a.band].floor) + (ether.power(device.x, device.y, slice_of(best.a)) if ether else 0.0)
	var snr: float = best.p - 10.0 * log10(noise)
	if snr < 2: return {}
	var share := 0
	for h: Array in heard: if h[0].id != best.a.id and h[0].band == best.a.band and h[0].ch == best.a.ch and h[1] > -82: share += 1
	var rate := 8.6
	for r: Array in RATE: if snr >= r[0]: rate = r[1]
	return { ap = best.a.id, rssi = best.p, snr = snr, rate = rate * (4.19 if best.a.band == 5 else 1.0) / (1 + share), share = share }

static func word(p: float) -> String: return "excellent" if p > -55 else "good" if p > -67 else "fair" if p > -75 else "weak" if p > JOIN else "none"
