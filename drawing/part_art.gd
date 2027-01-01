class_name PartArt extends RefCounted
## Everything a machine is built from, in real millimetres and with every contact in its place.
##   PartArt.size(sort)              how large it is
##   PartArt.sides(sort)             the ways to look at it: [["top", "Outside"], ["open", "Opened"]]
##   PartArt.draw(pen, sort, box, part, side)   draws it as large as fits in the middle of `box`
## `sort` is what game.bench.sort(id) gives. `part` is one real part, so that its wear shows; { sort = id } will do.
## A sort nobody drew gets a plain box with its name.

const BLOCK := Vector2(40, 38)
const DRAWN := ["cpu", "mem", "disk", "fan", "psu", "card", "ctl", "sec", "bay"]

## Sorts that are not drawn here may be drawn by InsideArt.part(pen, sort, box, part), with their size from InsideArt.size(sort).
static func _others() -> Script: return load("res://drawing/inside_art.gd") if ResourceLoader.exists("res://drawing/inside_art.gd") else null

static func size(s: Dictionary) -> Vector2:
	if not s.goes in DRAWN and _others() and _others().get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "size"): return _others().size(s)
	match s.goes:
		"cpu": return Vector2(76, 58)
		"mem": return Vector2(133.4, 31.3)
		"disk": return Vector2(101.6, 147) if s.id == "big" else Vector2(69.9, 100.5)
		"fan": return Vector2(60, 74)
		"psu": return Vector2(74, 185)
		"card": return Vector2(268, 118) if s.get("graphics", 0) >= 4 else Vector2(168, 76)
		"ctl": return Vector2(168, 76)
		"sec": return Vector2(20, 26)
		"bay": return BLOCK
	return Vector2(80, 50)

static func sides(s: Dictionary) -> Array:
	match s.goes:
		"cpu": return [["top", "Lid"], ["under", "Contacts"], ["open", "Silicon"]]
		"disk": return [["top", "Outside"], ["open", "Opened"]]
		"psu": return [["top", "Outside"], ["open", "Opened"]]
		"card": return [["top", "Outside"], ["open", "Without its cooler"]]
	return [["top", ""]]

## `turn` is how far a fan or an arm has moved, in radians.
static func draw(p: Pen, sort: Dictionary, r: Rect2, part := {}, side := "top", turn := 0.0) -> void:
	var s := sort.merged({ id = part.get("sort", "") })
	if not s.goes in DRAWN and _others(): _others().part(p, s, r, part); return
	var z := size(s)
	var k := minf(r.size.x / z.x, r.size.y / z.y)
	p.push(r.get_center() - z * k / 2, Vector2(k, k))
	var was := p.px
	p.px = was / k # detail follows the size on the screen
	_paint(p, s, z, side, turn)
	if part.get("broken", false): _scorch(p, z)
	elif part.get("wear", 0.0) > 0.3: _dust(p, z, part.wear)
	p.px = was
	p.pop()

## Burnt through: a dark bloom with a hard middle, where it happened.
static func _scorch(p: Pen, z: Vector2) -> void:
	var at := z * Vector2(0.62, 0.42)
	var r := minf(z.x, z.y) * 0.3
	for i in 7: p.circle(at + Vector2(MachineArt.dice(i) - 0.5, MachineArt.dice(i + 9) - 0.5) * r * 0.5, r * (1 - i * 0.12), Color(0.08, 0.05, 0.04, 0.16))
	p.circle(at, r * 0.16, Color(0.05, 0.03, 0.03, 0.9))
	for i in 5: p.line(at, at + Vector2.from_angle(i * 1.3) * r * (0.3 + 0.3 * MachineArt.dice(i + 3)), Color(0.05, 0.03, 0.03, 0.7), r * 0.05)

## Years of air went past it.
static func _dust(p: Pen, z: Vector2, wear: float) -> void:
	for i in int(wear * 90):
		var at := z * Vector2(MachineArt.dice(i + 0.3), 0.04 + 0.92 * pow(MachineArt.dice(i + 7.7), 0.6))
		p.circle(at.clamp(Vector2.ONE * 2, z - Vector2.ONE * 2), 0.5 + MachineArt.dice(i + 2.2) * 1.4, Color(0.72, 0.7, 0.66, 0.16))

static func _paint(p: Pen, s: Dictionary, z: Vector2, side: String, turn: float) -> void:
	match s.goes:
		"cpu": _cpu(p, s, z, side)
		"mem": _mem(p, s, z)
		"disk":
			if s.id == "big": _platters(p, turn, z) if side == "open" else _disk(p, s, z)
			else: _flash(p, s, z) if side == "open" else _disk(p, s, z)
		"fan": _fan(p, z, turn)
		"psu": _psu(p, s, z, side, turn)
		"card": _card(p, s, z, side, turn)
		"ctl": _ctl(p, s, z)
		"sec": _sec(p, z)
		"bay": block(p, s)
		_:
			p.rect(&"plastic", Rect2(Vector2.ZERO, z), Look.c.dark_face, 3, 1, 6)
			p.text(s.name, z / 2, 7, Look.ink_on(Look.c.dark_face), 0, 600, z.x - 6)

# ---------- what boards are made of ----------

