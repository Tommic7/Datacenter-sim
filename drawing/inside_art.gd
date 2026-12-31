class_name InsideArt extends RefCounted
## What keeps chips cool: coolers, water blocks, hoses, the pump with its radiator, and paste. Also the wear of an old board.
## In real millimetres, like PartArt, which hands these sorts on to here.

static func size(s: Dictionary) -> Vector2:
	match s.goes:
		"cool": return Vector2(94, 78)
		"cardcool": return Vector2(268, 118)
		"loop": return Vector2(150, 118)
	return Vector2(66, 28)

static func part(p: Pen, s: Dictionary, z: Vector2, turn: float) -> void:
	match s.goes:
		"cool": cooler(p, s, z, turn)
		"cardcool": card_block(p, z)
		"loop": pump(p, s, z, turn)
		_:
			p.rect(&"plastic", Rect2(Vector2.ZERO, z), Look.c.dark_face, 3, 1, 3)
			FrontArt.screen(p, Rect2(4, 4, z.x - 8, z.y - 8), { text = "Hello", small = "", line = 0.6 }, {}, true)

# ---------- coolers ----------

## From above. The plain one has only fins; copper has pipes that carry the heat sideways; the tall one has a fan of its own.
static func cooler(p: Pen, s: Dictionary, z: Vector2, turn := 0.0) -> void:
	var id: String = s.get("id", "")
	if s.has("wet"): block(p, z); return
	var metal: Color = Look.c.solder
	p.rect(&"steel", Rect2(0, z.y * 0.1, z.x, z.y * 0.8), Look.shade(metal, -0.38), 2.4, 0.8, 5) # the plate it stands on
	for at: Vector2 in [Vector2(5, z.y * 0.1 + 5), Vector2(z.x - 5, z.y * 0.1 + 5), Vector2(5, z.y * 0.9 - 5), Vector2(z.x - 5, z.y * 0.9 - 5)]: _spring_screw(p, at)
	var body := Rect2(11, 0, z.x - 22, z.y)
	var n := 24 if id == "cool-copper" else 17
	p.rect(&"steel", body, Look.shade(metal, -0.55), 1.6, 0.8, 4)
	for i in n: # fins, edge on
		var x := body.position.x + 1.4 + i * (body.size.x - 2.8) / n
		p.rect(&"steel", Rect2(x, 1, (body.size.x - 2.8) / n * 0.46, z.y - 2), Look.shade(metal, 0.12 if i % 2 else -0.02), 0.3)
	if id == "cool-copper" or id == "cool-tower":
		for i in 4: # heat pipes: up from the plate, and through every fin
			var y := z.y * (0.2 + i * 0.2)
			var x0 := 5.5 if i % 2 else 8.0
			p.path(PackedVector2Array([Vector2(x0, y), Vector2(z.x - x0, y)]), Look.shade(Look.c.pipe, -0.4), 5.4)
			p.path(PackedVector2Array([Vector2(x0, y), Vector2(z.x - x0, y)]), Look.c.pipe, 4.2)
			if p.shading and Look.k.shade > 0: p.line(Vector2(x0, y - 1), Vector2(z.x - x0, y - 1), Color(1, 1, 1, 0.4 * Look.k.shade), 1)
	if id == "cool-tower":
		var mid := z / 2
		p.rect(&"plastic", Rect2(mid - Vector2(33, 33), Vector2(66, 66)), Look.c.bay, 7, 1, 4)
		MachineArt.blades(p, mid, 31, turn, Look.c.dark_face)
	elif id != "cool-copper": # a clip across the middle of the plain one
		p.rect(&"steel", Rect2(4, z.y / 2 - 3, z.x - 8, 6), Look.shade(metal, 0.05), 2, 1, 1.5)

