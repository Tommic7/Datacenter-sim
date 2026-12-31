class_name MachineArt extends RefCounted
## How one sort of machine looks. Files in drawing/machines/ extend this; the file name is a kind ("carrier") or a sort ("server").
## Everything is worked out from the machine's numbers (k), so a machine a player designed gets a proper face too.

const U := Catalog.U
const W := Catalog.W
static var _found: Dictionary = {}

func front(_p: Pen, _g: Game, _d: Dictionary, _k: Dictionary) -> void: pass
func rear(_p: Pen, _g: Game, _d: Dictionary, _k: Dictionary) -> void: pass
## Small lights, drawn again and again on top. t is seconds.
func lights(_p: Pen, _g: Game, _d: Dictionary, _k: Dictionary, _face: String, _t: float) -> void: pass

static func of(k: Dictionary) -> MachineArt:
	for name: String in [k.kind, k.sort, "passive"]:
		if not _found.has(name): _found[name] = load("res://drawing/machines/%s.gd" % name).new() if ResourceLoader.exists("res://drawing/machines/%s.gd" % name) else null
		if _found[name]: return _found[name]
	return null

# ---------- parts of machines, for every file to use ----------

static func face_of(d: Dictionary, own: Color = Look.c.face) -> Color: return Look.paint(d, own)
static func light_of(d: Dictionary) -> Color: return Color.from_string(d.get("light", ""), Look.c.live) if d.get("light") else Look.c.live

## The plate with its two mounting ears.
static func plate(p: Pen, h: float, colour: Color) -> void:
	p.rect(&"enamel", Rect2(0, 0.6, W, h - 1.2), colour, 2, 1)
	var fold := Color(Look.shade(colour, -0.2), 0.7)
	for x: float in [16.0, W - 16.8]: p.rect(&"enamel", Rect2(x, 2, 0.8, h - 4), fold)
	for x: float in [8.0, W - 8]: for y: float in [8.0, h - 8]: screw(p, Vector2(x, y), colour)
static func screw(p: Pen, at: Vector2, on: Color) -> void:
	if p.px > 1.6: return
	if Look.k.vent == "line": p.to.draw_arc(at, 2.3, 0, TAU, 16, Look.c.outline, maxf(0.7, p.px), true); return
	p.circle(at, 2.5, Look.shade(on, -0.22 if Look.bright(on) else 0.3))
	if p.px > 0.45: p.circle(at, 1.1, Look.shade(on, -0.62)); return
	p.circle(at, 1.9, Look.shade(on, -0.05)) # close by: a cross to put a screwdriver in, not quite straight
	var turn := dice(at.x + at.y)
	for a: float in [turn, turn + PI / 2]: p.line(at - Vector2.from_angle(a) * 1.3, at + Vector2.from_angle(a) * 1.3, Look.shade(on, -0.65), 0.6)
static func inset(p: Pen, r: Rect2, colour: Color) -> void: p.rect(&"plastic", r, colour, 2.4, 0.7)

## The power button, with its light in the middle.
static func button(p: Pen, at: Vector2, on: Color) -> void:
	if p.px > 1.6: return
	p.circle(at, 4.6, Look.shade(on, -0.3))
	p.circle(at, 3.9, Look.shade(on, 0.06))

## The player's name for it, on a strip of label tape.
static func tape(p: Pen, d: Dictionary, r: Rect2) -> void:
	var size := r.size.y * 0.72
	size *= clampf((r.size.x - 5) / maxf(1, Pen.width(d.name, size, 600)), 0.62, 1.0) # a long name is printed smaller
	if size / p.px < 6.5: return # too small to read
	p.rect(&"plastic", r, Look.c.tape, 1.2)
	p.text(d.name, r.get_center(), size, Look.c.tape_ink, 0, 600, r.size.x - 4)

static func ports(p: Pen, k: Dictionary) -> void:
	for q: Dictionary in k.ports:
		if q.get("paint"): p.rect(&"plastic", Rect2(Vector2(q.x, q.y), Catalog.PORT[q.type].size).grow(1.4), Look.paint(q, Look.c.jack), 1.6) # the player's colour, as a frame
		socket(p, q, Vector2(q.x, q.y))

