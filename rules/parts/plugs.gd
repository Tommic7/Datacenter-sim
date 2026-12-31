class_name PlugsPart extends Part
## Connectors: the real ones, and the player's own. One dictionary describes a port and the plug that fits it:
##
##   name     points: the outline, 3 to 24 corners from (0, 0) to (1, 1), clockwise. round: 0 sharp to 1 as round as it goes
##   w, h     size of the opening in mm
##   pins     [{ x, y, job, first }], x and y from 0 to 1. job: "data" (copper), "glass" or "power". first: longer, so it touches first
##   thick    of the contacts, in mm. metal: "gold", "silver" or "copper"
##   lock     what keeps the plug in, see LOCKS. features: see FEATURES. shell, inside: colours
##
## Real rules decide what it can do, and report(def) says why. A bad design still works, only worse.
## An own connector becomes a type of port, "own_…", in Catalog.PORT, and a block of ports for the workbench, "block_own_…".
## All numbers are guesses, shaped after real ones.

const LOCKS := { ## hold: how hard you have to pull, next to an ordinary clip
	"clip" = { name = "Clip", about = "Clicks in. Press it to let go.", hold = 1.0, price = 0.5 },
	"magnet" = { name = "Magnet", about = "Pulls itself in for the last bit. Comes off when someone trips over the cable.", hold = 0.4, price = 4.0 },
	"screw" = { name = "Screw ring", about = "Turn it tight. No pull gets it out.", hold = 6.0, price = 3.0 },
	"twist" = { name = "Twist and lock", about = "Push, then a quarter turn.", hold = 3.5, price = 2.0 },
	"lever" = { name = "Lever", about = "Fold it down and it holds.", hold = 3.0, price = 2.5 },
	"push" = { name = "Push and push again", about = "Push once to lock it, once more to free it.", hold = 1.5, price = 2.0 },
	"key" = { name = "Key", about = "Only comes out with the key.", hold = 100.0, price = 6.0 },
	"friction" = { name = "Just friction", about = "Nothing to break, and little to hold it.", hold = 0.5, price = 0.0 },
}
const FEATURES := {
	"shield" = { name = "Shield", about = "Metal all around keeps noise out. Copper goes four times as fast.", port = 8.0, plug = 3.0, lock = "port:shield" },
	"light" = { name = "Ring of light", about = "Lights up around the port when the link works.", port = 3.0, plug = 0.0, lock = "" },
	"boost" = { name = "Signal repair", about = "Cleans up a weak signal, so fast cables reach three times as far.", port = 30.0, plug = 6.0, lock = "port:boost" },
}
const JOBS := {
	"data" = { name = "Copper data", colour = "#d8a93c", lock = "" },
	"glass" = { name = "Glass fibre", colour = "#58b7e8", lock = "port:glass" },
	"power" = { name = "Power", colour = "#e0643c", lock = "port:power" },
}
const METALS := { "gold" = { name = "Gold", speed = 1.0, price = 1.0, colour = "#dcb04a" }, "silver" = { name = "Silver", speed = 1.1, price = 0.8, colour = "#d3d8df" }, "copper" = { name = "Copper", speed = 0.75, price = 0.3, colour = "#c77b4a" } }
const FEE := 800 ## for the mould
const MAX_PINS := 64
const MAX_CORNERS := 24
const LARGEST := Vector2(34, 30)
const SMALLEST := Vector2(3, 2.5)
const FASTEST := 800.0

## Shapes to begin with. Points only, everything after that is the player's.
const SHAPES := {
	"round" = { name = "Round", round = 1.0, sides = 12 },
	"oval" = { name = "Oval", round = 1.0, sides = 12, w = 18.0, h = 9.0 },
	"box" = { name = "Box", round = 0.2, points = [[0, 0], [1, 0], [1, 1], [0, 1]] },
	"hexagon" = { name = "Hexagon", round = 0.2, points = [[0.25, 0], [0.75, 0], [1, 0.5], [0.75, 1], [0.25, 1], [0, 0.5]] },
	"triangle" = { name = "Triangle", round = 0.2, points = [[0.5, 0], [1, 1], [0, 1]] },
	"d" = { name = "D shape", round = 0.2, points = [[0, 0], [1, 0], [0.88, 1], [0.12, 1]], w = 18.0, h = 9.0 },
	"flat" = { name = "Tiny and flat", round = 1.0, points = [[0, 0], [1, 0], [1, 1], [0, 1]], w = 9.0, h = 3.2 },
	"huge" = { name = "Huge", round = 0.2, points = [[0.12, 0], [0.88, 0], [1, 0.2], [1, 1], [0, 1], [0, 0.2]], w = 32.0, h = 26.0 },
	"two" = { name = "Two in one", round = 0.5, points = [[0, 0], [0.42, 0], [0.46, 0.3], [0.54, 0.3], [0.58, 0], [1, 0], [1, 1], [0.58, 1], [0.54, 0.7], [0.46, 0.7], [0.42, 1], [0, 1]], w = 24.0, h = 10.0 },
}

