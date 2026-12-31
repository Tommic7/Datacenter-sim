extends MachineArt
## Any server. You can tell what it does from its front: small upright drives compute, big ones from edge to edge store,
## fans pull air over graphics cards.

const HEAVY := 18.0 ## kilos from which a machine has handles

## How many places for disks the case has. Without a case: as many as there are drives.
static func places(k: Dictionary) -> int: return BenchPart.CASES[k.build.case].places.disk if k.build.get("case") else k.drives

## Place i for a disk, counted down each column. Low machines have one row of upright ones, taller ones lie them down.
static func slot(k: Dictionary, i: int) -> Rect2:
	var n := maxi(1, places(k))
	if k.u == 1:
		var w1 := minf(44, (344 - 2.4 * (n - 1)) / n)
		return Rect2(96 + i * (w1 + 2.4), 5.5, w1, 33.5)
	var rows := maxi(1, int((k.u * U - 7) / 27))
	var cols := maxi(4, ceili(float(n) / rows))
	var size := Vector2(374.0 / cols - 2, (k.u * U - 8) / rows - 1.4)
	return Rect2(Vector2(23, 4.7) + Vector2(i / rows, i % rows) * (size + Vector2(2, 1.4)), size)

## place -> part of everything in front: { disk3 = { broken } }. The shop shows a machine by its recipe.
static func inside(d: Dictionary, k: Dictionary) -> Dictionary:
	if d.get("parts"): return d.parts
	if k.build.get("parts"): return k.build.parts
	var out := {}
	for i: int in k.drives: out["disk%d" % (i + 1)] = true
	return out

## A graphics card sits where three disks would be, counted from the other end.
static func card(k: Dictionary, n: int) -> Rect2:
	var last := places(k) - (n - 1) * 3
	return slot(k, last - 3).merge(slot(k, last - 1))

static func tape_at(k: Dictionary) -> Rect2: return FrontArt.tape_at(k.u)
static func light_at(k: Dictionary) -> Vector2: return Vector2(W - 8, k.u * U / 2 - (0.0 if k.u == 1 else 24.5))
static func latch_of(k: Dictionary) -> Color: return Look.c.get("latch_" + k.latch, Look.c.latch_compute)

