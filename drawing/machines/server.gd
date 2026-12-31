extends MachineArt
## Any server: drives in front, supplies, cards and ports behind.

## Low machines carry their drives upright in one row, taller ones lie them down in rows.
## Every bay the case has, also the empty ones.
static func bays(k: Dictionary) -> int: return BenchPart.CASES[k.build.case].places.disk if k.get("build") else k.drives
static func filled(d: Dictionary, i: int) -> bool: return not d.has("parts") or d.parts.has("disk%d" % (i + 1))
static func bay(k: Dictionary, i: int) -> Rect2:
	var n := maxi(1, bays(k))
	if k.u == 1:
		var w1 := minf(44, (344 - 2.4 * (n - 1)) / n)
		return Rect2(94 + i * (w1 + 2.4), 5.5, w1, 33.5)
	var rows := maxi(1, int((k.u * U - 7) / 27))
	var cols := maxi(4, ceili(float(n) / rows))
	var size := Vector2(374.0 / cols - 2, (k.u * U - 8) / rows - 1.4)
	return Rect2(Vector2(23, 4.7) + Vector2(i % cols, i / cols) * (size + Vector2(2, 1.4)), size)

func front(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	var h: float = k.u * U
	plate(p, h, face_of(d))
	if k.u == 1:
		p.vents(Rect2(24, 22, 62, 14))
		var last := bay(k, maxi(0, bays(k) - 1)).end.x if bays(k) else 90.0
		if last < 420: p.vents(Rect2(last + 8, 9, 452 - last, h - 18))
	else: p.vents(Rect2(400, 10, 60, h - 32))
	var latch: Color = Look.c.get("latch_" + k.latch, Look.c.latch_compute)
	for i: int in bays(k):
		var b := bay(k, i)
		if filled(d, i): disk(p, b, latch)
		else: p.rect(&"hole", b, Look.c.deep, 2.2, -1)
	button(p, Vector2(W - 8, h / 2), face_of(d))

## One disk in its carrier.
static func disk(p: Pen, b: Rect2, latch: Color) -> void:
	p.rect(&"plastic", b, Look.c.bay, 2.2, 0.7)
	if b.size.y > b.size.x:
		p.rect(&"plastic", Rect2(b.position.x + 3, b.position.y + 3, b.size.x - 6, 4), latch, 2)
		p.vents(Rect2(b.position.x + 4, b.position.y + 11, b.size.x - 8, b.size.y - 19), 6)
	else:
		p.rect(&"plastic", Rect2(b.position.x + 3.2, b.position.y + 4, 4, b.size.y - 8), latch, 2)
		if b.size.y > b.size.x * 0.6: p.vents(Rect2(b.position.x + 11, b.position.y + 7, b.size.x - 16, b.size.y - 17), 6)
		else: p.vents(Rect2(b.position.x + 13, b.position.y + 6, b.size.x - 27, b.size.y - 12))

func rear(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	var h: float = k.u * U
	var y := h - U
	plate(p, h, Look.shade(face_of(d), -0.12))
	for q: Dictionary in k.ports: if q.type == "c14": # every supply with its handle
		p.rect(&"steel", Rect2(q.x - 12, q.y - 8.5, 74, U - 7), Look.c.metal, 2, 0.7)
		p.vents(Rect2(q.x + 33, q.y - 4, 25, U - 16))
		p.rect(&"plastic", Rect2(q.x + 2, q.y + 24, 24, 3.2), Look.c.latch_compute, 1.6)
	p.vents(Rect2(182, y + 7, 92, 12))
	for x: float in [288.0, 376.0]: _fan(p, Rect2(x, y + 4.5, 84, U - 9))
	for r: int in k.u - 1: for i in 4: _fan(p, Rect2(24 + i * 110, 4.5 + r * U, 105, U - 9))
	ports(p, k)

func _fan(p: Pen, r: Rect2) -> void:
	p.rect(&"steel", r, Look.c.metal, 2, 0.6)
	p.vents(r.grow(-6))

func lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, face: String, t: float) -> void:
	var h: float = k.u * U
	var state := g.power.condition(d)
	var on := state == "running"
	var green := light_of(d)
	if face == "front":
		var main: Color = green if on else Look.c.warn if state in ["dark", "broken"] else Look.c.off
		if state == "starting": p.lamp(Vector2(W - 8, h / 2), 2.1, green, 0.5 + 0.5 * sin(t * 6))
		else: p.lamp(Vector2(W - 8, h / 2), 2.1, main)
		for i: int in bays(k):
			if not filled(d, i): continue
			var b := bay(k, i)
			p.lamp(b.end - Vector2(5, 4.6), 1.25, green if on else Look.c.off, beat(i + d.slot * 3, t, g.power.busy(d)) if on else 1.0)
		tape(p, d, Rect2(24, 8, 62, 9) if k.u == 1 else Rect2(399, h - 16, 62, 9))
	else:
		for i: Dictionary in g.power.inlets(d):
			var q := g.gear.port(i.ref)
			p.lamp(Vector2(q.x - 6, q.y - 2), 1.5, green if i.from and g.power.live(i.from) else Look.c.off)
		link_lights(p, g, d, k, t)