## Real connectors, in the same words. `type` is the port in the game that is one of these. gbps 0: it is not for data.
static var KNOWN: Dictionary = {
	"rj45" = _real("RJ45 network", [[0, 0], [1, 0], [1, 0.76], [0.76, 0.76], [0.76, 1], [0.24, 1], [0.24, 0.76], [0, 0.76]], 11.7, 8.6, [[8, "data", 0.1, 0.12, 0.88]], "clip", "Up to 10 Gb/s", "Eight copper wires in four twisted pairs, each touched by a springy gold contact. The clip snaps behind the edge.", { type = "rj45", round = 0.04, thick = 0.5 }),
	"sfp" = _real("SFP module", [[0, 0], [1, 0], [1, 1], [0, 1]], 13.7, 8.6, [[10, "data", 0.42, 0.14, 0.86], [10, "data", 0.58, 0.14, 0.86]], "lever", "10 to 25 Gb/s", "A cage that takes a small module. A laser in the module turns the signal into light, so a tired laser is swapped without opening the switch.", { type = "sfp", keyed = true, round = 0.05, thick = 0.5, shell = "#c9ccd2" }),
	"qsfp" = _real("QSFP module", [[0, 0], [1, 0], [1, 1], [0, 1]], 18.4, 8.6, [[19, "data", 0.42, 0.1, 0.9], [19, "data", 0.58, 0.1, 0.9]], "lever", "40 to 400 Gb/s", "Four lanes side by side in one module. Joins the big switches of a datacenter.", { keyed = true, round = 0.05, thick = 0.4, shell = "#c9ccd2" }),
	"osfp" = _real("OSFP module", [[0, 0], [1, 0], [1, 1], [0, 1]], 22.6, 13.0, [[30, "data", 0.66, 0.08, 0.92], [30, "data", 0.78, 0.08, 0.92]], "lever", "400 to 800 Gb/s", "Eight lanes. One module can burn 15 watts, so it wears its own cooling fins.", { round = 0.04, thick = 0.35, shell = "#c9ccd2" }),
	"lc" = _real("LC fibre", [[0, 0], [1, 0], [1, 1], [0, 1]], 12.8, 6.4, [[2, "glass", 0.5, 0.26, 0.74]], "clip", "Glass, 100 Gb/s and more", "Two ceramic tips, one sends and one listens. Light crosses from core to core, and one of those can be nine thousandths of a millimetre wide.", { type = "lc", keyed = true, round = 0.08, thick = 1.25, shell = "#e0a928" }),
	"mpo" = _real("MPO fibre", [[0, 0], [0.3, 0], [0.3, -0.0], [0.7, 0], [1, 0], [1, 1], [0, 1]], 9.6, 5.2, [[12, "glass", 0.5, 0.16, 0.84]], "push", "Glass, 400 Gb/s and more", "Twelve fibres in one tip, lined up by two steel pins.", { keyed = true, round = 0.12, thick = 0.25, shell = "#33a7a0" }),
	"c13" = _real("C13 power", [[0.14, 0], [0.86, 0], [1, 0.3], [1, 1], [0, 1], [0, 0.3]], 24.0, 16.4, [[1, "power", 0.32, 0.5, 0.5], [2, "power", 0.64, 0.21, 0.79]], "friction", "10 A", "The cord behind nearly every computer. The middle pin is earth, and it is longer so that it touches first.", { type = "c14", round = 0.12, thick = 2.0, shell = "#2b2f38" }),
	"c19" = _real("C19 power", [[0, 0], [1, 0], [1, 1], [0, 1]], 28.0, 20.0, [[1, "power", 0.28, 0.5, 0.5], [2, "power", 0.64, 0.22, 0.78]], "friction", "16 A", "For machines that are too hungry for a C13. Its contacts lie on their sides.", { round = 0.14, thick = 2.4, shell = "#2b2f38" }),
	"usb-a" = _real("USB-A", [[0, 0], [1, 0], [1, 1], [0, 1]], 12.5, 5.1, [[4, "data", 0.36, 0.16, 0.84], [5, "data", 0.6, 0.14, 0.86]], "friction", "Up to 10 Gb/s", "The outer contacts are longer, so power arrives before data. It only goes in one way up, usually on the third try.", { round = 0.05, thick = 0.9, shell = "#c9ccd2" }),
	"usb-c" = _real("USB-C", [[0, 0], [1, 0], [1, 1], [0, 1]], 8.4, 2.6, [[12, "data", 0.32, 0.13, 0.87], [12, "data", 0.68, 0.13, 0.87]], "friction", "Up to 80 Gb/s", "Twenty-four contacts, the same from both sides, so either way up is right.", { round = 1.0, thick = 0.25, shell = "#c9ccd2" }),
	"hdmi" = _real("HDMI", [[0, 0], [1, 0], [1, 0.55], [0.86, 1], [0.14, 1], [0, 0.55]], 14.0, 4.6, [[10, "data", 0.34, 0.1, 0.9], [9, "data", 0.6, 0.14, 0.86]], "friction", "Picture and sound, up to 48 Gb/s", "Nineteen contacts. The picture travels in four shielded pairs.", { round = 0.1, thick = 0.45, shell = "#c9ccd2" }),
	"dp" = _real("DisplayPort", [[0, 0], [1, 0], [1, 1], [0.14, 1], [0, 0.6]], 16.1, 4.8, [[10, "data", 0.34, 0.12, 0.88], [10, "data", 0.64, 0.16, 0.88]], "clip", "Picture and sound, up to 80 Gb/s", "One cut corner shows which way it goes. Two small hooks hold it.", { round = 0.06, thick = 0.45, shell = "#c9ccd2" }),
	"serial" = _real("Serial port (DE-9)", [[0, 0], [1, 0], [0.9, 1], [0.1, 1]], 17.0, 8.4, [[5, "data", 0.33, 0.18, 0.82], [4, "data", 0.67, 0.25, 0.75]], "screw", "About 0.1 Mb/s", "Slow and hard to kill. Switches still use the same signals to be set up by hand.", { round = 0.35, thick = 1.0, shell = "#b8bcc4" }),
	"parallel" = _real("Parallel port (DB-25)", [[0, 0], [1, 0], [0.95, 1], [0.05, 1]], 33.0, 8.4, [[13, "data", 0.33, 0.08, 0.92], [12, "data", 0.67, 0.11, 0.89]], "screw", "About 16 Mb/s", "Eight wires carry a whole letter at once. Printers used it before USB.", { round = 0.35, thick = 1.0, shell = "#d17ba6" }),
	"phone" = _real("Phone line (RJ11)", [[0, 0], [1, 0], [1, 0.76], [0.76, 0.76], [0.76, 1], [0.24, 1], [0.24, 0.76], [0, 0.76]], 9.7, 8.0, [[4, "data", 0.1, 0.26, 0.74]], "clip", "A voice, or 56 kb/s", "Looks like RJ45 and is narrower. Two of its wires are one phone line.", { round = 0.04, thick = 0.5 }),
	"coax" = _real("Coax", [], 11.0, 11.0, [[1, "data", 0.5, 0.5, 0.5]], "screw", "Television and radio, up to about 10 Gb/s", "One wire in the middle and a metal tube around it. The tube keeps the signal in and the noise out.", { round = 1.0, sides = 12, thick = 1.0, shell = "#c9ccd2" }),
	"audio" = _real("Audio jack (3.5 mm)", [], 3.5, 3.5, [[1, "data", 0.5, 0.5, 0.5]], "friction", "Sound", "Tip, ring and sleeve lie behind each other on one pin: left, right and the way back.", { round = 1.0, sides = 12, thick = 1.2, shell = "#2b2f38" }),
}