func front(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	var h: float = k.u * U
	var paint := face_of(d, Look.c.dark_face if k.latch == "gpu" else Look.c.face)
	plate(p, h, paint)
	var have := inside(d, k)
	var f := FrontPart.of(d, k)
	var shown: bool = have.has("screen1") and not FrontArt.has_cover(f) # with a cover it sits on that
	if k.u > 1: p.vents(Rect2(400, 42 if shown else 10, 60, h - (70 if shown else 38)))
	elif not shown: p.vents(Rect2(22, 26, 66, 11))
	FrontArt.handles(p, h, paint, f, k.kg >= HEAVY)
	button(p, light_at(k), paint)
	var cards := 0
	for place: String in have: if BenchPart.goes(place) in ["card", "loop"]:
		cards = maxi(cards, (BenchPart.number(place) if place != "loop1" else 0) + (1 if have.has("loop1") else 0))
		var r := front_of(k, have, place)
		p.rect(&"plastic", r, Look.c.bay, 3, 0.7)
		if place == "loop1": InsideArt.radiator(p, r.grow(-3.4))
		else: _fan_in(p, r, 0.4, k)
	for i in places(k) - cards * 3:
		var b := slot(k, i)
		if not have.has("disk%d" % (i + 1)): # a blank, so air cannot leak through
			p.rect(&"plastic", b, Look.shade(paint, -0.07), 2.2, 0.3)
			continue
		disk(p, b, latch_of(k))
	tape(p, d, tape_at(k))
	FrontArt.cover(p, d, k, f, paint, true)

## What stands behind the front instead of disks: the pump's radiator last, graphics cards before it.
static func front_of(k: Dictionary, have: Dictionary, place: String) -> Rect2: return card(k, 1) if place == "loop1" else card(k, BenchPart.number(place) + (1 if have.has("loop1") else 0))

## One disk in its carrier.
static func disk(p: Pen, b: Rect2, colour: Color) -> void:
	p.rect(&"plastic", b, Look.c.bay, 2.2, 0.7)
	var latch := Rect2(b.position + Vector2(3, 3.6), Vector2(4.8, b.size.y - 7.2))
	p.rect(&"plastic", latch, colour, 2.2, 0.8)
	if p.px < 0.8: # the dent for a fingertip, and the hinge
		p.rect(&"plastic", Rect2(latch.position + Vector2(1.1, latch.size.y * 0.56), Vector2(2.6, latch.size.y * 0.3)), Look.shade(colour, -0.35), 1.3)
		p.line(latch.position + Vector2(1, 3), latch.position + Vector2(3.8, 3), Look.shade(colour, -0.35), 0.5)
	p.vents(Rect2(b.position + Vector2(10.5, 6.5), b.size - Vector2(18 if b.size.x < 60 else 26, 14)), 6)

func _fan_in(p: Pen, r: Rect2, turn: float, k: Dictionary) -> void: blades(p, r.get_center(), minf(r.size.x, r.size.y) / 2 - 3, turn, latch_of(k))

func rear(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	var h: float = k.u * U
	var y := h - U
	var paint := face_of(d, Look.c.dark_face if k.latch == "gpu" else Look.c.face)
	plate(p, h, Look.shade(paint, -0.1))
	var taken := bays(p, d, k)
	var spots: int = BenchPart.CASES[k.build.case].places.psu if k.build.get("case") else 0
	for i in spots: if not k.ports.any(func(q: Dictionary) -> bool: return q.id == "psu%d" % (i + 1)): p.rect(&"hole", Rect2(22 + i * 78, y + 3.5, 74, U - 7), Look.c.deep, 2, -0.8)
	for q: Dictionary in k.ports: if q.id.begins_with("psu"): # every supply with its handle
		p.rect(&"steel", Rect2(q.x - 12, q.y - 8.5, 74, U - 7), Look.c.metal, 2, 0.7)
		p.vents(Rect2(q.x + 33, q.y - 4, 25, U - 16))
		p.rect(&"plastic", Rect2(q.x + 2, q.y + 24, 24, 3.2), Look.c.latch_compute, 1.6)
	p.vents(Rect2(184, y + 8, 44, 11))
	taken.append(Rect2(18, y, 212, U))
	grilles(p, taken, 230, W - 20, y, Look.c.metal)
	for r: int in k.u - 1: grilles(p, taken, 22, W - 20, r * U, Look.c.metal)
	ports(p, k)

func lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, face: String, t: float) -> void:
	var h: float = k.u * U
	var state := g.power.condition(d)
	var on := state == "running"
	var green := light_of(d)
	if face == "front":
		var at := light_at(k)
		if state == "starting": p.lamp(at, 2.3, green, 0.5 + 0.5 * sin(t * 6))
		else: p.lamp(at, 2.3, green if on else Look.c.warn if state in ["dark", "broken"] else Look.c.off)
		var have := inside(d, k)
		var f := FrontPart.of(d, k)
		var behind: bool = FrontArt.shut(d, f) and not FrontArt.moving(d) # then only a glow comes through the holes
		for place: String in have:
			var n := BenchPart.number(place)
			var broken: bool = have[place] is Dictionary and have[place].get("broken", false) and not have[place].get("unsure", false)
			match BenchPart.goes(place):
				"disk":
					var b := slot(k, n - 1)
					var level := beat(n + d.slot * 3, t, g.power.busy(d)) if on and not broken else 1.0
					var tone: Color = Look.c.warn if broken else green if on else Look.c.off
					if not behind: p.lamp(b.end - Vector2(5, 4.6), 1.9 if broken else 1.3, tone, level)
					elif tone != Look.c.off: p.light(b.end - Vector2(5, 4.6), 8.0 if broken else 6.0, Color(tone, 0.75 * level))
				"card": if d.get("id") and not behind: _fan_in(p, front_of(k, have, place), 0.4 + spin(g, d, t), k)
		var paint := face_of(d, Look.c.dark_face if k.latch == "gpu" else Look.c.face)
		FrontArt.cover(p, d, k, f, paint, false)
		if have.has("screen1") and (not FrontArt.has_cover(f) or behind): FrontArt.screen(p, FrontArt.screen_at(k.u), g.front.says(d), f, on or App.view == "bench")
	else:
		for i: Dictionary in g.power.inlets(d):
			var q := g.gear.port(i.ref)
			p.lamp(Vector2(q.x - 6, q.y - 2), 1.5, green if i.from and g.power.live(i.from) else Look.c.off)
		link_lights(p, g, d, k, t)