## A circuit board: solder mask, a copper pour that shows through as traces, and holes at the ends of the traces.
static func board(p: Pen, r: Rect2, seed := 1.0) -> void:
	p.rect(&"plastic", r, Look.c.board, 1.6, 0.5, 5)
	if p.px > 0.6: return
	var inner := r.grow(-3)
	var n := int(inner.size.y / 2.6)
	for i in n: # each trace runs, steps aside at 45 degrees and ends in a hole
		var y := inner.position.y + (i + 0.5) * inner.size.y / n
		var x := inner.position.x + MachineArt.dice(seed + i) * inner.size.x * 0.55
		var long := inner.size.x * (0.15 + 0.3 * MachineArt.dice(seed + i * 3.7))
		var step := (2.6 if MachineArt.dice(seed + i * 9.1) > 0.5 else -2.6) * (1 if i > 0 and i < n - 1 else 0)
		var end := Vector2(minf(x + long + absf(step), inner.end.x), y + step)
		p.path(PackedVector2Array([Vector2(x, y), Vector2(x + long * 0.5, y), Vector2(x + long * 0.5 + absf(step), y + step), end]), Look.c.trace, maxf(0.35, p.px * 0.7))
		for at: Vector2 in [Vector2(x, y), end]:
			p.circle(at, 0.65, Look.c.brass)
			p.circle(at, 0.28, Look.c.hole)

## A chip in its black case: legs or balls at the edge, a dot at pin one and its marking.
static func chip(p: Pen, r: Rect2, text := "", legs := true) -> void:
	if legs and p.px < 0.5:
		var n := maxi(2, int(r.size.x / 1.6))
		for i in n: for y: float in [r.position.y - 0.9, r.end.y - 0.3]: p.rect(&"steel", Rect2(r.position.x + (i + 0.5) * r.size.x / n - 0.35, y, 0.7, 1.2), Look.c.solder)
	p.rect(&"plastic", r, Look.c.chip, 0.6, 0.6, 1.2)
	p.circle(r.position + Vector2(1.5, 1.5), 0.45, Look.shade(Look.c.chip, 0.3))
	if text: p.text(text, r.get_center(), minf(r.size.y * 0.3, r.size.x * 0.2), Color(Look.ink_on(Look.c.chip), 0.7), 0, 500, r.size.x - 1)

## A small ceramic capacitor or resistor, lying or upright.
static func cap(p: Pen, at: Vector2, colour: Color, upright := false) -> void:
	if p.px > 0.35: return
	var z := Vector2(0.9, 1.8) if upright else Vector2(1.8, 0.9)
	p.rect(&"steel", Rect2(at - z / 2, z), Look.c.solder, 0.15)
	var body := Vector2(z.x, z.y * 0.5) if upright else Vector2(z.x * 0.5, z.y)
	p.rect(&"plastic", Rect2(at - body / 2, body), colour)

## A round capacitor seen from above, with the cross that lets it burst safely.
static func can(p: Pen, at: Vector2, r: float) -> void:
	p.circle(at + Vector2(0, r * 0.18), r * 1.05, Color(Look.c.shadow, 0.3 if p.shading else 0.0))
	p.circle(at, r, Look.c.chip)
	p.circle(at, r * 0.86, Look.c.solder)
	if p.px < r * 0.12: for a: float in [PI / 4, -PI / 4]: p.line(at - Vector2.from_angle(a) * r * 0.55, at + Vector2.from_angle(a) * r * 0.55, Look.shade(Look.c.solder, -0.35), r * 0.09)

## A row of gold contacts along an edge.
static func fingers(p: Pen, at: Vector2, n: int, pitch: float, long: float) -> void:
	if p.px > pitch * 0.9: p.rect(&"steel", Rect2(at, Vector2(n * pitch, long)), Look.shade(Look.c.brass, -0.2)); return
	for i in n:
		p.rect(&"steel", Rect2(at + Vector2(i * pitch + pitch * 0.14, 0), Vector2(pitch * 0.72, long)), Look.c.brass, pitch * 0.12)
		if p.shading and p.px < pitch * 0.25 and Look.k.shade > 0: p.rect(&"steel", Rect2(at + Vector2(i * pitch + pitch * 0.22, long * 0.1), Vector2(pitch * 0.2, long * 0.8)), Look.shade(Look.c.brass, 0.4), pitch * 0.08)

## A paper label: a coloured band, a line of text, and a bar code that is really different for every part.
static func label(p: Pen, r: Rect2, name: String, line: String, band: Color) -> void:
	p.rect(&"plastic", r, Look.c.tape, 1)
	p.rect(&"plastic", Rect2(r.position, Vector2(r.size.x, r.size.y * 0.16)), band, 1)
	var t := minf(r.size.y * 0.15, r.size.x * 0.11)
	p.text(name, r.position + Vector2(r.size.x * 0.06, r.size.y * 0.32), t, Look.c.tape_ink, -1, 650, r.size.x * 0.88)
	p.text(line, r.position + Vector2(r.size.x * 0.06, r.size.y * 0.52), t * 0.72, Look.c.tape_ink, -1, 450, r.size.x * 0.88)
	if p.px > 0.5: return
	var x := r.position.x + r.size.x * 0.06
	var i := 0
	while x < r.end.x - r.size.x * 0.1:
		var w := 0.3 + 0.7 * MachineArt.dice(hash(name) % 997 + i)
		if i % 2 == 0: p.rect(&"plastic", Rect2(x, r.position.y + r.size.y * 0.68, w, r.size.y * 0.22), Look.c.tape_ink)
		x += w
		i += 1