static func _real(name: String, points: Array, w: float, h: float, rows: Array, lock: String, speed: String, about: String, more := {}) -> Dictionary:
	var pins := []
	for r: Array in rows: for i: int in r[0]:
		pins.append({ x = lerpf(r[3], r[4], 0.5 if r[0] == 1 else i / float(r[0] - 1)), y = r[2], job = r[1], first = r[1] == "power" and r[0] == 1 })
	var out := { name = name, points = _points(points) if points else ring(more.get("sides", 12)), round = 0.1, w = w, h = h, pins = pins, thick = 0.6, metal = "gold", lock = lock, features = [], shell = "#3a404c", inside = "#14171d", words = speed, about = about, type = "" }
	out.merge(more, true)
	out.erase("sides")
	return out
static func _points(list: Array) -> Array: return list.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))
static func ring(sides: int) -> Array: return range(sides).map(func(i: int) -> Vector2: return Vector2(0.5, 0.5) + Vector2.from_angle(TAU * i / sides - PI / 2) * 0.5)

func order() -> int: return 3
func fresh() -> Dictionary: return { made = {} } ## id -> definition

# ---------- the shape ----------

static func corners(def: Dictionary) -> PackedVector2Array: ## in mm, from the middle
	var out := PackedVector2Array()
	for p: Vector2 in def.points: out.append((p - Vector2(0.5, 0.5)) * Vector2(def.w, def.h))
	return out