## An empty connector, top-left at `at`.
static func socket(p: Pen, q: Dictionary, at: Vector2) -> void:
	var s: Vector2 = Catalog.PORT[q.type].size
	if PlugsPart.is_own(q.type): PlugArt.front(p, Catalog.PORT[q.type].own, at + s / 2); return
	p.push(at)
	match q.type:
		"c14", "c13":
			var out: bool = q.type == "c13"
			p.rect(&"plastic", Rect2(Vector2.ZERO, s), Look.c.outlet if out else Look.c.socket, 1.6, 0.7)
			p.rect(&"hole", Rect2(2.4, 2.4, s.x - 4.8, s.y - 4.8), Look.shade(Look.c.outlet, -0.45) if out else Look.c.hole, 2.6)
			for v: Vector2 in [Vector2(-6.6, 0.5), Vector2(4.8, 0.5), Vector2(-0.9, -4.4)]: p.rect(&"steel", Rect2(s / 2 + v, Vector2(1.8, 5)), Look.c.hole if out else Look.c.pin)
		"rj45":
			p.rect(&"steel", Rect2(Vector2.ZERO, s), Look.c.jack, 0.8, 0.6)
			var up: bool = q.get("flip", false)
			p.rect(&"hole", Rect2(1.4, 3.6 if up else 2.0, s.x - 2.8, 6.4), Look.c.hole)
			p.rect(&"hole", Rect2(4, 1.6 if up else 8.4, s.x - 8, 2), Look.c.hole)
			for i in 8: p.rect(&"steel", Rect2(2.6 + i * 1.08, 7.2 if up else 2.0, 0.5, 2.8), Look.c.brass)
		"sfp":
			p.rect(&"steel", Rect2(Vector2.ZERO, s), Look.c.jack, 0.6, 0.6)
			p.rect(&"hole", Rect2(1.2, 1.4, s.x - 2.4, s.y - 2.8), Look.c.hole, 0.4)
			for i in 7: p.rect(&"steel", Rect2(2.7 + i * 1.3, s.y - 3.2, 0.6, 1.2), Look.c.brass)
		_:
			p.rect(&"plastic", Rect2(Vector2.ZERO, s), Look.c.carrier, 0.8, 0.6)
			for x: float in [1.4, 7.4]:
				p.rect(&"hole", Rect2(x, 2.2, 5.2, 6.6), Look.c.hole, 0.5)
				p.circle(Vector2(x + 2.6, 5.5), 1.3, Look.c.pin)
	p.pop()

## The connector body in an occupied port, top-left at `at`.
static func plug(p: Pen, type: String, at: Vector2, colour: Color) -> void:
	var s: Vector2 = Catalog.PORT[type].size
	if PlugsPart.is_own(type): PlugArt.front(p, Catalog.PORT[type].own, at + s / 2, true, colour); return
	p.push(at)
	match type:
		"c14", "c13":
			p.rect(&"rubber", Rect2(2, 1.6, s.x - 4, s.y - 2.8), Look.c.rubber, 3, 1.2)
			p.rect(&"rubber", Rect2(s.x / 2 - 5, s.y * 0.32, 10, s.y * 0.56), colour, 2.4)
		"rj45":
			p.rect(&"plastic", Rect2(1.5, 1.8, s.x - 3, s.y - 3), Look.c.clear, 1, 0.6)
			p.rect(&"rubber", Rect2(3, 3.4, s.x - 6, s.y - 5), colour, 1.4)
		_:
			p.rect(&"plastic", Rect2(1.2, 1, s.x - 2.4, s.y - 2), Look.c.clear, 0.8, 0.6)
			for x: float in [2.4, 7.6]: p.rect(&"rubber", Rect2(x, 2.2, 4, s.y - 4.2), colour, 0.8)
	p.pop()

static func dice(n: float) -> float: return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)
## A lamp that rests lit and dips softly, more often the harder the machine works.
static func beat(seed: float, t: float, load := 0.5) -> float:
	if Player.get_set("calm"): return 1.0
	var s := t * 3.2 + dice(seed) * 9
	return 1 - 0.75 * pow(sin(PI * fposmod(s, 1.0)), 2) if dice(floorf(s) + seed * 17.3) < 0.15 + load * 0.55 else 1.0

## Is something plugged in here, and does the far end answer? "" for nothing, "up" or "down".
static func link(g: Game, d: Dictionary, k: Dictionary, q: Dictionary) -> String:
	var ref := GearPart.ref_of(d, q)
	var c := g.gear.cable_at(ref)
	if not c: return ""
	var o := g.gear.owner(g.gear.other(c, ref))
	return "up" if (k.source != "" or g.power.running(d)) and not g.network.dark(c) and (g.power.running(o) or g.kind(o).source != "") else "down"

## A light at every network port with something in it: green when the far end answers, orange when it does not.
static func link_lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, t: float) -> void:
	var load := g.power.busy(d)
	var i := 0
	for q: Dictionary in k.ports:
		i += 1
		if Catalog.is_power(q.type): continue
		var state := link(g, d, k, q)
		if not state: continue
		var s: Vector2 = Catalog.PORT[q.type].size
		p.lamp(Vector2(q.x + s.x / 2, q.y - 2 if q.get("flip") else q.y + s.y + 1.8), 0.95, light_of(d) if state == "up" else Look.c.warn, beat(i + 3, t, 0.4 + load * 0.6) if state == "up" else 1.0)

# ---------- bays at the rear ----------