static func watts(s: Dictionary) -> String: return "%d W at full load" % roundi(s.max)

# ---------- processors ----------

static func _cpu(p: Pen, s: Dictionary, z: Vector2, side: String) -> void:
	var all := Rect2(Vector2.ZERO, z)
	p.rect(&"plastic", all, Look.c.board, 1.4, 0.4, 5)
	p.outline(all.grow(-0.9), Color(Look.c.brass, 0.7), 0.35, 1)
	p.shape(PackedVector2Array([Vector2(1.8, z.y - 1.8), Vector2(6, z.y - 1.8), Vector2(1.8, z.y - 6)]), Look.c.brass) # shows which way round it goes
	match side:
		"under":
			var step := 1.7
			var cols := int((z.x - 8) / step)
			var rows := int((z.y - 8) / step)
			var from := (z - Vector2(cols, rows) * step) / 2
			var hollow := Rect2(z / 2 - Vector2(11, 8), Vector2(22, 16))
			for y in rows: for x in cols:
				var at := from + Vector2(x + 0.5, y + 0.5) * step
				if hollow.has_point(at) or (x < 2 and y > rows - 3): continue
				if p.px > 0.5 and (x + y) % 2: continue
				p.rect(&"steel", Rect2(at - Vector2(0.52, 0.42), Vector2(1.04, 0.84)), Look.c.brass, 0.3)
			for y in 5: for x in 8: cap(p, hollow.position + Vector2(2.2 + x * 2.5, 2.4 + y * 2.8), Look.shade(Look.c.feed_b, -0.35), true)
		"open":
			for i in 14: cap(p, Vector2(9 + i * 4.4, 6), Look.shade(Look.c.feed_b, -0.35), true)
			for i in 14: cap(p, Vector2(9 + i * 4.4, z.y - 6), Look.shade(Look.c.feed_b, -0.35), true)
			p.outline(Rect2(7, 9.5, z.x - 14, z.y - 19), Color(Look.c.chip, 0.75), 1.1, 3) # the glue that held the lid
			_die(p, s, z)
		_:
			for i in 9: cap(p, Vector2(1.9, 10 + i * 4.4), Look.shade(Look.c.feed_b, -0.35), true)
			for i in 9: cap(p, Vector2(z.x - 1.9, 10 + i * 4.4), Look.shade(Look.c.feed_b, -0.35), true)
			var lid := Rect2(5, 4, z.x - 10, z.y - 8)
			p.rect(&"steel", lid, Look.shade(Look.c.solder, -0.14), 2.6, 1, 2) # the flange
			var top := lid.grow_individual(-4.5, -3.5, -4.5, -3.5)
			p.rect(&"steel", top, Look.c.solder, 2, 1)
			var ink := Color(Look.ink_on(Look.c.solder), 0.62)
			p.text(s.name, Vector2(top.position.x + 4, top.position.y + 11), 7, ink, -1, 650, top.size.x - 8)
			p.text("%d cores, speed %s" % [s.get("cores", 0), str(s.get("speed", 1.0))], Vector2(top.position.x + 4, top.position.y + 20), 3.6, ink, -1, 500)
			p.text(watts(s), Vector2(top.position.x + 4, top.position.y + 26), 3.6, ink, -1, 500)
			for y in 8: for x in 8: if MachineArt.dice(hash(s.id) % 971 + y * 8 + x) > 0.45 or x == 0 or y == 7: p.rect(&"steel", Rect2(top.end - Vector2(11.5, 11.5) + Vector2(x, y) * 1.1, Vector2(1.12, 1.12)), ink)

## The silicon itself. The player's own chip shows the blocks they laid out, a bought one its cores around the cache.
static func _die(p: Pen, s: Dictionary, z: Vector2) -> void:
	var chips := App.game.part("chips") as ChipsPart
	var own: Dictionary = chips.data.made.get(s.get("own", ""), {}) if chips and s.get("own") else {}
	var cells: String = own.get("cells", "")
	var cols: int = own.get("side", 0)
	if not cells:
		var cores: int = s.get("cores", 8)
		cols = ceili(sqrt(cores * 2.0)) + 1
		var rows := ceili(float(cores) / cols) * 2 + 1
		for y in rows: for x in cols: cells += "c" if y == rows / 2 else ("F" if s.get("speed", 1.0) > 1.2 else "s") if cells.count("F") + cells.count("s") < cores else "."
	var rows := cells.length() / cols
	var cell := minf(34.0 / cols, 30.0 / rows)
	var r := Rect2(z / 2 - Vector2(cols, rows) * cell / 2, Vector2(cols, rows) * cell)
	p.rect(&"glass", r.grow(1.4), Look.shade(Look.c.chip, 0.1), 0.5, 0.6, 2)
	var tone := { "F": Look.c.latch_compute, "s": Look.c.latch_compute.lerp(Look.c.chip, 0.35), "c": Look.c.latch_storage.lerp(Look.c.chip, 0.45), "g": Look.c.latch_gpu, "e": Look.c.fibre, ".": Look.shade(Look.c.chip, 0.16) }
	for i in cells.length():
		var b := Rect2(r.position + Vector2(i % cols, i / cols) * cell, Vector2(cell, cell)).grow(-cell * 0.035)
		var colour: Color = tone.get(cells[i], Look.c.chip)
		p.rect(&"glass", b, colour.lerp(Look.c.chip, 0.45), 0.1)
		if p.px > cell * 0.06: continue
		match cells[i]: # what is inside each block, as you see it under a microscope
			"c": for y in 5: for x in 5: p.rect(&"glass", Rect2(b.position + b.size * Vector2(x * 0.19 + 0.04, y * 0.19 + 0.04), b.size * 0.15), colour)
			"g": for y in 3: for x in 3: p.rect(&"glass", Rect2(b.position + b.size * Vector2(x * 0.32 + 0.04, y * 0.32 + 0.04), b.size * 0.27), colour)
			".": pass
			_:
				for half in (2 if cells[i] == "s" else 1):
					var w := 0.44 if cells[i] == "s" else 0.92
					var o := b.position + b.size * Vector2(0.04 + half * 0.48, 0.04)
					p.rect(&"glass", Rect2(o, b.size * Vector2(w, 0.34)), colour)
					p.rect(&"glass", Rect2(o + b.size * Vector2(0, 0.38), b.size * Vector2(w * 0.55, 0.54)), Look.shade(colour, 0.18))
					p.rect(&"glass", Rect2(o + b.size * Vector2(w * 0.6, 0.38), b.size * Vector2(w * 0.4, 0.25)), Look.shade(colour, -0.15))
					p.rect(&"glass", Rect2(o + b.size * Vector2(w * 0.6, 0.67), b.size * Vector2(w * 0.4, 0.25)), Look.shade(colour, 0.08))