## The outline in mm around the middle, with its corners rounded.
static func outline(def: Dictionary) -> PackedVector2Array: return rounded(corners(def), def.round)
static func rounded(c: PackedVector2Array, by: float) -> PackedVector2Array:
	var n := c.size()
	var out := PackedVector2Array()
	for i in n:
		var a := (c[(i + n - 1) % n] - c[i]) / 2 * by
		var b := (c[(i + 1) % n] - c[i]) / 2 * by
		var r := minf(a.length(), b.length()) if n < 9 else INF # a many-sided ring becomes a true round
		a = a.limit_length(r)
		b = b.limit_length(r)
		if a.length() < 0.02 or b.length() < 0.02: out.append(c[i]); continue
		var steps := 10 if n < 9 else 5
		for s in steps + 1:
			var t := s / float(steps)
			var q := (c[i] + a).lerp(c[i], t).lerp(c[i].lerp(c[i] + b, t), t)
			if not out or out[-1].distance_to(q) > 0.01: out.append(q)
	if out.size() > 1 and out[0].distance_to(out[-1]) < 0.01: out.remove_at(out.size() - 1)
	return out

## [{ at, job, first }], in mm from the middle.
static func contacts_at(def: Dictionary) -> Array:
	return def.pins.map(func(p: Dictionary) -> Dictionary: return { at = Vector2(p.x - 0.5, p.y - 0.5) * Vector2(def.w, def.h), job = p.job, first = p.first })

static func simple(points: Array) -> bool: ## no edge crosses another, and it has some room inside
	var n := points.size()
	if n < 3: return false
	for i in n:
		if (points[i] as Vector2).distance_to(points[(i + 1) % n]) < 0.012: return false
		for j in range(i + 2, n):
			if i == 0 and j == n - 1: continue
			if Geometry2D.segment_intersects_segment(points[i], points[(i + 1) % n], points[j], points[(j + 1) % n]) != null: return false
	return absf(area(points)) > 0.2 and not Geometry2D.triangulate_polygon(PackedVector2Array(points)).is_empty()
static func area(points: Array) -> float:
	var sum := 0.0
	for i in points.size(): sum += (points[i] as Vector2).cross(points[(i + 1) % points.size()])
	return sum / 2

## Let the points fill the unit square again after a corner was pulled, and keep every contact where it was.
static func refit(def: Dictionary) -> void:
	var box := Rect2(def.points[0], Vector2.ZERO)
	for p: Vector2 in def.points: box = box.expand(p)
	var size := Vector2(clampf(def.w * box.size.x, SMALLEST.x, LARGEST.x), clampf(def.h * box.size.y, SMALLEST.y, LARGEST.y))
	def.points = def.points.map(func(p: Vector2) -> Vector2: return ((p - box.position) / box.size).clamp(Vector2.ZERO, Vector2.ONE))
	for p: Dictionary in def.pins:
		p.x = clampf((p.x - box.position.x) / box.size.x, 0, 1)
		p.y = clampf((p.y - box.position.y) / box.size.y, 0, 1)
	def.w = snappedf(size.x, 0.1)
	def.h = snappedf(size.y, 0.1)

## A stroke of the finger, in mm, as a closed shape. {} when it is no shape.
static func from_stroke(stroke: PackedVector2Array) -> Dictionary:
	if stroke.size() < 6: return {}
	var box := Rect2(stroke[0], Vector2.ZERO)
	for p in stroke: box = box.expand(p)
	if box.size.x < SMALLEST.x or box.size.y < SMALLEST.y: return {}
	var loose := 0.015
	var pts: Array = []
	while loose < 0.2: # leave out points that say nothing, until few enough are left to pull at
		pts = _thin(Array(stroke).map(func(p: Vector2) -> Vector2: return ((p - box.position) / box.size).clamp(Vector2.ZERO, Vector2.ONE)), loose)
		if pts.size() > 1 and (pts[0] as Vector2).distance_to(pts[-1]) < 0.12: pts.pop_back()
		if pts.size() <= 16: break
		loose *= 1.4
	if area(pts) < 0: pts.reverse()
	return { points = pts, w = clampf(box.size.x, SMALLEST.x, LARGEST.x), h = clampf(box.size.y, SMALLEST.y, LARGEST.y) } if simple(pts) else {}
static func _thin(pts: Array, loose: float) -> Array:
	if pts.size() < 3: return pts
	var far := 0.0
	var at := 0
	for i in range(1, pts.size() - 1):
		var gap := (pts[i] as Vector2).distance_to(pts[0]) if pts[0] == pts[-1] else Geometry2D.get_closest_point_to_segment(pts[i], pts[0], pts[-1]).distance_to(pts[i])
		if gap > far: far = gap; at = i
	if far < loose: return [pts[0], pts[-1]]
	return _thin(pts.slice(0, at + 1), loose).slice(0, -1) + _thin(pts.slice(at), loose)

