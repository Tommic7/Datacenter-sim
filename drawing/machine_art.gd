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
	p.circle(at, 2.5, Look.shade(on, -0.22 if Look.bright(on) else 0.3))
	p.circle(at, 1.1, Look.shade(on, -0.62))
## The power button. Its lamp is drawn on top by lights().
static func button(p: Pen, at: Vector2, on: Color) -> void:
	p.circle(at, 5.6, Look.shade(on, -0.3 if Look.bright(on) else 0.22))
	p.circle(at, 4.7, Look.shade(on, 0.04))
static func inset(p: Pen, r: Rect2, colour: Color) -> void: p.rect(&"plastic", r, colour, 2.4, 0.7)

## The player's name for it, on a strip of label tape.
static func tape(p: Pen, d: Dictionary, r: Rect2) -> void:
	if p.px > 1.1: return
	p.rect(&"plastic", r, Color("#fbfbf8"), 1.2)
	p.text(d.name, r.get_center(), r.size.y * 0.66, Color("#2b2f38"), 0, 600, r.size.x - 4)

static func ports(p: Pen, k: Dictionary) -> void:
	for q: Dictionary in k.ports: socket(p, q, Vector2(q.x, q.y))

## An empty connector, top-left at `at`.
static func socket(p: Pen, q: Dictionary, at: Vector2) -> void:
	var s: Vector2 = Catalog.PORT[q.type].size
	p.push(at)
	match q.type:
		"c14", "c13":
			var out: bool = q.type == "c13"
			p.rect(&"plastic", Rect2(Vector2.ZERO, s), Color("#626877") if out else Color("#20232b"), 1.6, 0.7)
			p.rect(&"hole", Rect2(2.4, 2.4, s.x - 4.8, s.y - 4.8), Color("#343944") if out else Look.c.hole, 2.6)
			for v: Vector2 in [Vector2(-6.6, 0.5), Vector2(4.8, 0.5), Vector2(-0.9, -4.4)]: p.rect(&"steel", Rect2(s / 2 + v, Vector2(1.8, 5)), Look.c.hole if out else Color("#e8e9ec"))
		"rj45":
			p.rect(&"steel", Rect2(Vector2.ZERO, s), Color("#bdbfc6"), 0.8, 0.6)
			var up: bool = q.get("flip", false)
			p.rect(&"hole", Rect2(1.4, 3.6 if up else 2.0, s.x - 2.8, 6.4), Look.c.hole)
			p.rect(&"hole", Rect2(4, 1.6 if up else 8.4, s.x - 8, 2), Look.c.hole)
			for i in 8: p.rect(&"steel", Rect2(2.6 + i * 1.08, 7.2 if up else 2.0, 0.5, 2.8), Look.c.brass)
		"sfp":
			p.rect(&"steel", Rect2(Vector2.ZERO, s), Color("#cdcfd4"), 0.6, 0.6)
			p.rect(&"hole", Rect2(1.2, 1.4, s.x - 2.4, s.y - 2.8), Look.c.hole, 0.4)
			for i in 7: p.rect(&"steel", Rect2(2.7 + i * 1.3, s.y - 3.2, 0.6, 1.2), Look.c.brass)
		_:
			p.rect(&"plastic", Rect2(Vector2.ZERO, s), Look.c.carrier, 0.8, 0.6)
			for x: float in [1.4, 7.4]:
				p.rect(&"hole", Rect2(x, 2.2, 5.2, 6.6), Look.c.hole, 0.5)
				p.circle(Vector2(x + 2.6, 5.5), 1.3, Color("#fafbfb"))
	p.pop()

## The connector body in an occupied port, top-left at `at`.
static func plug(p: Pen, type: String, at: Vector2, colour: Color) -> void:
	var s: Vector2 = Catalog.PORT[type].size
	p.push(at)
	match type:
		"c14", "c13":
			p.rect(&"rubber", Rect2(2, 1.6, s.x - 4, s.y - 2.8), Color("#292d36"), 3, 1.2)
			p.rect(&"rubber", Rect2(s.x / 2 - 5, s.y * 0.32, 10, s.y * 0.56), colour, 2.4)
		"rj45":
			p.rect(&"plastic", Rect2(1.5, 1.8, s.x - 3, s.y - 3), Color("#e0e2e6"), 1, 0.6)
			p.rect(&"rubber", Rect2(3, 3.4, s.x - 6, s.y - 5), colour, 1.4)
		_:
			p.rect(&"plastic", Rect2(1.2, 1, s.x - 2.4, s.y - 2), Color("#f7f7f8"), 0.8, 0.6)
			for x: float in [2.4, 7.6]: p.rect(&"rubber", Rect2(x, 2.2, 4, s.y - 4.2), colour, 0.8)
	p.pop()

static func dice(n: float) -> float: return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)
## A lamp that rests lit and dips softly, more often the harder the machine works.
static func beat(seed: float, t: float, load := 0.5) -> float:
	if Player.get_set("calm"): return 1.0
	var s := t * 3.2 + dice(seed) * 9
	return 1 - 0.75 * pow(sin(PI * fposmod(s, 1.0)), 2) if dice(floorf(s) + seed * 17.3) < 0.15 + load * 0.55 else 1.0

## A light at every network port with something in it: green when the far end answers, orange when it does not.
static func link_lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, t: float) -> void:
	var on: bool = k.source != "" or g.power.running(d)
	var load := g.power.busy(d)
	var i := 0
	for q: Dictionary in k.ports:
		i += 1
		if q.type in ["c13", "c14"]: continue
		var ref := GearPart.ref_of(d, q)
		var c := g.gear.cable_at(ref)
		if not c: continue
		var o := g.gear.owner(g.gear.other(c, ref))
		var up: bool = on and not g.network.dark(c) and (g.power.running(o) or g.kind(o).source != "")
		var s: Vector2 = Catalog.PORT[q.type].size
		p.lamp(Vector2(q.x + s.x / 2, q.y - 2 if q.get("flip") else q.y + s.y + 1.8), 0.95, light_of(d) if up else Look.c.warn, beat(i + 3, t, 0.4 + load * 0.6) if up else 1.0)
