class_name WaterArt
## Hoses, cooling units, baths and the liquid in them.

const M := 1000.0

static func colour(degrees: float) -> Color: return Look.c.stream.lerp(Look.c.mild, smoothstep(26.0, 42.0, degrees)).lerp(Look.c.hot, smoothstep(46.0, 65.0, degrees))

## A hose with water in it. The light spots move with the water: `time` stands still when it does.
static func hose(p: Pen, pts: PackedVector2Array, d: float, c: Color, time: float) -> void:
	p.cable(pts, d, c)
	if p.px > d * 0.5: return
	var length := 0.0
	for i in range(1, pts.size()): length += pts[i].distance_to(pts[i - 1])
	var even := PackedVector2Array([pts[0]]) # points at equal distances, so the water keeps one speed round a bend
	var gone := 0.0
	var step := length / 60
	for i in range(1, pts.size()):
		var gap := pts[i].distance_to(pts[i - 1])
		while even.size() < 61 and gap > 0 and even.size() * step <= gone + gap: even.append(pts[i - 1].lerp(pts[i], (even.size() * step - gone) / gap))
		gone += gap
	if even.size() < 2: return
	var n := maxi(1, int(length / (d * 7)))
	for i in n:
		var u := fposmod((i + time) / n, 1.0)
		var a := HeatLayer.along(even, u)
		var b := HeatLayer.along(even, minf(1.0, u + d * 1.6 / length))
		p.path(PackedVector2Array([a, b]), Color(1, 1, 1, 0.42), d * 0.3)

## Both hoses from a cooling unit to a rack, seen from above: there and back, neatly side by side. In millimetres.
## `back_way` is where the back of the rack looks: -1 up, 1 down.
static func run(p: Pen, from: Vector2, to: Vector2, back_way: float, there: Color, back: Color, time: float) -> void:
	var lane := to.y + back_way * 330
	var turn := signf(from.x - to.x)
	for side: float in [-1.0, 1.0]:
		var y := lane + side * 46 * turn * (1.0 if from.y < lane else -1.0)
		var line := PowerView.bend([from + Vector2(side * 150, 0), Vector2(from.x + side * 150, y), Vector2(to.x + side * 75, y), to + Vector2(side * 75, 0)], 170)
		if p.shading:
			var under := PackedVector2Array()
			for q in line: under.append(q + Vector2(8, 20))
			p.to.draw_polyline(under, Color(Look.c.shadow, 0.12), 60, true)
		if side > 0: line.reverse()
		hose(p, line, 52, there if side < 0 else back, time)

static func unit(p: Pen, g: Game, u: Dictionary, b: Rect2) -> void:
	var c := Look.paint(u, Look.c.face)
	var on := g.water.runs(u)
	p.rect(&"enamel", b.grow(-15), c, 60, 8, 40)
	var at := b.position + Vector2(b.size.x / 2, b.size.y * 0.38)
	p.circle(at, 232, Look.shade(c, -0.3)) # a round window on the water
	p.circle(at, 208, Look.c.deep)
	p.circle(at, 194, colour(g.water.degrees(u.place)) if on else Look.shade(colour(g.water.degrees(u.place)), -0.35))
	if p.shading: p.circle(at - Vector2(64, 78), 50, Color(1, 1, 1, 0.22))
	p.text("%d°C" % roundi(g.water.degrees(u.place)), at, 135, Look.ink_on(colour(g.water.degrees(u.place))), 0, 650)
	for i: int in [-1, 1]: # where the hoses go in
		var q := Vector2(b.get_center().x + i * 150, b.end.y - 130)
		p.circle(q, 74, Look.shade(c, -0.35))
		p.circle(q, 52, Look.c.stream if i < 0 else Look.c.mild)
	p.lamp(Vector2(b.end.x - 90, b.position.y + 90), 20, Look.c.live if on else Look.c.off)

## The fins of a cooling door along the back of a rack, from above.
static func door(p: Pen, b: Rect2, cold: Color) -> void:
	p.rect(&"steel", b, Look.c.metal, 20, 4, 20)
	var n := int(b.size.x / 44)
	for i in n: p.rect(&"steel", Rect2(b.position.x + 22 + i * (b.size.x - 44) / n, b.position.y + 14, 18, b.size.y - 28), cold.lerp(Look.c.metal, 0.35), 6)