## Make the right half the mirror of the left.
static func mirrored(points: Array) -> Array:
	var half := []
	var n := points.size()
	for i in n: # walk around, adding the crossings of the middle line
		var p: Vector2 = points[i]
		var q: Vector2 = points[(i + 1) % n]
		if p.x <= 0.5: half.append(p)
		if (p.x < 0.5 and q.x > 0.5) or (p.x > 0.5 and q.x < 0.5): half.append(p.lerp(q, (0.5 - p.x) / (q.x - p.x)))
	var start := 0 # begin at the lowest point of the middle line, so the left side runs upwards
	for i in half.size(): if is_equal_approx(half[i].x, 0.5) and half[i].y > (half[start].y if is_equal_approx(half[start].x, 0.5) else -1.0): start = i
	var left := half.slice(start) + half.slice(0, start)
	var out := left.duplicate()
	left.reverse()
	for p: Vector2 in left: if absf(p.x - 0.5) > 0.004: out.append(Vector2(1 - p.x, p.y))
	return out if simple(out) and out.size() <= MAX_CORNERS else points

## Does the plug also go in upside down?
static func either_way(def: Dictionary) -> bool:
	if def.get("keyed"): return false
	var o := outline(def)
	for p in o:
		var near := INF
		for i in o.size(): near = minf(near, Geometry2D.get_closest_point_to_segment(-p, o[i], o[(i + 1) % o.size()]).distance_to(-p))
		if near > 0.35: return false
	var c := contacts_at(def)
	return c.all(func(a: Dictionary) -> bool: return c.any(func(b: Dictionary) -> bool: return a.job == b.job and (a.at as Vector2).distance_to(-b.at) < 0.3))

# ---------- the contacts ----------

## Spread n contacts neatly inside the outline, as far apart as they go.
static func arrange(def: Dictionary, jobs: Array) -> void:
	var o := outline(def)
	var n := jobs.size()
	var best: Array = []
	var room := 0.0
	for rows in range(1, mini(n, 6) + 1):
		var spots := []
		for r in rows:
			var many := n / rows + (1 if r < n % rows else 0)
			var y: float = lerpf(-def.h / 2, def.h / 2, (r + 1.0) / (rows + 1))
			var span := _span(o, y)
			var edge := minf(1.0, (span.y - span.x) * 0.12)
			for i in many: spots.append(Vector2(lerpf(span.x + edge, span.y - edge, (i + 0.5) / many), y))
		var gap := INF
		for i in spots.size():
			gap = minf(gap, _to_edge(o, spots[i]) * 2)
			for j in i: gap = minf(gap, spots[i].distance_to(spots[j]))
		if gap > room * 1.05: room = gap; best = spots
	def.thick = snappedf(clampf(minf(def.thick, room * 0.5), 0.2, 3.0), 0.05)
	def.pins = []
	for i in n:
		var ends: bool = i == 0 or i == n - 1
		def.pins.append({ x = best[i].x / def.w + 0.5, y = best[i].y / def.h + 0.5, job = jobs[i], first = i == 0 if jobs[i] == "power" else ends and jobs[i] == "data" })
static func _span(o: PackedVector2Array, y: float) -> Vector2: ## left and right edge at this height
	var xs := []
	for i in o.size():
		var p := o[i]
		var q := o[(i + 1) % o.size()]
		if (p.y <= y) != (q.y <= y): xs.append(lerpf(p.x, q.x, (y - p.y) / (q.y - p.y)))
	xs.sort()
	return Vector2(xs[0], xs[-1]) if xs.size() > 1 else Vector2.ZERO
static func _to_edge(o: PackedVector2Array, p: Vector2) -> float: ## how far inside, negative outside
	var near := INF
	for i in o.size(): near = minf(near, Geometry2D.get_closest_point_to_segment(p, o[i], o[(i + 1) % o.size()]).distance_to(p))
	return near if Geometry2D.is_point_in_polygon(p, o) else -near

# ---------- what it can do ----------