static func _spring_screw(p: Pen, at: Vector2) -> void:
	if p.px > 1.4: return
	p.circle(at, 4, Look.shade(Look.c.solder, -0.45))
	for r: float in [3.4, 2.6]: p.to.draw_arc(at, r, 0, TAU, 20, Look.shade(Look.c.solder, 0.1), 0.5, true)
	MachineArt.screw(p, at, Look.c.solder)

## Copper with narrow channels, under a clear lid. Water enters in the middle and leaves at the edge.
static func block(p: Pen, z: Vector2) -> void:
	p.rect(&"steel", Rect2(0, 6, z.x, z.y - 12), Look.shade(Look.c.solder, -0.3), 4, 0.8, 5)
	for at: Vector2 in [Vector2(6, 12), Vector2(z.x - 6, 12), Vector2(6, z.y - 12), Vector2(z.x - 6, z.y - 12)]: _spring_screw(p, at)
	var r := Rect2(12, 3, z.x - 24, z.y - 6)
	p.rect(&"steel", r, Look.c.pipe, 9, 1, 3)
	var pool := r.grow(-6)
	p.rect(&"steel", pool, Look.shade(Look.c.pipe, -0.3), 6, -0.8)
	for i in int(pool.size.y / 2.6) - 3: p.rect(&"steel", Rect2(pool.position.x + 6, pool.position.y + 5 + i * 2.6, pool.size.x - 12, 1.2), Look.shade(Look.c.pipe, 0.14), 0.4)
	p.rect(&"glass", pool, Color(Look.c.water, 0.34), 6)
	if p.shading and Look.k.shade > 0: p.path(PackedVector2Array([pool.position + Vector2(5, 3), pool.position + Vector2(pool.size.x * 0.6, 3)]), Color(1, 1, 1, 0.5 * Look.k.shade), 1.2)
	for at in fittings(z): fitting(p, at)

## Where hoses join a block: in, and out.
static func fittings(z: Vector2) -> Array[Vector2]: return [Vector2(z.x * 0.34, z.y / 2), Vector2(z.x * 0.66, z.y / 2)]
static func fitting(p: Pen, at: Vector2) -> void:
	p.circle(at + Vector2(0, 0.8), 8.2, Color(Look.c.shadow, 0.25 if p.shading else 0.0))
	p.circle(at, 7.6, Look.shade(Look.c.solder, -0.35))
	p.circle(at, 6.6, Look.c.solder)
	if p.px < 0.8: for i in 12: p.line(at + Vector2.from_angle(i * TAU / 12) * 6.7, at + Vector2.from_angle(i * TAU / 12) * 7.5, Look.shade(Look.c.solder, -0.55), 0.6)
	p.circle(at, 4.4, Look.shade(Look.c.solder, -0.2))

## Over a whole graphics card: one plate, with a channel that runs past the chip and its memory.
static func card_block(p: Pen, z: Vector2) -> void:
	p.rect(&"steel", Rect2(Vector2.ZERO, z), Look.shade(Look.c.solder, -0.12), 6, 1, 5)
	var way := PackedVector2Array([Vector2(26, 30)])
	for i in 5: # there and back, round every corner
		var y0 := 30 + i * (z.y - 60) / 4
		var right := i % 2 == 0
		way.append(Vector2(z.x - 34 if right else 34.0, y0))
		if i < 4: for q in 7: way.append(Vector2(z.x - 34 if right else 34.0, y0 + (z.y - 60) / 8) + Vector2.from_angle(-PI / 2 + q * PI / 6) * (z.y - 60) / 8 * Vector2(1 if right else -1, 1))
	p.path(way, Look.shade(Look.c.pipe, -0.45), 13)
	p.path(way, Look.c.pipe, 11)
	p.path(way, Color(Look.c.water, 0.75), 7)
	for at in fittings(z): fitting(p, at)
	for at: Vector2 in [Vector2(8, 8), Vector2(z.x - 8, 8), Vector2(8, z.y - 8), Vector2(z.x - 8, z.y - 8), Vector2(z.x / 2, 8), Vector2(z.x / 2, z.y - 8)]: MachineArt.screw(p, at, Look.c.solder)