# ---------- memory ----------

static func _mem(p: Pen, s: Dictionary, z: Vector2) -> void:
	board(p, Rect2(Vector2.ZERO, z), 4)
	for x: float in [0.0, z.x]: p.circle(Vector2(x, z.y * 0.52), 1.7, Look.c.deep) # where the clips of the slot hold it
	fingers(p, Vector2(3, z.y - 4.4), 75, 0.85, 3.8)
	fingers(p, Vector2(70.6, z.y - 4.4), 70, 0.85, 3.8)
	p.rect(&"hole", Rect2(67.2, z.y - 5, 2.9, 5.3), Look.c.deep, 0.8) # the notch, so it only goes in one way round
	var big: bool = s.get("feeds", 4) > 4
	for i in 10:
		var x := 5.0 + i * 12.6 + (0.0 if i < 5 else 0.6)
		if i == 5: chip(p, Rect2(x, 9, 10.4, 9), "", false); continue # hands the commands on to all the others
		for y: float in ([3.2, 13.8] if big else [6.5]):
			chip(p, Rect2(x + 0.6, y, 9.2, 9.4 if big else 11.5), "%d GB" % (8 if big else 4), false)
		for q in 4: cap(p, Vector2(x + 1.6 + q * 2.3, 24.6), Look.shade(Look.c.feed_b, -0.35))
	if not big: p.text(s.name, Vector2(z.x / 2, 3.2), 2.6, Look.c.silk, 0, 600)

# ---------- disks ----------

static func _disk(p: Pen, s: Dictionary, z: Vector2) -> void:
	var big: bool = s.id == "big"
	var fast: bool = s.id == "nvme"
	p.rect(&"steel", Rect2(Vector2.ZERO, z), Look.c.solder if not fast else Look.c.dark_face, 3, 1, 6)
	if fast: for i in 9: p.rect(&"steel", Rect2(5 + i * 6.9, 5, 3.6, 36), Look.shade(Look.c.dark_face, -0.3), 1.6, -0.6) # fins, because it gets hot
	elif big:
		p.rect(&"steel", Rect2(5, 5, z.x - 10, z.y - 26), Look.shade(Look.c.solder, 0.1), 6, 0.7)
		p.circle(Vector2(z.x / 2, 47), 11, Look.shade(Look.c.solder, -0.1)) # over the spindle
		p.circle(Vector2(z.x / 2, 47), 9.6, Look.shade(Look.c.solder, 0.05))
	for at: Vector2 in [Vector2(4, 4), Vector2(z.x - 4, 4), Vector2(4, z.y - 15), Vector2(z.x - 4, z.y - 15)]: MachineArt.screw(p, at, Look.c.solder)
	var band: Color = Look.c.latch_storage if big else Look.c.latch_gpu if fast else Look.c.latch_compute
	label(p, Rect2(12, 66, z.x - 24, 52) if big else Rect2(7, 46, z.x - 14, 34), s.name, "%d TB, %s" % [s.get("tb", 0), watts(s)], band)
	_plug_row(p, z)

## The connector every disk ends in: fifteen contacts for power, a gap that says which way is up, and seven for data.
static func _plug_row(p: Pen, z: Vector2) -> void:
	var x := z.x / 2 - 21
	p.rect(&"plastic", Rect2(x - 3, z.y - 10, 48, 10), Look.c.chip, 1, -0.6)
	p.rect(&"plastic", Rect2(x, z.y - 7.4, 23.4, 6.6), Look.shade(Look.c.chip, 0.12), 0.5)
	p.rect(&"plastic", Rect2(x + 28.5, z.y - 7.4, 12.6, 6.6), Look.shade(Look.c.chip, 0.12), 0.5)
	fingers(p, Vector2(x + 2, z.y - 6.6), 15, 1.27, 5.4)
	fingers(p, Vector2(x + 30.3, z.y - 6.6), 7, 1.27, 5.4)