## Everything a design comes to. notes: [{ text, pins, bad }], what holds it back and which contacts are to blame.
static func report(def: Dictionary) -> Dictionary:
	var out := { why = "", copper = 0.0, glass = 0.0, speed = 0.0, amps = 0.0, reach = 100.0, port_price = 0.0, plug_price = 0.0, max = 0.0, hold = LOCKS[def.lock].hold, fits = 1, either = either_way(def), hot = true, notes = [], dead = {} }
	var o := outline(def)
	var c := contacts_at(def)
	var metal: Dictionary = METALS[def.metal]
	var outside := []
	var touching := []
	for i in c.size():
		if _to_edge(o, c[i].at) < def.thick / 2 + 0.05: outside.append(i); out.dead[i] = true
		for j in i:
			var gap: float = c[i].at.distance_to(c[j].at) - def.thick
			if gap < (1.5 if c[i].job == "power" and c[j].job == "power" else 0.1): for k in [i, j]: if k not in touching: touching.append(k); out.dead[k] = true
	if outside: out.notes.append({ text = "%s in the wall and do nothing." % _many(outside.size(), "contact sticks", "contacts stick"), pins = outside, bad = true })
	if touching: out.notes.append({ text = "%s so close together that they short out. Move them apart or make them thinner." % _many(touching.size(), "contact is", "contacts are"), pins = touching, bad = true })
	var by := { data = [], glass = [], power = [] }
	for i in c.size(): if not out.dead.has(i): by[c[i].job].append(i)
	# copper: two contacts are one pair, and pairs that sit close disturb each other
	var tight := []
	var apart := []
	var shielded: bool = "shield" in def.features
	for n in by.data.size() / 2:
		var a: int = by.data[n * 2]
		var b: int = by.data[n * 2 + 1]
		var gap := INF
		for m: int in by.data: if m != a and m != b: for k in [a, b]: gap = minf(gap, c[k].at.distance_to(c[m].at) - def.thick)
		var clean := clampf(gap / 0.5, 0.1, 2.0)
		if clean < 0.95: tight.append_array([a, b])
		var together := clampf(3.0 / maxf(0.1, c[a].at.distance_to(c[b].at)), 0.3, 1.0)
		if together < 0.95: apart.append_array([a, b])
		out.copper += 2.5 * clean * together * metal.speed * (4.0 if shielded else 1.0)
	if tight: out.notes.append({ text = "%s too close to another pair. They hear each other, and that slows them down." % _many(tight.size() / 2, "pair sits", "pairs sit"), pins = tight, bad = true })
	if apart: out.notes.append({ text = "The two contacts of a pair sit far apart, so they pick up noise.", pins = apart, bad = true })
	if by.data.size() % 2: out.notes.append({ text = "One copper contact has no partner, so it does nothing.", pins = [by.data[-1]], bad = true })
	if by.data.size() > 1 and not shielded and not tight: out.notes.append({ text = "Noise from outside limits the copper now. A shield makes it four times as fast.", pins = [], bad = false })
	out.glass = by.glass.size() / 2 * 100.0
	if by.glass.size() % 2: out.notes.append({ text = "One fibre has no partner. Light needs one to go and one to come back.", pins = [by.glass[-1]], bad = true })
	out.copper = _nice(minf(out.copper, FASTEST))
	out.pairs = by.data.size() / 2
	out.glass = minf(out.glass, FASTEST)
	out.speed = minf(out.copper + out.glass, FASTEST)
	if by.power.size() > 1:
		out.amps = snappedf(minf(16.0, by.power.size() / 2 * def.thick * 5.0), 0.5)
		if out.amps < 10.0: out.notes.append({ text = "These pins carry %s A. A full 10 A needs pins of 2 mm, or more of them." % out.amps, pins = by.power, bad = true })
	elif by.power: out.notes.append({ text = "Power needs a way in and a way out, so at least two pins.", pins = by.power, bad = true })
	out.hot = by.glass.size() > 0 and not by.data and not by.power or (by.data + by.power).any(func(i: int) -> bool: return c[i].first)
	if not out.hot: out.notes.append({ text = "Nothing touches first, so plugging it in makes a running machine restart.", pins = [], bad = false })
	if out.copper > 10.0 and not out.glass: out.reach = maxf(3.0, floorf(1000.0 / out.copper))
	if "boost" in def.features: out.reach *= 3
	if out.copper > 10.0 and not out.glass: out.notes.append({ text = "Copper this fast fades. It reaches %d m." % out.reach, pins = [], bad = false })
	out.fits = clampi(floori(38.0 / (def.w + 4.0)) * floori(34.0 / (def.h + 4.0)), 1, 8) if not by.power else 1
	var extra := 0.0
	for f: String in def.features: extra += FEATURES[f].port
	out.port_price = 3.0 + c.size() * 0.3 * metal.price + pow(out.speed, 0.8) * 10.0 + out.amps * 12.0 + extra + LOCKS[def.lock].price
	out.plug_price = 1.0 + c.size() * 0.15 * metal.price * maxf(1.0, def.thick) + LOCKS[def.lock].price + out.glass * 0.06
	for f: String in def.features: out.plug_price += FEATURES[f].plug
	out.max = 0.5 + 0.35 * pow(out.copper, 0.75) + 0.24 * pow(out.glass, 0.75)
	if by.power and out.amps > 0 and (by.data or by.glass): out.why = "Power and signals in one plug is not possible yet."
	elif out.speed <= 0 and out.amps <= 0: out.why = "Nothing in it works yet."
	return out
static func _many(n: int, one: String, more: String) -> String: return "One %s" % one if n == 1 else "%d %s" % [n, more]
static func _nice(x: float) -> float: return snappedf(x, 0.1) if x < 10 else roundf(x)
static func speed_text(gbps: float) -> String: return "%s Gb/s" % (str(gbps) if gbps < 10 and gbps != roundf(gbps) else str(int(gbps)))

# ---------- for the catalog and the wiring ----------

## What a type of port carries: copper and glass in Gb/s, amps.
static func gives(type: String) -> Dictionary:
	match type:
		"rj45": return { copper = 10.0, glass = 0.0, amps = 0.0, pairs = 4 }
		"sfp", "lc": return { copper = 0.0, glass = 100.0, amps = 0.0 }
		"c13", "c14": return { copper = 0.0, glass = 0.0, amps = 10.0 }
	return Catalog.PORT.get(type, {}).get("report", { copper = 0.0, glass = 0.0, amps = 0.0 })