# ---------- the pump and the radiator ----------

static func radiator(p: Pen, r: Rect2) -> void:
	p.rect(&"steel", r, Look.c.dark_face, 3, 0.8)
	var f := r.grow(-minf(5, r.size.y * 0.14))
	p.rect(&"steel", f, Look.c.deep, 1, -0.6)
	var tubes := maxi(3, int(f.size.y / 8))
	var step := f.size.y / tubes
	for i in tubes: # flat tubes, with a zigzag of thin metal between them
		var y := f.position.y + (i + 0.5) * step
		if p.px < 0.8:
			var zig := PackedVector2Array()
			var n := int(f.size.x / 2.4)
			for q in n + 1: zig.append(Vector2(f.position.x + q * f.size.x / n, y + (step * 0.44 if q % 2 else -step * 0.44)))
			p.to.draw_polyline(zig, Look.shade(Look.c.solder, -0.3), 0.5, true)
		p.rect(&"steel", Rect2(f.position.x, y + step * 0.38, f.size.x, step * 0.24), Look.shade(Look.c.solder, -0.05), step * 0.1, 0.5)

static func pump(p: Pen, s: Dictionary, z: Vector2, turn: float) -> void:
	var thick: bool = s.get("radiator", 1.0) < 0.04
	var deep := 34.0 if thick else 24.0
	radiator(p, Rect2(0, 0, z.x, deep))
	for x: float in [0.0, z.x - 9]: p.rect(&"steel", Rect2(x, -1, 9, deep + 2), Look.shade(Look.c.dark_face, 0.06), 2.5, 1, 2) # the tanks at both ends
	var tank := Rect2(4, deep + 9, 56, z.y - deep - 13)
	p.rect(&"glass", tank, Look.shade(Look.c.water, -0.45), 8, 0.6, 4)
	p.rect(&"glass", tank.grow(-3), Color(Look.c.water, 0.85), 6)
	p.rect(&"glass", Rect2(tank.position + Vector2(8, 7), Vector2(4, tank.size.y - 24)), Color(1, 1, 1, 0.38), 2)
	p.circle(Vector2(tank.get_center().x, tank.position.y + 12), 9, Look.c.dark_face) # where it is filled
	p.circle(Vector2(tank.get_center().x, tank.position.y + 12), 6.4, Look.shade(Look.c.dark_face, 0.14))
	p.line(Vector2(tank.get_center().x - 4, tank.position.y + 12), Vector2(tank.get_center().x + 4, tank.position.y + 12), Look.shade(Look.c.dark_face, -0.4), 1.6)
	var mid := Vector2(z.x - 40, deep + 9 + tank.size.y / 2)
	p.rect(&"plastic", Rect2(mid - Vector2(34, tank.size.y / 2), Vector2(70, tank.size.y)), Look.c.chip, 9, 1, 4)
	p.circle(mid, 25, Look.shade(Look.c.chip, 0.12))
	p.circle(mid, 21, Look.shade(Look.c.water, -0.25))
	for i in 6: # the wheel that moves the water
		var a := turn + i * TAU / 6
		var q := PackedVector2Array()
		for k in 8: q.append(mid + Vector2.from_angle(a + k * 0.1) * lerpf(5, 19, k / 7.0))
		p.path(q, Look.c.clear, 2.6)
	p.circle(mid, 5.4, Look.c.solder)
	for at in ports(z): fitting(p, at)
static func ports(z: Vector2) -> Array[Vector2]: return [Vector2(z.x - 8, z.y * 0.42), Vector2(z.x - 8, z.y * 0.84)]