## A hard disk with its lid off: mirrors that spin, and an arm that floats over them.
static func _platters(p: Pen, turn: float, z: Vector2) -> void:
	p.rect(&"steel", Rect2(Vector2.ZERO, z), Look.c.solder, 3, 1, 6)
	p.rect(&"steel", Rect2(3.5, 3.5, z.x - 7, z.y - 17), Look.shade(Look.c.solder, -0.28), 9, -0.8)
	var mid := Vector2(z.x / 2, 51)
	p.circle(mid + Vector2(0, 1.5), 47, Color(Look.c.shadow, 0.35 if p.shading else 0.0))
	p.circle(mid, 46.5, Look.shade(Look.c.mirror, -0.35))
	p.circle(mid, 46, Look.c.mirror)
	if p.shading and Look.k.shade > 0: # light sweeps over a mirror in two soft fans
		for side: float in [-0.9, PI - 0.9]: for i in 14:
			var fan := PackedVector2Array([mid])
			var half := 0.42 * (1 - i / 14.0)
			for q in 9: fan.append(mid + Vector2.from_angle(side + lerpf(-half, half, q / 8.0)) * 45.6)
			p.to.draw_colored_polygon(fan, Color(1, 1, 1, 0.045))
	for r: float in [44.6, 18.4]: p.arc(mid, r, 0, TAU, Color(Look.c.shadow, 0.16), 0.4)
	p.circle(mid, 15.5, Look.shade(Look.c.solder, -0.12))
	p.circle(mid, 13.6, Look.shade(Look.c.solder, 0.14))
	for i in 6: MachineArt.screw(p, mid + Vector2.from_angle(i * TAU / 6 + 0.3) * 9.6, Look.c.solder)
	p.circle(mid, 4.2, Look.shade(Look.c.solder, -0.2))
	var hinge := Vector2(z.x - 21, 113)
	p.rect(&"steel", Rect2(z.x - 46, 104, 38, 24), Look.shade(Look.c.dark_face, 0.1), 7, 0.8, 2) # the magnet that swings the arm
	var tip := hinge + (mid + Vector2(12, 27) - hinge).rotated(0.16 * sin(turn * 0.7)) # it swings over the tracks
	var way := (tip - hinge).normalized()
	var out := way.orthogonal()
	p.shape(PackedVector2Array([hinge + out * 7, hinge + way * 24 + out * 4.4, tip + out * 1.3, tip - out * 1.3, hinge + way * 24 - out * 4.4, hinge - out * 7]), Look.shade(Look.c.solder, -0.05))
	p.shape(PackedVector2Array([hinge + way * 13 + out * 2.6, hinge + way * 32 + out * 1, hinge + way * 32 - out * 1, hinge + way * 13 - out * 2.6]), Look.shade(Look.c.solder, -0.4))
	var wire := PackedVector2Array() # the ribbon that carries what the heads read
	for i in 13: wire.append(hinge.bezier_interpolate(hinge + Vector2(-8, 16), Vector2(28, 128), Vector2(20, 116), i / 12.0))
	p.path(wire, Look.c.feed_b, 2.2)
	p.rect(&"plastic", Rect2(12, 108, 15, 11), Look.c.board, 1, 0.5)
	chip(p, Rect2(15.5, 111, 8, 5))
	p.circle(hinge, 8, Look.shade(Look.c.solder, 0.12))
	p.circle(hinge, 6.6, Look.shade(Look.c.solder, -0.1))
	MachineArt.screw(p, hinge, Look.c.solder)
	p.rect(&"plastic", Rect2(tip - Vector2(1.5, 1.2), Vector2(3, 2.4)), Look.c.chip, 0.3)
	_plug_row(p, z)

## A flash disk with its lid off: nothing moves in here.
static func _flash(p: Pen, s: Dictionary, z: Vector2) -> void:
	p.rect(&"steel", Rect2(Vector2.ZERO, z), Look.c.solder, 3, 1, 6)
	p.rect(&"steel", Rect2(2.5, 2.5, z.x - 5, z.y - 5), Look.shade(Look.c.solder, -0.3), 2, -0.6)
	board(p, Rect2(4.5, 5, z.x - 9, z.y - 7), 11)
	var full: bool = s.get("tb", 4) > 4
	for y in (3 if full else 2): for x in 2: chip(p, Rect2(9 + x * 28, 9 + y * 18.5, 22, 14.5), "%d TB" % (s.tb / (6 if full else 4)) if s.get("tb", 0) % (6 if full else 4) == 0 else "Flash")
	chip(p, Rect2(12, 69, 17, 15), "Controller")
	chip(p, Rect2(37, 70, 11, 13), "Cache")
	for i in 3: can(p, Vector2(56, 70 + i * 6.4), 2.7) # enough power to finish writing when the current stops
	for i in 9: cap(p, Vector2(10 + i * 2.6, 87.4), Look.shade(Look.c.feed_b, -0.35), true)
	_plug_row(p, z)

# ---------- fans and power ----------