const BAY := 40.0
## What sits in every bay: a block of ports, a cover plate, or nothing. Returns the bays, so the rest of the rear can keep clear of them.
static func bays(p: Pen, d: Dictionary, k: Dictionary) -> Array:
	var out := []
	var case: String = k.build.get("case", "")
	if not case: # no bays known: one plate around each group of ports
		var all := Rect2()
		for q: Dictionary in k.ports: if not Catalog.is_power(q.type):
			var r := Rect2(Vector2(q.x, q.y), Catalog.PORT[q.type].size)
			all = r if all.size == Vector2.ZERO else all.merge(r)
		if all.size == Vector2.ZERO: return []
		inset(p, all.grow_individual(5, 3.5, 5, 3.5), Look.shade(Look.c.dark_face, -0.2))
		return [all.grow(6)]
	var parts: Dictionary = d.get("parts") if d.get("parts") else k.build.parts
	for n in range(1, BenchPart.CASES[case].places.bay + 1):
		var r := Rect2(BenchPart.bay_at(case, n) + Vector2(0, 4), Vector2(BAY, U - 8))
		out.append(r)
		var part: Variant = parts.get("bay%d" % n)
		var sort: String = part.sort if part is Dictionary else part if part else ""
		if not sort: 
			p.rect(&"hole", r, Look.c.deep, 1.5, -0.8) # open: warm air leaks out here, and you see the connector inside
			p.rect(&"plastic", Rect2(r.position + Vector2(9, 15), Vector2(22, 5)), Look.c.socket, 1, 0.6)
			if p.px < 0.8: for i in 9: p.rect(&"steel", Rect2(r.position + Vector2(10.6 + i * 2.2, 16), Vector2(0.9, 3)), Look.c.brass)
		elif sort == "plate":
			p.rect(&"steel", r, Look.shade(face_of(d), -0.06), 1.5, 0.6)
			for x: float in [6.0, BAY - 6]: screw(p, r.position + Vector2(x, r.size.y / 2), face_of(d))
		else: p.rect(&"plastic", r, Look.shade(Look.c.dark_face, -0.25), 1.5, 0.5)
	return out

## Fills what is left of a row between x0 and x1 with grilles.
static func grilles(p: Pen, taken: Array, x0: float, x1: float, y: float, colour: Color) -> void:
	var row := taken.filter(func(r: Rect2) -> bool: return r.position.y < y + U - 6 and r.end.y > y + 6)
	row.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	row.append(Rect2(x1 + 4, y, 1, U))
	for r: Rect2 in row:
		var free := r.position.x - 4 - x0
		var n := maxi(1, roundi(free / 100))
		if free >= 16: for i in n:
			var g := Rect2(x0 + i * free / n, y + 4.5, free / n - (3.0 if i < n - 1 else 0.0), U - 9)
			p.rect(&"steel", g, colour, 2, 0.6)
			p.vents(g.grow_individual(-5, -6, -5, -6))
		x0 = maxf(x0, r.end.x + 4)

# ---------- fans ----------

static var _spin: Dictionary = {} # machine id -> { at, speed, t }
## How far a machine's fans have turned. They follow its load, and coast when it stops.
static func spin(g: Game, d: Dictionary, t: float) -> float:
	var s: Dictionary = _spin.get_or_add(d.id, { at = 0.0, speed = 0.0, t = t })
	var dt := clampf(t - s.t, 0, 0.1)
	var want := 3.0 + 6.0 * g.power.busy(d) if g.power.running(d) else 9.0 if g.power.condition(d) == "starting" else 0.0
	s.speed += (want - s.speed) * (1 - exp(-dt * 0.9))
	s.t = t
	if not Player.get_set("calm"): s.at = fposmod(s.at + s.speed * dt, TAU)
	return s.at

## Blades behind a wire guard. `turn` is in radians.
static func blades(p: Pen, at: Vector2, r: float, turn: float, hub: Color) -> void:
	p.circle(at, r * 0.9, Look.c.hole)
	var blade := Look.c.rail.darkened(0.25) as Color
	for i in 7:
		var a := turn + i * TAU / 7
		var q := PackedVector2Array()
		for s in 5: q.append(at + Vector2.from_angle(a + s * 0.08) * lerpf(r * 0.24, r * 0.84, s / 4.0))
		for s in 5: q.append(at + Vector2.from_angle(a + 0.33 + 0.36 * (1 - s / 4.0)) * lerpf(r * 0.84, r * 0.24, s / 4.0))
		p.shape(q, blade)
	for i in 3: p.to.draw_arc(at, r * (0.42 + i * 0.2), 0, TAU, 40, Look.shade(Look.c.bay, 0.2), maxf(1.5, p.px), true)
	p.circle(at, r * 0.25, hub)

## Something to hold on to. Only heavy machines have them.
static func handles(p: Pen, h: float, colour: Color) -> void:
	for x: float in [4.6, W - 11.4]: p.rect(&"steel", Rect2(x, h / 2 - 17, 6.8, 34), Look.shade(colour, 0.16 if not Look.bright(colour) else -0.16), 3.4, 1, 3)