## A hose from a to b, with water in it that moves along. warm: 0 cool to 1 hot. t in seconds, 0 stands still.
static func hose(p: Pen, line: PackedVector2Array, warm: float, t: float, flows: bool, d := 9.0) -> void:
	var tone: Color = (Look.c.water as Color).lerp(Look.c.water_hot, clampf(warm, 0, 1))
	var under := line.duplicate()
	for i in under.size(): under[i] += Vector2(0, 2.4)
	if p.shading: p.path(under, Color(Look.c.shadow, 0.2), d + 2)
	p.path(line, Look.shade(tone, -0.45), d)
	p.path(line, Look.shade(tone, 0.05), d - 1.8)
	if flows and p.px < 1.8: # lighter patches that travel, so you see which way it goes
		var gap := 26.0
		var walked := 0.0
		var next := fposmod(t * 34.0, gap)
		for i in line.size() - 1:
			var long := line[i].distance_to(line[i + 1])
			while next < walked + long:
				var at := line[i].lerp(line[i + 1], (next - walked) / long)
				var way := (line[i + 1] - line[i]) / long
				p.path(PackedVector2Array([at - way * 3.2, at + way * 3.2]), Color(1, 1, 1, 0.34), d * 0.34)
				next += gap
			walked += long
	if p.shading and Look.k.shade > 0:
		var top := line.duplicate()
		for i in top.size(): top[i] -= Vector2(0, d * 0.22)
		p.to.draw_polyline(top, Color(1, 1, 1, 0.36 * Look.k.shade), d * 0.16, true)

## A hose leaves both ends in the direction it is pushed on there.
static func bend(a: Vector2, out_a: Vector2, b: Vector2, out_b: Vector2) -> PackedVector2Array:
	var k := clampf(a.distance_to(b) * 0.42, 18, 90)
	var pts := PackedVector2Array()
	for i in 29: pts.append(a.bezier_interpolate(a + out_a * k, b + out_b * k, b, i / 28.0))
	return pts

# ---------- the board of an old machine ----------

## A round capacitor. A burnt one has pushed its lid up and leaked.
static func capacitor(p: Pen, at: Vector2, r: float, burnt: bool) -> void:
	if burnt:
		var spill := PackedVector2Array()
		for i in 30: spill.append(at + Vector2(1.5, 2) + Vector2.from_angle(i * TAU / 30) * r * (1.42 + 0.16 * sin(i * 0.9 + at.x) + 0.1 * sin(i * 2.1)))
		p.shape(spill, Color("#5a3a20", 0.82))
	PartArt.can(p, at, r)
	if not burnt: return
	p.circle(at, r * 0.84, Color("#a9744a"))
	p.circle(at - Vector2(r, r) * 0.1, r * 0.6, Color("#c79468"))
	for i in 3: # torn open along the cross
		var way := Vector2.from_angle(0.5 + i * TAU / 3)
		p.shape(PackedVector2Array([at + way.orthogonal() * r * 0.12, at + way * r * 0.72, at - way.orthogonal() * r * 0.12]), Color("#2c1a10"))

## Dust on a map of squares, "1" where it lies: overlapping soft heaps and a few threads, the same every time.
static func dust(p: Pen, r: Rect2, map: String, wide: int) -> void:
	if not map: return
	var step := r.size / Vector2(wide, map.length() / wide)
	for i in map.length(): if map[i] == "1":
		var mid := r.position + step * Vector2(i % wide + 0.5, i / wide + 0.5)
		var o := Vector2(MachineArt.dice(i) - 0.5, MachineArt.dice(i + 0.5) - 0.5) * step * 0.7
		p.light(mid + o, step.x * (1.15 + 0.5 * MachineArt.dice(i + 3.3)), Color(Look.c.dust, 0.82))
		if p.px < 1.3 and MachineArt.dice(i + 5.1) > 0.55:
			var a := MachineArt.dice(i + 8.8) * TAU
			var thread := PackedVector2Array()
			for q in 7: thread.append(mid + o + Vector2.from_angle(a + q * 0.45) * (2.0 + q * 0.9))
			p.to.draw_polyline(thread, Color(Look.shade(Look.c.dust, 0.25), 0.6), maxf(0.5, p.px * 0.8), true)