static func _fan(p: Pen, z: Vector2, turn: float) -> void:
	var w := z.x
	for i in 4: # the lead: power, earth, speed out, speed in
		var from := Vector2(w - 16 + i * 1.7, w - 3)
		var to := Vector2(w - 21.6 + i * 2.54, w + 7)
		var wire := PackedVector2Array()
		for q in 9: wire.append(from.bezier_interpolate(from + Vector2(0, 5), to - Vector2(0, 5), to, q / 8.0))
		p.path(wire, [Look.c.rubber, Look.c.warn, Look.c.carrier, Look.c.copper][i], 1.4)
	p.rect(&"plastic", Rect2(w - 24, w + 6, 12, 8), Look.c.clear, 0.8, 0.7)
	for i in 4: p.rect(&"steel", Rect2(w - 22.2 + i * 2.54, w + 8.6, 1.2, 5.4), Look.c.brass, 0.2)
	p.rect(&"plastic", Rect2(0, 0, w, w), Look.c.bay, 5, 1, 5)
	for x: float in [5.0, w - 5]: for y: float in [5.0, w - 5]:
		p.circle(Vector2(x, y), 2.7, Look.shade(Look.c.bay, -0.35))
		p.circle(Vector2(x, y), 1.9, Look.c.deep)
	var mid := Vector2(w, w) / 2
	p.circle(mid, w * 0.475, Look.shade(Look.c.bay, -0.3))
	p.circle(mid, w * 0.46, Look.c.hole)
	for i in 3: # what holds the motor, behind the blades
		var a := i * TAU / 3 + 0.5
		p.line(mid, mid + Vector2.from_angle(a) * w * 0.46, Look.shade(Look.c.bay, 0.05), 3)
	for i in 7: # each blade is wide at the tip and swept back, darker where it dips away
		var a := turn + i * TAU / 7
		var q := PackedVector2Array()
		for k in 9: q.append(mid + Vector2.from_angle(a + 0.62 * pow(k / 8.0, 1.4)) * lerpf(w * 0.15, w * 0.44, k / 8.0))
		for k in 5: q.append(mid + Vector2.from_angle(a + 0.62 + k * 0.155) * w * 0.44)
		for k in 9: q.append(mid + Vector2.from_angle(a + 0.62 + 0.62 - 0.62 * pow(k / 8.0, 0.8)) * lerpf(w * 0.44, w * 0.15, k / 8.0))
		p.shape(q, Look.shade(Look.c.rail, -0.18))
		p.path(q.slice(0, 9), Look.shade(Look.c.rail, 0.25), 0.7)
	p.circle(mid, w * 0.17, Look.c.dark_face)
	p.circle(mid, w * 0.145, Look.c.tape)
	p.text("60 mm", mid - Vector2(0, 2.6), 3.6, Look.c.tape_ink, 0, 650)
	p.text("12 V, 14 W", mid + Vector2(0, 2.4), 2.5, Look.c.tape_ink, 0, 500)

static func _psu(p: Pen, s: Dictionary, z: Vector2, side: String, turn: float) -> void:
	p.rect(&"plastic", Rect2(14, z.y - 9, 46, 9), Look.c.board, 0.8, 0.4) # the edge that goes into the machine
	fingers(p, Vector2(16, z.y - 7.6), 6, 3.2, 7)
	fingers(p, Vector2(36.4, z.y - 7.6), 8, 1.1, 7)
	fingers(p, Vector2(46.6, z.y - 7.6), 4, 3.2, 7)
	var body := Rect2(0, 9, z.x, z.y - 18)
	p.rect(&"steel", body, Look.c.metal, 1.6, 1, 6)
	var grip := PackedVector2Array() # pull here
	for i in 17: grip.append(Vector2(10, 10).bezier_interpolate(Vector2(8, -3), Vector2(36, -3), Vector2(34, 10), i / 16.0))
	p.path(grip, Look.c.chip, 3.4)
	p.rect(&"plastic", Rect2(63, 3, 6, 16), Look.c.latch_compute, 2, 1, 1)
	if side != "open":
		p.vents(Rect2(6, 20, z.x - 12, 26), 5)
		label(p, Rect2(8, 58, z.x - 16, 62), s.name, "In: 230 V. Out: 12 V, 800 W", Look.c.feed_a)
		p.vents(Rect2(6, 134, z.x - 12, 30), 5)
		return
	p.rect(&"steel", body.grow(-2), Look.shade(Look.c.metal, -0.45), 1, -0.8)
	board(p, Rect2(4, 52, z.x - 8, z.y - 64), 23)
	p.rect(&"plastic", Rect2(5, 13, 40, 36), Look.c.bay, 3, 0.8)
	MachineArt.blades(p, Vector2(25, 31), 17, turn, Look.c.dark_face)
	p.rect(&"plastic", Rect2(49, 13, 20, 27), Look.c.socket, 1.5, 0.6) # the inlet, from above
	for i in 3: p.rect(&"steel", Rect2(52 + i * 5.6, 36, 2.6, 10), Look.c.pin, 0.4)
	for at: Vector2 in [Vector2(17, 66), Vector2(17, 87)]: can(p, at, 9.4) # they hold enough to bridge a blink of the lights
	for i in 2: # coils, wound by hand in real life
		var at := Vector2(50, 65 + i * 24)
		p.circle(at, 9.5, Look.c.chip)
		for q in 22: p.line(at + Vector2.from_angle(q * TAU / 22) * 4.2, at + Vector2.from_angle(q * TAU / 22 + 0.12) * 9.9, Look.shade(Look.c.feed_b, -0.15 + 0.2 * (q % 2)), 1.7)
		p.circle(at, 3.7, Look.c.deep)
	p.rect(&"plastic", Rect2(12, 104, 30, 27), Look.c.latch_storage.lerp(Look.c.chip, 0.2), 1.6, 0.9, 2) # the transformer: 380 V on one side, 12 V on the other
	p.rect(&"plastic", Rect2(12, 112, 30, 11), Look.c.chip, 0.6, 0.6)
	p.text("380 V to 12 V", Vector2(27, 117.6), 3.4, Look.ink_on(Look.c.chip), 0, 550)
	for i in 4: # heat sinks with their switches
		p.rect(&"steel", Rect2(48, 105 + i * 7, 20, 3.6), Look.c.solder, 0.5, 0.8, 1)
	for i in 4: can(p, Vector2(14 + i * 13, 146), 4.6)
	for i in 5: chip(p, Rect2(9 + i * 12, 156, 7, 6))