static func is_own(type: String) -> bool: return Catalog.PORT.get(type, {}).has("own")
static func def_of(type: String) -> Dictionary: ## how to draw this type of port
	if is_own(type): return Catalog.PORT[type].own
	return KNOWN[{ c14 = "c13" }.get(type, type)]
## Gb/s that two ports and the cable between them can do.
static func link_speed(a: String, b: String) -> float:
	var p := gives(a)
	var q := gives(b)
	return minf(p.copper, q.copper) + minf(p.glass, q.glass)
static func hold_of(type: String) -> float: return LOCKS[def_of(type).lock].hold if is_own(type) else 1.0

# ---------- making one ----------

static func blank() -> Dictionary:
	var out := { name = "", points = ring(12), round = 1.0, w = 12.0, h = 12.0, pins = [], thick = 0.6, metal = "gold", lock = "clip", features = [], shell = "#3a404c", inside = "#14171d" }
	arrange(out, _list("data", 8))
	return out
static func _list(job: String, n: int) -> Array:
	var out := []
	for i in n: out.append(job)
	return out

## What comes from a save, a code or the editor: only what makes sense, or {}.
static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary: return {}
	var base := blank()
	var out := {}
	for f: String in base:
		var v: Variant = raw.get(f)
		if v is int and base[f] is float: v = float(v)
		if typeof(v) != typeof(base[f]) or (v is float and not is_finite(v)): return {}
		out[f] = v
	if out.w < SMALLEST.x - 0.01 or out.h < SMALLEST.y - 0.01 or out.w > LARGEST.x + 0.01 or out.h > LARGEST.y + 0.01 or out.round < 0 or out.round > 1 or out.thick < 0.2 or out.thick > 3.0: return {}
	if not METALS.has(out.metal) or not LOCKS.has(out.lock) or not LooksPart.good(out.shell) or not LooksPart.good(out.inside): return {}
	if out.points.size() > MAX_CORNERS or out.pins.size() > MAX_PINS or not out.points.all(func(p: Variant) -> bool: return p is Vector2 and p.is_finite() and p == p.clamp(Vector2.ZERO, Vector2.ONE)) or not simple(out.points): return {}
	var pins := []
	for p: Variant in out.pins:
		if not (p is Dictionary and p.get("x") is float and p.get("y") is float and is_finite(p.x) and is_finite(p.y) and JOBS.has(p.get("job")) and p.get("first") is bool): return {}
		pins.append({ x = clampf(snappedf(p.x, 0.0001), 0, 1), y = clampf(snappedf(p.y, 0.0001), 0, 1), job = p.job, first = p.first })
	out.pins = pins
	out.points = out.points.map(func(p: Vector2) -> Vector2: return p.snappedf(0.0001))
	var features := []
	for f: String in FEATURES: if f in out.features: features.append(f)
	out.features = features
	out.name = out.name.strip_edges().left(24)
	return out

## The same design has the same id everywhere, so two copies of a port still fit each other.
static func id_of(def: Dictionary) -> String: return "own_" + JSON.stringify(JSON.from_native(def), "", true, true).sha1_text().left(12)

## Know these connectors: called for a save too, before anything in it is checked.
func sorts_in(state: Dictionary) -> Dictionary:
	var out := {}
	var made: Variant = state.parts.get("plugs", {}).get("made")
	if not made is Dictionary: return out
	for id: Variant in made.keys():
		var def := clean(made[id])
		if not def or not def.name or id_of(def) != id or report(def).why: made.erase(id); continue
		def.shop = made[id].get("shop") != false
		made[id] = def
		Catalog.PORT[id] = { size = Vector2(def.w, def.h), name = def.name + " port", own = def, report = report(def) }
		out["block_" + id] = _block(id, def)
	return out

func _block(id: String, def: Dictionary) -> Dictionary:
	var r := report(def)
	var power: bool = r.amps > 0
	var cols := clampi(floori(38.0 / (def.w + 4.0)), 1, r.fits)
	var rows := ceili(r.fits / float(cols))
	var ports := []
	for x in cols: for y in rows: if ports.size() < r.fits:
		ports.append([id, 20.0 + (x - (cols - 1) / 2.0) * minf(def.w + 4.0, 38.0 / cols) - def.w / 2, Catalog.U / 2 + (y - (rows - 1) / 2.0) * (def.h + 4.0) - def.h / 2, "extra power inlet" if power else "%s %d" % ["port" if r.copper else "fibre port", ports.size() + 1], r.speed])
	return { goes = "bay", name = "%s inlet" % def.name if power else "%d × %s" % [r.fits, def.name], about = "Your own port. %s" % ("%s A." % r.amps if power else speed_text(r.speed) + " each."),
		price = roundi((25.0 + r.fits * r.port_price) / 5.0) * 5, idle = (5.0 if power else r.max * r.fits * 0.4), max = (8.0 if power else r.max * r.fits), kg = 0.3, lock = "", ports = ports, own = id, shop = def.shop }