## A bath from above: a steel tank under a glass lid, with the machines on edge in the liquid.
static func bath(p: Pen, g: Game, r: Dictionary, b: Rect2) -> void:
	var steel := Look.paint(r, Look.c.metal)
	var liquid := colour(g.water.fluid(r.id))
	p.rect(&"steel", b.grow(-15), steel, 46, 8, 40)
	var tank := Rect2(b.position + Vector2(80, 80), b.size - Vector2(160, 290))
	p.rect(&"hole", tank, Look.shade(liquid, -0.55), 26, -3)
	var pitch: float = (tank.size.y - 40) / r.units
	for d: Dictionary in g.gear.in_rack(r.id):
		var u: int = g.kind(d).u
		if u <= 0: continue
		var q := Rect2(tank.position.x + 40, tank.position.y + 20 + d.slot * pitch, tank.size.x - 80, u * pitch - 7)
		p.rect(&"steel", q, Look.shade(Look.paint(d, Look.c.face), -0.12), 6)
		if g.power.running(d): p.rect(&"glass", Rect2(q.position + Vector2(24, q.size.y / 2 - 5), Vector2(34, 10)), Look.c.live, 5)
	p.rect(&"glass", tank, Color(liquid, 0.38), 26)
	if p.shading:
		for x: float in [0.16, 0.24]: p.shape(PackedVector2Array([tank.position + Vector2(tank.size.x * x + 130, 16), tank.position + Vector2(tank.size.x * x + 130 + 26 + x * 90, 16), tank.position + Vector2(tank.size.x * x - 40 + 26 + x * 90, tank.size.y - 16), tank.position + Vector2(tank.size.x * x - 40, tank.size.y - 16)]), Color(1, 1, 1, 0.09)) # light on the lid
	p.rect(&"steel", Rect2(b.get_center().x - 150, b.end.y - 186, 300, 30), Look.shade(steel, -0.35), 15, 2) # the handle
	p.text(r.name, Vector2(b.get_center().x, b.end.y - 98), 112, Look.ink_on(steel), 0, 600, b.size.x - 120)

# ---------- a rack up close ----------

## Two pipes down the back of a rack, with a coupling for every few units, and the hoses that feed them.
static func pipes(p: Pen, v: RackView) -> void:
	var g := v.game
	if v.seen != "rear" or not g.water.data.hoses.has(v.rack_id) or g.water.is_bath(v.rack_id): return
	var h := v.height()
	var place: String = v.rack().room
	var time := v.time * 1.4 if g.water.flows(place) else 0.0
	for i in 2:
		var x := -61.0 + i * 20
		var c := colour(g.water.degrees(place)) if i == 0 else colour(g.water.degrees(place) + 12)
		var line := PackedVector2Array([Vector2(x, h + 76), Vector2(x, 6)])
		if i: line.reverse()
		hose(p, line, 12, c, time)
		for u in range(2, v.units(), 4):
			p.rect(&"steel", Rect2(x - 8, u * Catalog.U + 8, 16, 15), Look.c.metal, 3, 1)
			p.circle(Vector2(x, u * Catalog.U + 15.5), 3.4, Look.shade(Look.c.metal, -0.5))

## The cooling door, swung open beside the rack.
static func open_door(p: Pen, v: RackView) -> void:
	if v.seen != "rear" or not v.game.water.data.doors.has(v.rack_id): return
	var b := Rect2(Catalog.W + RackView.SIDE + 2, -52, 54, v.height() + 104)
	var c := colour(v.game.water.degrees(v.rack().room))
	p.rect(&"steel", b, Look.paint(v.rack(), Look.c.frame), 6, 1, 16)
	var fins := Rect2(b.position + Vector2(10, 14), b.size - Vector2(20, 28))
	p.rect(&"hole", fins, Look.c.deep, 3, -1)
	var n := int(fins.size.y / 9)
	for i in n: p.rect(&"steel", Rect2(fins.position.x + 2, fins.position.y + 2 + i * 9, fins.size.x - 4, 4), c.lerp(Look.c.metal, 0.4), 1.5)
	for x: float in [fins.position.x + 9, fins.end.x - 9]: p.cable(PackedVector2Array([Vector2(x, fins.position.y + 3), Vector2(x, fins.end.y - 3)]), 5, Look.c.copper if "copper" in Look.c else c)

## The liquid over the machines of a bath. Slow bands of light run through it.
static func liquid(p: Pen, v: RackView) -> void:
	if not v.game.water.is_bath(v.rack_id): return
	var c := colour(v.game.water.fluid(v.rack_id))
	var b := Rect2(-RackView.SIDE + 16, -14, Catalog.W + RackView.SIDE * 2 - 32, v.height() + 28)
	p.rect(&"glass", b, Color(c, 0.2), 5)
	if not p.shading: return
	var time := 0.0 if Player.get_set("calm") else v.time
	for i in 7:
		var y := b.position.y + b.size.y * (i + 0.5) / 7.0
		var line := PackedVector2Array()
		var tones := PackedColorArray()
		for s in 33:
			var x := s / 32.0
			line.append(Vector2(b.position.x + 6 + x * (b.size.x - 12), clampf(y + sin(x * 7 + time * 0.5 + i * 2.1) * 13 + sin(x * 17 - time * 0.35 + i) * 5, b.position.y + 8, b.end.y - 8)))
			tones.append(Color(1, 1, 1, 0.15 * maxf(0.0, sin(x * 5.3 + i * 1.7 + time * 0.22)) * sin(x * PI)))
		p.to.draw_polyline_colors(line, tones, 9, true)