# ---------- cards ----------

## The metal strip that closes the slot, the board, and the contacts that go into the machine.
static func _card_base(p: Pen, z: Vector2, seed: float) -> void:
	board(p, Rect2(4, 0, z.x - 4, z.y - 9), seed)
	p.rect(&"plastic", Rect2(44, z.y - 9.6, 13, 9.6), Look.c.board, 0.6)
	p.rect(&"plastic", Rect2(59, z.y - 9.6, 72, 9.6), Look.c.board, 0.6)
	fingers(p, Vector2(45, z.y - 8.4), 11, 1.0, 7.8)
	fingers(p, Vector2(60, z.y - 8.4), 70, 1.0, 7.8)
	p.rect(&"steel", Rect2(0, -6, 3.4, z.y + 2), Look.c.solder, 0.6, 0.8, 2)
	p.rect(&"steel", Rect2(-8, -6, 10, 3.4), Look.c.solder, 0.6, 0.8)

static func _card(p: Pen, s: Dictionary, z: Vector2, side: String, turn: float) -> void:
	var big: bool = s.get("graphics", 0) >= 4
	_card_base(p, z, 31)
	if side == "open":
		var mid := Vector2(z.x * (0.46 if big else 0.5), (z.y - 9) / 2)
		var die := 27.0 if big else 15.0
		p.rect(&"plastic", Rect2(mid - Vector2.ONE * die, Vector2.ONE * die * 2), Look.shade(Look.c.board, -0.25), 1.4, 0.6, 2)
		for i in (6 if big else 4): # memory, as close to the chip as it gets
			var up := i % 2 == 0
			if big: chip(p, Rect2(mid + Vector2(-25 + (i >> 1) * 17.4, -23 if up else 11), Vector2(15, 12)), "16 GB", false)
			else: chip(p, Rect2(mid + Vector2(-34 if i < 2 else 20, -14 if up else 3), Vector2(13, 11)), "2 GB")
		var core := Rect2(mid - (Vector2(20, 9) if big else Vector2(8.5, 8.5)), Vector2(40, 18) if big else Vector2(17, 17))
		p.rect(&"glass", core, Look.c.mirror.lerp(Look.c.latch_gpu, 0.35), 0.5, 0.8, 1)
		var cols := 10 if big else 4
		var rows := 4
		for y in rows: for x in cols: p.rect(&"glass", Rect2(core.position + Vector2(x, y) * core.size / Vector2(cols, rows), core.size / Vector2(cols, rows)).grow(-0.3), Look.c.latch_gpu.lerp(Look.c.chip, 0.35 + 0.12 * ((x + y) % 2)))
		for i in (11 if big else 5): # each pair feeds the chip a share of its current
			var x := z.x - (46.0 if big else 34.0)
			var y := 8.0 + i * (8.8 if big else 11.4)
			p.rect(&"plastic", Rect2(x, y, 9, 7.4), Look.shade(Look.c.dark_face, 0.1), 0.8, 0.8, 1)
			p.text("R15", Vector2(x + 4.5, y + 3.8), 2.6, Look.ink_on(Look.c.dark_face), 0, 500)
			chip(p, Rect2(x + 12, y + 1.2, 5, 5))
			can(p, Vector2(x + 23, y + 3.7), 2.8)
		_card_power(p, z, big)
		return
	var hood := Rect2(8, 3, z.x - 12, z.y - 17)
	p.rect(&"plastic", hood, Look.c.dark_face, 5, 1, 5)
	var n := 2 if big else 1
	var r := hood.size.y / 2 - 5
	var fins := Rect2(hood.position + Vector2(6, 6), hood.size - Vector2(12, 12))
	p.rect(&"steel", fins, Look.c.deep, 3, -0.8)
	for i in int(fins.size.x / 2.6): p.rect(&"steel", Rect2(fins.position.x + 1.2 + i * 2.6, fins.position.y + 1, 1.1, fins.size.y - 2), Look.shade(Look.c.solder, -0.25))
	for i in n:
		var at := Vector2(hood.position.x + hood.size.x * ((0.27 + i * 0.46) if big else 0.68), hood.get_center().y)
		p.circle(at, r + 2.4, Look.c.dark_face)
		MachineArt.blades(p, at, r + 1, turn + i, Look.c.latch_gpu)
	p.rect(&"plastic", Rect2(z.x / 2 - 17 if big else 15.0, hood.get_center().y - 9, 34, 18), Look.c.dark_face, 2.4, 0.8, 1)
	p.text(str(s.graphics), Vector2(z.x / 2 if big else 32.0, hood.get_center().y - 2), 9, Look.ink_on(Look.c.dark_face), 0, 700)
	p.text("graphics", Vector2(z.x / 2 if big else 32.0, hood.get_center().y + 5.4), 3.6, Look.ink_on(Look.c.dark_face), 0, 500)
	for x: float in [12.0, z.x - 8]: for y: float in [7.0, z.y - 18]: MachineArt.screw(p, Vector2(x, y), Look.c.dark_face)
	_card_power(p, z, big)