## The first thing in this design that has to be researched, as a sentence, or "".
func locked(def: Dictionary) -> String:
	for p: Dictionary in def.pins: if JOBS[p.job].lock and game.lock_reason(JOBS[p.job].lock): return game.lock_reason(JOBS[p.job].lock)
	for f: String in def.features: if FEATURES[f].lock and game.lock_reason(FEATURES[f].lock): return game.lock_reason(FEATURES[f].lock)
	return ""

func make(raw: Dictionary) -> Dictionary:
	var why := game.lock_reason("tool:port")
	var def := clean(raw)
	if not why and not def: why = "This shape crosses itself or has no room inside."
	if not why and not def.name: why = "Give your port a name first."
	if not why: why = report(def).why
	if not why: why = locked(def)
	var id := id_of(def) if def else ""
	if not why and data.made.has(id) and data.made[id].shop: why = "You already have exactly this port."
	if not why and data.made.values().any(func(d: Dictionary) -> bool: return d.shop and d.name.to_lower() == def.name.to_lower()): why = "You already have a port with that name."
	if not why: why = game.money.cannot(FEE)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(FEE, def.name)
	def.shop = true
	data.made[id] = def
	game.bench.learn(game.state)
	game.touch("plug")
	game.happened.emit("port_made", { design = id }) # data.made[id]
	return Game.yes({ type = id, sort = "block_" + id })

## Ports in use keep working, only the shop stops selling them.
func drop(id: String) -> Dictionary:
	if not data.made.has(id): return Game.no("That port is already gone.")
	game.mark()
	data.made[id].shop = false
	var rest := game.state.duplicate()
	rest.parts = game.state.parts.duplicate()
	rest.parts.erase("plugs")
	if not ChipsPart._mentions(rest, "block_" + id): data.made.erase(id)
	game.bench.learn(game.state)
	game.touch("plug")
	return Game.yes()

# ---------- sharing ----------

static func to_code(def: Dictionary) -> String:
	var pins: Array = def.pins.map(func(p: Dictionary) -> Array: return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), JOBS.keys().find(p.job), int(p.first)])
	var points: Array = def.points.map(func(p: Vector2) -> Array: return [snappedf(p.x, 0.001), snappedf(p.y, 0.001)])
	return "PORT-" + Marshalls.utf8_to_base64(JSON.stringify([1, def.name, points, snappedf(def.round, 0.01), def.w, def.h, pins, def.thick, def.metal, def.lock, def.features, def.shell, def.inside])).replace("=", "")
static func from_code(code: String) -> Dictionary:
	code = code.strip_edges()
	if not code.begins_with("PORT-") or code.length() > 8000: return {}
	code = code.trim_prefix("PORT-")
	if RegEx.create_from_string("[^A-Za-z0-9+/]").search(code): return {}
	while code.length() % 4: code += "="
	var read := JSON.new()
	if read.parse(Marshalls.base64_to_utf8(code)) != OK: return {}
	var v: Variant = read.data
	if not v is Array or v.size() != 13 or v[0] != 1.0 or not v[2] is Array or not v[6] is Array: return {}
	var number := func(x: Variant) -> bool: return x is float
	if not v[2].all(func(p: Variant) -> bool: return p is Array and p.size() == 2 and p.all(number)): return {}
	if not v[6].all(func(p: Variant) -> bool: return p is Array and p.size() == 4 and p.all(number) and p[2] >= 0 and p[2] < JOBS.size()): return {}
	return clean({ name = v[1], points = _points(v[2]), round = v[3], w = v[4], h = v[5], thick = v[7], metal = v[8], lock = v[9], features = v[10], shell = v[11], inside = v[12],
		pins = v[6].map(func(p: Array) -> Dictionary: return { x = p[0], y = p[1], job = JOBS.keys()[int(p[2])], first = p[3] > 0 }) })

# ---------- in the running game ----------

func begin() -> void: game.happened.connect(_on_happened)
func _on_happened(what: String, info: Dictionary) -> void:
	if what != "connected" or game.rules.start_seconds <= 0: return
	var c := game.cable(info.cable)
	if not c: return
	for ref: String in [c.a, c.b]: # a sudden jolt on contacts that all touch at once
		var type: String = game.gear.port(ref).get("type", "")
		var d := game.gear.owner(ref)
		if is_own(type) and not Catalog.PORT[type].report.hot and not Catalog.is_power(type) and game.power.running(d) and game.power.inlets(d): game.power.data.starting[d.id] = game.rules.start_seconds

func loaded() -> void: game.bench.learn(game.state)
func undone(_was: Dictionary) -> void: game.bench.learn(game.state)