static func _card_power(p: Pen, z: Vector2, big: bool) -> void:
	if not big: return
	p.rect(&"plastic", Rect2(z.x - 5, 16, 11, 22), Look.c.chip, 1, 0.8, 1) # twelve thick contacts: 350 W do not fit through the edge
	for y in 6: for x in 2: p.rect(&"hole", Rect2(z.x - 3.6 + x * 4.4, 17.8 + y * 3.2, 3.2, 2.3), Look.c.brass if p.px < 0.4 else Look.c.hole, 0.4)

static func _ctl(p: Pen, s: Dictionary, z: Vector2) -> void:
	_card_base(p, z, 47)
	p.rect(&"steel", Rect2(62, 12, 38, 38), Look.shade(Look.c.solder, -0.2), 1.4, 0.8, 3) # it thinks hard enough to need cooling
	for i in 9: p.rect(&"steel", Rect2(63.4 + i * 4.1, 12.6, 1.9, 36.8), Look.c.solder, 0.5, 0.9)
	for i in 2: # a cable to the disks in each
		var r := Rect2(z.x - 12, 7 + i * 27, 14, 22)
		p.rect(&"steel", r, Look.c.jack, 0.8, 0.8, 1)
		p.rect(&"hole", r.grow(-2), Look.c.hole, 0.6)
		fingers(p, r.position + Vector2(3.4, 4.2), 9, 0.8, 5)
		fingers(p, r.position + Vector2(3.4, 12.6), 9, 0.8, 5)
	for i in 3: chip(p, Rect2(108, 9 + i * 15, 13, 10.5), "Cache")
	for i in 5: can(p, Vector2(130 + (i % 2) * 8, 12 + i * 8.4), 2.8)
	if s.id == "ctl-b": # keeps what is not written yet alive when the power goes
		p.rect(&"plastic", Rect2(12, 9, 44, 32), Look.c.latch_compute, 3, 1, 4)
		p.text("Battery", Vector2(34, 21), 6, Look.ink_on(Look.c.latch_compute), 0, 650)
		p.text("holds 72 hours", Vector2(34, 29), 3.8, Look.ink_on(Look.c.latch_compute), 0, 500)
		for i in 2: p.path(PackedVector2Array([Vector2(40 + i * 3, 41), Vector2(40 + i * 3, 47), Vector2(44 + i * 3, 52)]), Look.c.warn if i else Look.c.rubber, 1.5)
		p.rect(&"plastic", Rect2(41, 51, 9, 6), Look.c.clear, 0.6, 0.7)
	else:
		chip(p, Rect2(18, 14, 15, 11), "Flash")
		chip(p, Rect2(40, 32, 11, 9))
		for i in 8: cap(p, Vector2(16 + i * 4, 46), Look.shade(Look.c.feed_b, -0.35))

static func _sec(p: Pen, z: Vector2) -> void:
	board(p, Rect2(Vector2.ZERO, z), 59)
	chip(p, Rect2(4.6, 4.4, 10.8, 10.4), "Keys")
	for i in 5: cap(p, Vector2(4 + i * 3, 2), Look.shade(Look.c.feed_b, -0.35))
	p.rect(&"plastic", Rect2(1.6, 18, 16.8, 6.4), Look.c.chip, 0.4, 0.6)
	for y in 2: for x in 7:
		if y == 1 and x == 2: continue # one pin is missing, and its hole is closed: it fits one way only
		p.rect(&"steel", Rect2(2.5 + x * 2.25, 18.8 + y * 2.8, 1.3, 1.7), Look.c.brass, 0.2)

# ---------- blocks of ports ----------

## The face of a block, as you see it at the rear of a machine.
static func block(p: Pen, s: Dictionary) -> void:
	var r := Rect2(Vector2(0, 2), Vector2(40, 36))
	if not s.ports:
		p.rect(&"steel", r, Look.c.metal, 1.5, 0.8, 4)
		p.vents(Rect2(10, 10, 20, 20), 5)
		for at: Vector2 in [Vector2(4.4, 20), Vector2(35.6, 20)]: MachineArt.screw(p, at, Look.c.metal)
		return
	p.rect(&"plastic", r, Look.shade(Look.c.dark_face, -0.25), 1.5, 0.8, 4)
	for q: Array in s.ports: MachineArt.socket(p, { type = q[0], flip = q[0] == "rj45" and q[2] < 12 }, Vector2(q[1], q[2]))
	if s.ports[0].size() > 4 and s.ports[0][4] >= 1: p.text("%d Gb/s" % s.ports[0][4], Vector2(20, 5.6 if s.ports[0][2] >= 12 else 22), 2.8 if s.ports[0][2] >= 12 else 0.0, Look.ink_on(Look.c.dark_face), 0, 550)
