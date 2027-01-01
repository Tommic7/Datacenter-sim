class_name PlugArt extends RefCounted
## Ports and plugs in millimetres, real ones and the player's own, from nothing but their description:
## outline and contacts come from PlugsPart, everything else is read from the dictionary itself.
##   front(p, def, at, full, colour)            a port as you see it on a machine, its middle at `at`
##   cut_port(p, def, inn, lit)                 cut open from the side. The face of the machine is x = 0, its inside is left of it
##   cut_plug(p, def, turned, colour, inn, held)  the plug: its tip at x = 0, the cable leaves to the right at x = TAIL.
##                                              `held` runs from 0, open, to 1, locked, for a ring, lever or key
##   cable(p, line, d, colour, more)            a cable along a line; `more` says how its sleeve is made
##   cut_cable(p, cable, box, colour)           a cable cut straight through
## `inn` runs from 0, just touching, to 1, home. A plug that is home has its tip at x = -DEPTH.

const DEPTH := 16.0
const TAIL := 34.0
const WALL := 1.3
## The colours of the wires, in the order a real network cable has them.
const WIRES := ["feed_b", "good_ink", "latch_compute", "accent", "feed_a", "warn", "latch_storage", "live"]

static func metal(def: Dictionary) -> Color: return { "silver": Look.c.solder, "copper": Look.c.feed_b.lerp(Look.c.brass, 0.35) }.get(def.get("metal", "gold"), Look.c.brass)
static func _shell(def: Dictionary) -> Color: return Color.from_string(str(def.get("shell", "")), Look.c.jack)
static func _inside(def: Dictionary) -> Color: return Color.from_string(str(def.get("inside", "")), Look.c.chip)
static func _has(def: Dictionary, what: String) -> bool: return what in def.get("features", [])
static func wire(i: int) -> Color: return Color("#8a5a3a") if i % WIRES.size() == 3 else Look.c.get(WIRES[i % WIRES.size()], Look.c.accent)
## How thick the cable behind this plug is, in mm.
static func cable_d(def: Dictionary) -> float:
	var room := 0.0
	for q: Dictionary in def.get("pins", []): room += { "power": 5.0, "water": 14.0, "radio": 5.0 }.get(q.job, 1.1)
	return clampf(1.8 + sqrt(room) * 1.15, 3.0, 11.0)

## One wire in the middle of a round metal shell is an aerial or television cable, whatever it carries.
static func _contacts(def: Dictionary) -> Array:
	var out := PlugsPart.contacts_at(def)
	if out.size() == 1 and out[0].job == "data" and def.get("round", 0.0) >= 1 and def.w > 5: out[0].job = "radio"
	return out
static func _jack(def: Dictionary) -> bool: return def.get("pins", []).size() == 1 and def.get("round", 0.0) >= 1 and def.w <= 5
## Which side the clip is on: opposite the contacts.
static func _clip_side(def: Dictionary) -> float:
	var y := 0.0
	for q: Dictionary in PlugsPart.contacts_at(def): y += q.at.y
	return 1.0 if y / maxf(def.pins.size(), 1) < -def.h * 0.1 else -1.0

static func _fill(p: Pen, pts: PackedVector2Array, colour: Color, raise := 0.0, shadow := 0.0) -> void:
	if shadow > 0 and p.shading and Look.k.shadow > 0:
		for i in 4: p.shape(_moved(_grown(pts, shadow * (0.6 - i * 0.13)), Vector2(0, shadow * 0.35)), Color(Look.c.shadow, 0.07))
	if raise != 0 and Look.k.shade > 0 and p.shading: # light from above: brighter at the top edge, darker below
		var top := INF
		var low := -INF
		for q in pts: top = minf(top, q.y); low = maxf(low, q.y)
		var cols := PackedColorArray()
		for q in pts: cols.append(Look.shade(colour, lerpf(0.14, -0.14, (q.y - top) / maxf(low - top, 0.01)) * raise * Look.k.shade))
		p.blend(pts, cols)
	else: p.shape(pts, colour)
	if Look.k.outline > 0 and raise != 0:
		var edge := pts.duplicate()
		edge.append(pts[0])
		p.path(edge, Look.c.outline, maxf(Look.k.outline * 0.4, p.px))
static func _grown(pts: PackedVector2Array, by: float) -> PackedVector2Array:
	var all := Geometry2D.offset_polygon(pts, by, Geometry2D.JOIN_ROUND)
	return all[0] if all else pts
static func _moved(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array: return Transform2D(0, by) * pts

# ---------- from the front ----------

static func front(p: Pen, def: Dictionary, at: Vector2, full := false, colour := Look.c.accent as Color) -> void:
	var hole := PlugsPart.outline(def)
	var shell := _shell(def)
	p.push(at)
	_lock_front(p, def, full)
	if _has(def, "light"):
		if full and Look.k.glow > 0 and p.shading: p.light(Vector2.ZERO, maxf(def.w, def.h) * 1.1, Color(Look.c.live, 0.8))
		_fill(p, _grown(hole, 2.4), Look.c.live if full else Look.shade(Look.c.live, -0.6))
	_fill(p, _grown(hole, 1.5), shell, 1, 0.8)
	_fill(p, _grown(hole, 0.35), Look.shade(shell, -0.45))
	_fill(p, hole, _inside(def), -1)
	if _has(def, "shield"): # springs all round that touch the plug first
		for i in 10:
			var q := hole[int(i * hole.size() / 10.0)]
			p.line(q, q * 0.88, metal(def), 0.6)
	if full:
		var plug := _grown(hole, -0.25)
		_fill(p, plug, colour, 1)
		_fill(p, _grown(plug, -minf(def.w, def.h) * 0.12), Look.shade(colour, -0.12), 1)
		var r := minf(cable_d(def) / 2, minf(def.w, def.h) * 0.42)
		p.circle(Vector2(0, r * 0.12), r * 1.12, Color(Look.c.shadow, 0.35))
		p.circle(Vector2.ZERO, r, Look.shade(colour, 0.06))
		p.circle(Vector2(-r * 0.18, -r * 0.22), r * 0.6, Look.shade(colour, 0.16))
	else: for q: Dictionary in _contacts(def): _contact_front(p, def, q)
	p.pop()

static func _contact_front(p: Pen, def: Dictionary, q: Dictionary) -> void:
	var t: float = maxf(def.get("thick", 0.6), 0.2)
	var at: Vector2 = q.at
	var m := metal(def)
	match q.job:
		"glass":
			p.circle(at, t * 1.25, Look.shade(Look.c.clear, -0.2))
			p.circle(at, t, Look.c.clear)
			p.circle(at, t * 0.26, Look.c.fibre)
			p.circle(at, t * 0.09, Look.c.warn)
		"water":
			p.circle(at, t * 1.9, Look.shade(Look.c.solder, -0.15))
			p.circle(at, t * 1.6, Look.c.rubber) # the seal
			p.circle(at, t * 1.25, Look.c.solder)
			p.circle(at, t * 0.95, Look.shade(Look.c.feed_a, -0.35))
		"radio":
			p.circle(at, t * 3.1, m)
			p.circle(at, t * 2.7, Look.c.clear)
			p.circle(at, t * 0.8, m)
			p.circle(at, t * 0.35, Look.shade(m, -0.5))
		"power":
			p.circle(at, t * 0.95, Look.shade(_inside(def), -0.5))
			p.circle(at, t * 0.75, m)
			p.circle(at, t * 0.42, Look.shade(m, -0.55))
		_:
			var z := Vector2(t, t * 2.2) if q.job == "data" else Vector2(t * 1.7, t * 0.9)
			z = z.min(Vector2(def.w, def.h) * 0.3)
			p.rect(&"steel", Rect2(at - z / 2, z), m, t * 0.2)
			if p.shading and Look.k.shade > 0: p.rect(&"steel", Rect2(at - z / 2 + z * Vector2(0.2, 0.08), z * Vector2(0.25, 0.7)), Look.shade(m, 0.4), t * 0.1)

static func _lock_front(p: Pen, def: Dictionary, full: bool) -> void:
	var w: float = def.w / 2 + 1.5
	var h: float = def.h / 2 + 1.5
	var shell := _shell(def)
	match def.get("lock", "friction"):
		"clip": if def.points.size() < 8: p.rect(&"plastic", Rect2(-def.w * 0.17, _clip_side(def) * (h + 0.1) - 1.2, def.w * 0.34, 2.4), shell, 0.5, 0.8) # else the notch is in the shape
		"magnet": for x: float in [-1, 1]:
			p.rect(&"steel", Rect2(x * (w + 1.7) - 1.9, -h * 0.55, 3.8, h * 1.1), shell, 1.2, 0.8, 0.8)
			p.rect(&"steel", Rect2(x * (w + 1.9) - 1.0, -h * 0.4, 2, h * 0.8), Look.c.mirror, 0.6, 0.8)
		"screw": for x: float in [-1, 1]:
			var at := Vector2(x * (w + 2.6), 0)
			var nut := PackedVector2Array()
			for i in 6: nut.append(at + Vector2.from_angle(i * TAU / 6) * 2.5)
			_fill(p, nut, Look.c.solder, 1, 0.6)
			p.circle(at, 1.35, Look.shade(Look.c.solder, -0.3) if not full else Look.c.solder)
			p.circle(at, 1.0, Look.c.hole if not full else Look.shade(Look.c.solder, 0.1))
			if full: p.line(at - Vector2(0.8, 0.5), at + Vector2(0.8, 0.5), Look.c.deep, 0.35)
		"twist": for i in 3:
			var a := i * TAU / 3 - PI / 2 + (0.5 if full else 0.0)
			p.circle(Vector2(cos(a) * (w + 0.4), sin(a) * (h + 0.4)), 1.3, Look.shade(shell, 0.1))
		"lever":
			p.line(Vector2(-w - 1, 0), Vector2(-w - 1, -h - 1.5) if full else Vector2(-w - 5, -h * 0.6), Look.c.solder, 1.1)
			p.line(Vector2(w + 1, 0), Vector2(w + 1, -h - 1.5) if full else Vector2(w + 5, -h * 0.6), Look.c.solder, 1.1)
			if full: p.line(Vector2(-w - 1, -h - 1.5), Vector2(w + 1, -h - 1.5), Look.c.latch_compute, 1.6)
			for x: float in [-1, 1]: p.circle(Vector2(x * (w + 1), 0), 1.1, Look.c.solder)
		"push": p.rect(&"plastic", Rect2(-def.w * 0.25, h - 0.6, def.w * 0.5, 2), Look.shade(shell, -0.2), 0.8, 0.8)
		"key":
			p.circle(Vector2(w + 3.4, 0), 2.6, Look.c.solder)
			p.circle(Vector2(w + 3.4, 0), 2.2, Look.shade(Look.c.solder, -0.15))
			p.push(Vector2(w + 3.4, 0), Vector2.ONE, PI / 2 if full else 0.0)
			p.circle(Vector2(0, -0.5), 0.75, Look.c.hole)
			p.rect(&"hole", Rect2(-0.35, -0.4, 0.7, 2), Look.c.hole)
			p.pop()

# ---------- cut open ----------

## A face where the saw went through: the material, a shade lighter, with fine slanted lines as in a technical drawing.
static func _cut(p: Pen, r: Rect2, colour: Color, radius := 0.0) -> void:
	p.rect(&"plastic", r, colour, radius)
	if p.px > 0.3: return
	var ink := Color(Look.ink_on(colour), 0.22)
	var x := r.position.x - r.size.y
	while x < r.end.x:
		var a := Vector2(maxf(x, r.position.x), r.end.y - (maxf(x, r.position.x) - x))
		var b := Vector2(minf(x + r.size.y, r.end.x), r.end.y - (minf(x + r.size.y, r.end.x) - x))
		if b.x > a.x: p.line(a, b, ink, 0.09)
		x += 1.1

## Contacts at about the same height lie behind each other, so from the side you see one: [{ y, job, first, i, n }], from top to bottom.
static func _rows(def: Dictionary) -> Array:
	var out := []
	var i := 0
	for q: Dictionary in _contacts(def):
		var same := out.filter(func(o: Dictionary) -> bool: return absf(o.y - q.at.y) < 0.45 and o.job == q.job)
		if same: same[0].n += 1; same[0].first = same[0].first or q.first
		else: out.append({ y = q.at.y, job = q.job, first = q.first, i = i, n = 1 })
		i += 1
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.y < b.y)
	for k in out.size(): out[k].up = not (out.size() == 2 and k == 1) # two rows face each other, with a tongue between them
	return out
## The width of a contact seen from the side, never so wide that rows touch.
static func _t(def: Dictionary, rows: Array) -> float:
	var t: float = maxf(def.get("thick", 0.6), 0.25)
	for i in rows.size() - 1: if rows[i].job != "water": t = minf(t, maxf(0.2, (rows[i + 1].y - rows[i].y) * 0.42))
	return t

static func cut_port(p: Pen, def: Dictionary, inn := 0.0, lit := false) -> void:
	var h: float = def.h / 2
	var shell := _shell(def)
	var rows := _rows(def)
	var t := _t(def, rows)
	var m := metal(def)
	var back := -DEPTH - 1.6
	var floor_y := h + WALL + 3.0
	# the board it stands on, with the chip that listens to it
	p.rect(&"plastic", Rect2(back - 30, floor_y, 30 + DEPTH, 1.6), Look.c.board, 0.2, 0.6)
	for i in 3: p.rect(&"plastic", Rect2(back - 30, floor_y + 0.35 + i * 0.4, 30 + DEPTH, 0.1), Look.c.brass if i % 2 else Look.c.trace)
	PartArt.chip(p, Rect2(back - 27, floor_y - 2.4, 12, 1.9), "", false)
	for i in 6: p.path(PackedVector2Array([Vector2(back - 26.4 + i * 2.15, floor_y - 0.6), Vector2(back - 26.4 + i * 2.15, floor_y)]), Look.c.solder, 0.5)
	# every contact runs through the back wall and bends down to the board
	for i in rows.size():
		var o: Dictionary = rows[i]
		var x := back - 2.2 - i * maxf(1.5, t * 1.8)
		var colour: Color = { "glass": Look.c.fibre, "water": Look.c.feed_a }.get(o.job, m)
		var wide: float = { "water": t * 2.0, "glass": t * 0.4, "power": t }.get(o.job, minf(t, 0.7))
		var bend := minf(1.2, absf(floor_y - o.y) * 0.4)
		var pts := PackedVector2Array([Vector2(-DEPTH, o.y), Vector2(x + bend, o.y)])
		for k in 7: pts.append(Vector2(x + bend, o.y).bezier_interpolate(Vector2(x + bend * 0.4, o.y), Vector2(x, o.y + bend * 0.4), Vector2(x, o.y + bend), k / 6.0))
		pts.append(Vector2(x, floor_y + (2.4 if o.job in ["data", "picture", "radio", "power"] else 6.0)))
		p.path(pts, colour, wide)
		if o.job in ["data", "picture", "radio", "power"]: p.circle(Vector2(x, floor_y + 1.9), wide * 0.95, Look.c.solder) # the drop of solder
	# the housing, cut through
	p.rect(&"hole", Rect2(back, -h, -back, h * 2), Look.shade(_inside(def), -0.35))
	_cut(p, Rect2(back - WALL, -h - WALL, WALL, h * 2 + WALL * 2), shell)
	_cut(p, Rect2(back, -h - WALL, -back, WALL), shell)
	_cut(p, Rect2(back, h, -back, WALL), shell)
	# the front panel of the machine
	for y: float in [-h - WALL - 90, h + WALL]: _cut(p, Rect2(-1.6, y, 1.6, 90), Look.c.metal)
	for x: float in [back + 1.5, -4.0]: p.rect(&"steel", Rect2(x, h + WALL, 0.9, floor_y - h - WALL + 2.2), Look.shade(shell, -0.2), 0.2)
	if _has(def, "shield"):
		for s: float in [-1, 1]:
			var gap := 1.0 - 0.75 * inn
			p.path(PackedVector2Array([Vector2(-0.4, s * h), Vector2(-2.4, s * (h - gap)), Vector2(-4.4, s * (h - gap * 0.7)), Vector2(-5.6, s * h)]), Look.c.solder, 0.35)
	for o: Dictionary in rows:
		p.push(Vector2(0, o.y), Vector2(1, 1 if o.up else -1))
		_port_contact(p, def, o, t, m, inn, lit)
		p.pop()
	_lock_port(p, def, h, inn)
	if _has(def, "light"): for y: float in [-h - WALL - 0.8, h + WALL + 0.8]: # a clear ring that brings the light from the board to the front
		p.rect(&"glass", Rect2(-7, y - 0.5, 7.3, 1), Look.c.live if lit else Look.shade(Look.c.live, -0.6), 0.4)
		if lit: p.light(Vector2(0.4, y), 4, Look.c.live)

static func _port_contact(p: Pen, def: Dictionary, o: Dictionary, t: float, m: Color, inn: float, lit: bool) -> void:
	var y := 0.0
	var tip := -2.4 if o.first else -4.4 # where it meets the plug. The long one is there first
	match o.job:
		"glass":
			p.rect(&"plastic", Rect2(-DEPTH, y - t * 1.5, DEPTH - 4, t * 3), Look.shade(_inside(def), 0.12), 0.3, 0.5)
			p.rect(&"hole", Rect2(-DEPTH + 3, y - t, DEPTH - 7, t * 2), Look.c.hole)
			p.rect(&"glass", Rect2(-DEPTH, y - t * 0.95, 3.4, t * 1.9), Look.c.clear, 0.2, 0.7) # ceramic, polished at the end
			p.line(Vector2(-DEPTH - 2, y), Vector2(-DEPTH + 3.4, y), Look.c.fibre, t * 0.3)
			if lit or inn < 1: p.line(Vector2(-DEPTH + 3.4, y), Vector2(-DEPTH + (3.9 if lit else 4.6), y), Color(Look.c.warn, 0.9 if lit else 0.5), t * 0.22)
		"water":
			var r := t * 1.6
			p.rect(&"steel", Rect2(-DEPTH - 1, y - r - 0.6, DEPTH - 2, r * 2 + 1.2), Look.c.solder, 0.3, 0.7)
			p.rect(&"glass", Rect2(-DEPTH - 1, y - r, DEPTH - 2, r * 2), Color(Look.c.feed_a, 1).lerp(Look.c.deep, 0.0 if lit else 0.45))
			for x: float in [-4.6, -6.4]: for s: float in [-1, 1]: p.circle(Vector2(x, y + s * (r - 0.1)), 0.5, Look.c.rubber) # the seals
			var valve := -DEPTH + 3.6 - 2.2 * inn # the plug pushes the valve open
			_spring(p, Vector2(-DEPTH - 0.6, y), Vector2(valve - 0.8, y), r * 0.8, Look.c.solder, 0.22)
			p.rect(&"steel", Rect2(valve - 0.8, y - r, 0.9, r * 2), Look.shade(Look.c.solder, -0.2), 0.3, 0.6)
		"radio":
			var r := t * 2.0
			p.rect(&"plastic", Rect2(-DEPTH, y - r, DEPTH - 4, r * 2), Look.c.clear, 0.3, 0.5)
			for s: float in [-1, 1]: p.rect(&"steel", Rect2(-DEPTH, y + s * t * 0.75 - t * 0.2, DEPTH - 4, t * 0.4), m)
			p.rect(&"hole", Rect2(-DEPTH + 2, y - t * 0.55, DEPTH - 6, t * 1.1), Look.c.hole)
		"power": # two strong leaves that clamp the pin between them
			for s: float in [-1, 1]:
				var open := t * (0.42 + 0.12 * inn)
				p.path(PackedVector2Array([Vector2(-DEPTH, y + s * t * 0.75), Vector2(tip - 4, y + s * (open + 0.12)), Vector2(tip - 1.6, y + s * open), Vector2(tip, y + s * t * 0.95)]), m, maxf(0.35, t * 0.26))
			p.rect(&"steel", Rect2(-DEPTH - 0.4, y - t * 0.85, 1.2, t * 1.7), m, 0.2, 0.6)
		_: # a gold spring that the plug bends out of its way
			var push := t * (1.0 - 0.75 * inn)
			var a := Vector2(-DEPTH, y - t * 0.9)
			var pts := PackedVector2Array()
			for k in 13: pts.append(a.bezier_interpolate(Vector2(-DEPTH * 0.6, y - t * 1.5), Vector2(tip - 3.5, y - t * 1.1), Vector2(tip - 1.2, y - t * 0.8 + push * 0.9), k / 12.0))
			pts.append(Vector2(tip, y - t * 0.95))
			p.path(pts, Look.shade(m, -0.25), maxf(0.3, t * 0.55))
			p.path(pts, m, maxf(0.2, t * 0.36))
	if lit and not o.job in ["glass", "water"]: p.light(Vector2(-DEPTH * 0.6, y), 2.4 + t, Color(Look.c.live, 0.5))

static func _spring(p: Pen, a: Vector2, b: Vector2, r: float, colour: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 13: pts.append(a.lerp(b, i / 12.0) + Vector2(0, r * (0.0 if i in [0, 12] else 1.0 if i % 2 else -1.0)))
	p.path(pts, colour, w)

static func _lock_port(p: Pen, def: Dictionary, h: float, inn: float) -> void:
	var shell := _shell(def)
	var top := -h - WALL
	match def.get("lock", "friction"):
		"clip": # the rim that the clip snaps behind
			p.push(Vector2.ZERO, Vector2(1, -_clip_side(def)))
			p.rect(&"hole", Rect2(-7.6, top - 0.1, 6, WALL + 0.3), Look.shade(_inside(def), -0.35))
			_cut(p, Rect2(-1.6, top, 1.6, WALL + 0.7), Look.c.metal)
			p.pop()
		"magnet": for s: float in [-1, 1]:
			var r := Rect2(-6.5, s * (h + WALL + 1.9) - 1.7, 6.5, 3.4)
			_cut(p, r, Look.c.solder, 0.3)
			p.rect(&"steel", Rect2(-1.8, r.position.y, 1.8, 3.4), Look.c.warn, 0.3)
			if inn < 1: for i in 3: # its pull, stronger as the plug comes near
				var far := 1.6 + i * 1.5
				p.path(PackedVector2Array([Vector2(0.2, r.get_center().y - 1.1), Vector2(far, r.get_center().y - 0.5 - i * 0.4), Vector2(far, r.get_center().y + 0.5 + i * 0.4), Vector2(0.2, r.get_center().y + 1.1)]), Color(Look.c.accent, 0.2 + 0.5 * inn), 0.16)
		"screw": for s: float in [-1, 1]:
			for i in 6: p.line(Vector2(-7 + i * 1.1, s * (h + WALL)), Vector2(-6.4 + i * 1.1, s * (h + WALL + 0.7)), Look.shade(shell, -0.4), 0.3)
			for i in 5: p.line(Vector2(0.4 + i * 0.9, s * (h + WALL)), Vector2(0.9 + i * 0.9, s * (h + WALL + 0.6)), Look.c.solder, 0.35)
			p.rect(&"steel", Rect2(0, s * (h + WALL * 0.5) - WALL * 0.5, 4.8, WALL), Look.c.solder, 0.2, 0.6)
		"twist": for s: float in [-1, 1]: # a groove that ends in a corner
			p.rect(&"hole", Rect2(-6, s * (h + 0.35) - 0.55, 6, 1.1), Look.shade(_inside(def), -0.35))
			p.rect(&"hole", Rect2(-6, s * (h + 0.35) - 0.8, 1.8, 1.6), Look.shade(_inside(def), -0.5), 0.3)
		"lever":
			for s: float in [-1, 1]: p.circle(Vector2(1.4, s * (h + WALL + 1.2)), 0.9, Look.c.solder)
		"push": # a small spring at the back throws the plug out again
			_spring(p, Vector2(-DEPTH - 1.4, h - 0.7), Vector2(-DEPTH + 3.2 - 2.6 * inn, h - 0.7), 0.5, Look.c.solder, 0.22)
			p.rect(&"steel", Rect2(-DEPTH + 3.2 - 2.6 * inn, h - 1.4, 0.7, 1.4), Look.c.solder, 0.1, 0.5)
		"key":
			var out := inn >= 1
			_cut(p, Rect2(-7, top - 4.2, 7.6, 4), Look.c.brass, 0.4)
			p.rect(&"hole", Rect2(-5.4, top - 2.6, 6, 0.9), Look.c.hole)
			for i in 4: # the pins inside the lock
				p.rect(&"steel", Rect2(-5 + i * 1.3, top - 3.9, 0.6, 1.1 + 0.35 * (i % 2)), Look.c.solder, 0.1)
			p.rect(&"steel", Rect2(-4.4, top - 0.3, 1.8, WALL + (1.4 if out else 0.1)), Look.c.solder, 0.2, 0.6) # the bolt
		_: for s: float in [-1, 1]: p.circle(Vector2(-3, s * h), 0.45, shell) # a little bump is all that holds it

static func cut_plug(p: Pen, def: Dictionary, turned := false, colour := Look.c.accent as Color, inn := 0.0, held := -1.0) -> void:
	if held < 0: held = clampf(inn * 1.6 - 0.6, 0, 1)
	p.push(Vector2.ZERO, Vector2(1, -1 if turned else 1))
	var h: float = def.h / 2 - 0.3
	var rows := _rows(def)
	var t := _t(def, rows)
	var m := metal(def)
	var d := cable_d(def)
	var body: float = maxf(h + 1.6, d / 2 + 1.7)
	var home := DEPTH + 0.3
	_lock_plug(p, def, h, body, colour, inn, held, true)
	# the boot, ribbed so that the cable cannot kink, and the body with one side cut away
	var boot := PackedVector2Array([Vector2(24, -body * 0.86), Vector2(27, -d * 0.5 - 1.6), Vector2(TAIL, -d * 0.5 - 1), Vector2(TAIL, d * 0.5 + 1), Vector2(27, d * 0.5 + 1.6), Vector2(24, body * 0.86)])
	_fill(p, boot, Look.shade(colour, -0.12), 1, 1)
	for i in 4: p.line(Vector2(27.4 + i * 1.6, -d * 0.5 - 0.95 + i * 0.13), Vector2(27.4 + i * 1.6, d * 0.5 + 0.95 - i * 0.13), Look.shade(colour, -0.4), 0.45)
	p.rect(&"plastic", Rect2(home, -body, 25 - home, body * 2), colour, 1.4, 1, 1.4)
	p.rect(&"plastic", Rect2(home + 1.2, -body + 1.2, 25 - home - 2.2, body * 2 - 2.4), Look.shade(colour, -0.55), 0.7)
	# the part that goes in: a sleeve around the contacts
	var sleeve := Look.shade(_shell(def), 0.08) if _has(def, "shield") else Look.shade(_inside(def), 0.16)
	p.rect(&"hole", Rect2(0.2, -h, home + 0.4, h * 2), Look.shade(_inside(def), -0.1))
	for s: float in [-1, 1]: _cut(p, Rect2(0, s * (h - 0.4) - 0.4, home + 1.4, 0.8), sleeve, 0.3)
	# wires fan in from the cable, each to its own contact
	var total := rows.size()
	for i in total:
		var o: Dictionary = rows[i]
		var from := Vector2(home + 2.6, o.y)
		var to := Vector2(TAIL - 5, (i - (total - 1) / 2.0) * minf(d * 0.75 / maxi(total, 1), 1.6))
		var each := mini(o.n, 3) # those behind it peep out
		for b in range(each - 1, -1, -1):
			var pts := PackedVector2Array()
			var lift := Vector2(0, -b * minf(0.42, t * 0.7))
			for k in 11: pts.append(from.bezier_interpolate(from + Vector2(4, 0), to - Vector2(5, 0), to, k / 10.0) + lift * (1 - k / 10.0))
			_wire(p, pts, o.job, wire(o.i + b), t)
	if d * 0.8 > 1: p.rect(&"plastic", Rect2(TAIL - 8.6, -d * 0.45, 2.2, d * 0.9), Look.shade(colour, 0.2), 0.5, 0.8) # grips the sleeve, so a tug never reaches the wires
	if rows.size() == 2 and not rows[1].up and rows[0].job == "data": # one tongue carries both rows. In a module it is a real circuit board
		var module: bool = def.lock == "lever" and def.h > 7
		p.rect(&"plastic", Rect2(1.6, rows[0].y, DEPTH + (7.0 if module else 2.0), rows[1].y - rows[0].y), Look.c.board if module else Look.shade(_inside(def), 0.2), 0.2)
		if module:
			PartArt.chip(p, Rect2(DEPTH - 5.5, rows[0].y - 1.5, 5, 1.3), "", false)
			p.rect(&"steel", Rect2(DEPTH + 2.6, rows[0].y - 1.6, 3.4, 1.5), Look.c.brass, 0.2, 0.8) # the laser
			p.rect(&"steel", Rect2(DEPTH + 2.6, rows[1].y + 0.1, 3.4, 1.5), Look.c.mirror, 0.2, 0.8) # the eye that listens
	if _jack(def): _jack_pin(p, def)
	else: for o: Dictionary in rows:
		p.push(Vector2(0, o.y), Vector2(1, 1 if o.up else -1))
		_plug_contact(p, def, o, t, m, inn)
		p.pop()
	_lock_plug(p, def, h, body, colour, inn, held, false)
	p.pop()

static func _wire(p: Pen, pts: PackedVector2Array, job: String, colour: Color, t: float) -> void:
	match job:
		"water":
			p.path(pts, Look.c.rubber, t * 3.0)
			p.path(pts, Look.c.feed_a, t * 2.1)
		"glass":
			p.path(pts, Look.c.fibre, clampf(t * 0.7, 0.5, 0.9))
			p.path(pts, Look.c.clear, 0.22)
		"radio":
			p.path(pts, Look.c.solder, maxf(t * 2.2, 1.4))
			p.path(pts, Look.c.clear, maxf(t * 1.6, 1.0))
			p.path(pts, Look.c.feed_b, maxf(t * 0.5, 0.3))
		"power":
			p.path(pts, colour, maxf(t * 1.25, 1))
			p.path(pts, Look.shade(colour, 0.25), maxf(t * 0.35, 0.3))
		_:
			p.path(pts, colour, clampf(t * 1.5, 0.45, 1.0))
			p.path(pts, Look.shade(colour, 0.3), clampf(t * 0.5, 0.14, 0.3))

static func _plug_contact(p: Pen, def: Dictionary, o: Dictionary, t: float, m: Color, inn: float) -> void:
	var y := 0.0
	var tip := 0.7 if o.first else 2.6
	var to := DEPTH + 3.2
	match o.job:
		"glass": # a polished ceramic tip on a spring, so both ends always press together
			var back := 0.7 * inn
			_spring(p, Vector2(DEPTH - 1.6 + back, y), Vector2(to + 1, y), t * 0.8, Look.c.solder, 0.2)
			p.rect(&"glass", Rect2(-1.4 + back, y - t * 0.9, DEPTH, t * 1.8), Look.c.clear, t * 0.35, 0.8)
			p.line(Vector2(-1.4 + back, y), Vector2(to, y), Look.c.fibre, t * 0.28)
			p.rect(&"steel", Rect2(DEPTH - 3 + back, y - t * 1.25, 1.6, t * 2.5), Look.c.solder, 0.2, 0.7)
		"water":
			var r := t * 1.35
			p.rect(&"steel", Rect2(0.4, y - r - 0.35, to, r * 2 + 0.7), Look.c.solder, 0.4, 0.8)
			p.rect(&"glass", Rect2(1.4, y - r + 0.25, to, r * 2 - 0.5), Look.c.feed_a if inn >= 1 else Look.shade(Look.c.feed_a, -0.35))
			for x: float in [2.6, 4.6]: for s: float in [-1, 1]: p.circle(Vector2(x, y + s * (r + 0.2)), 0.42, Look.c.rubber)
		"radio":
			p.rect(&"plastic", Rect2(4.5, y - t * 1.8, to - 4.5, t * 3.6), Look.c.clear, 0.3, 0.6)
			p.shape(PackedVector2Array([Vector2(0.4, y), Vector2(1.4, y - t * 0.5), Vector2(to + 1, y - t * 0.5), Vector2(to + 1, y + t * 0.5), Vector2(1.4, y + t * 0.5)]), m)
		"power":
			p.rect(&"steel", Rect2(tip, y - t * 0.5, to - tip, t), m, t * 0.45, 0.9)
			p.rect(&"steel", Rect2(to - 1.5, y - t * 0.75, 3, t * 1.5), m, 0.3, 0.8) # crimped onto the wire
		_:
			p.rect(&"plastic", Rect2(tip, y - t * 0.1, to - tip, t * 0.9), Look.shade(_inside(def), 0.2), 0.1)
			p.rect(&"steel", Rect2(tip, y - t * 0.45, to - tip - 1, t * 0.6), m, t * 0.25, 0.8)
			for x: float in [to - 2.4, to - 1.4]: p.shape(PackedVector2Array([Vector2(x, y), Vector2(x + 0.35, y + t), Vector2(x + 0.7, y)]), m) # teeth that bite into the wire

## Tip, ring and sleeve behind each other on one pin, with black rings between them.
static func _jack_pin(p: Pen, def: Dictionary) -> void:
	var r: float = def.w / 2 - 0.15
	var m := metal(def)
	p.rect(&"steel", Rect2(3, -r, DEPTH + 1, r * 2), m, 0.1, 1)
	_fill(p, PackedVector2Array([Vector2(0, -r * 0.25), Vector2(1.4, -r), Vector2(2.8, -r * 0.62), Vector2(3.6, -r), Vector2(3.6, r), Vector2(2.8, r * 0.62), Vector2(1.4, r), Vector2(0, r * 0.25)]), m, 1)
	for x: float in [3.6, 6.6]: p.rect(&"plastic", Rect2(x, -r, 0.6, r * 2), Look.c.rubber)

static func _lock_plug(p: Pen, def: Dictionary, h: float, body: float, colour: Color, inn: float, held: float, behind: bool) -> void:
	var clear := Look.shade(colour, 0.22)
	match def.get("lock", "friction"):
		"clip":
			if behind: return
			p.push(Vector2.ZERO, Vector2(1, -_clip_side(def)))
			var down := sin(clampf(inn, 0, 1) * PI) * 0.8 if inn < 1 else 0.0 # pressed down by the rim, then free
			var root := Vector2(1.4, -h)
			var a := Vector2(DEPTH + 7, -body - 2.4 + down * 1.6)
			var hook := root.lerp(a, 0.6)
			p.path(PackedVector2Array([root, hook, a]), Look.shade(clear, -0.25), 1.3)
			p.path(PackedVector2Array([root, hook, a]), clear, 0.95)
			p.shape(PackedVector2Array([hook + Vector2(-3.2, 0.2), hook + Vector2(1.1, -1.4), hook + Vector2(1.1, 0.3)]), clear) # what catches behind the rim
			p.pop()
		"magnet":
			if behind: return
			for s: float in [-1, 1]:
				var y: float = s * (h + 0.3 + WALL + 1.9)
				p.rect(&"plastic", Rect2(DEPTH + 0.4, y - 2.4, 7.5, 4.8), colour, 1, 0.9)
				_cut(p, Rect2(DEPTH + 0.4, y - 1.7, 5.4, 3.4), Look.c.solder, 0.3)
				p.rect(&"steel", Rect2(DEPTH + 0.4, y - 1.7, 1.8, 3.4), Look.c.accent, 0.3)
		"screw":
			if behind: return
			for s: float in [-1, 1]:
				var y: float = s * (h + 0.3 + WALL + 0.9)
				p.rect(&"steel", Rect2(DEPTH - 0.2, y - 0.9 if s < 0 else y - 0.7, 8, 1.6), Look.c.solder, 0.4, 0.9)
				for i in 8: p.line(Vector2(DEPTH + 0.4 + fposmod(i + held * 3, 8), y - 0.6), Vector2(DEPTH + 0.4 + fposmod(i + held * 3, 8), y + 0.6), Look.shade(Look.c.solder, -0.35), 0.25)
		"twist": if not behind: for s: float in [-1, 1]:
			p.rect(&"steel", Rect2(DEPTH - 5.6, s * (h + 0.2 - 0.5 * held) - 0.5, 1.4 - 0.6 * held, 1), Look.c.solder, 0.4, 0.8)
			p.rect(&"plastic", Rect2(DEPTH + 1.4, s * (body + 0.5) - 0.7, 9, 1.4), clear, 0.7, 0.9)
		"lever": if not behind:
			var pivot := Vector2(DEPTH + 2.4, 0)
			var end := pivot + Vector2.from_angle(lerpf(-0.55, -2.02, held)) * (body + 5.5)
			p.line(pivot, end, Look.shade(Look.c.solder, -0.25), 1.5)
			p.line(pivot, end, Look.c.solder, 1.0)
			p.circle(pivot, 1.4, Look.c.solder)
			p.circle(pivot, 0.6, Look.shade(Look.c.solder, -0.4))
			p.circle(end, 1.3, Look.c.latch_compute)
		"push": if not behind:
			p.path(PackedVector2Array([Vector2(5, h - 1.5), Vector2(7, h - 2.4), Vector2(8.4, h - 1.5), Vector2(7, h - 1.2), Vector2(5, h - 1.5)]), Look.shade(_inside(def), -0.5), 0.35) # the track that lets go at the second push
			p.rect(&"plastic", Rect2(DEPTH + 3, -body - 0.4, 6, 1.2), clear, 0.6, 0.7)
		"key": if not behind:
			p.rect(&"hole", Rect2(DEPTH - 4.6, -h - 0.1, 2.2, 1.7), Look.c.deep, 0.2) # where the bolt drops in
			p.circle(Vector2(DEPTH + 5.2, 0), 2.3, Look.c.solder)
			p.push(Vector2(DEPTH + 5.2, 0), Vector2.ONE, held * PI / 2)
			p.circle(Vector2(0, -0.4), 0.7, Look.c.hole)
			p.rect(&"hole", Rect2(-0.3, -0.4, 0.6, 1.8), Look.c.hole)
			p.pop()
		_: if not behind: for s: float in [-1, 1]: p.circle(Vector2(DEPTH - 3, s * h), 0.5, Look.shade(_inside(def), -0.4))

# ---------- a cable cut through ----------

## cable: { wires, fibres, cores (thick copper for power, `core` mm), hoses, twist 0 to 1, wire in mm, shields 0 to 3, strength, filling "air", "gel" or "foam",
## sleeve "smooth", "braided" or "metal", clear, flat, paint, stripe }. All of it may be missing.
static func cut_cable(p: Pen, cable: Dictionary, box: Rect2, colour := Look.c.accent as Color) -> void:
	colour = Color.from_string(str(cable.get("paint", "")), colour)
	var sleeve: String = cable.get("sleeve", "smooth")
	var shields: int = cable.get("shields", 0)
	var flat: bool = cable.get("flat", false)
	var things := _things(cable)
	var half := _pack(things, flat) + Vector2.ONE * (_skin(cable) + 0.5)
	var k := minf(box.size.x / half.x, box.size.y / half.y) / 2
	p.push(box.get_center(), Vector2(k, k))
	var was := p.px
	p.px = was / k
	var ring := func(by: float, c: Color, raise: float, shadow: float) -> void: # a disc, or a band when the cable is flat
		var z := half - Vector2.ONE * by
		p.rect(&"plastic", Rect2(-z, z * 2), c, minf(z.x, z.y) / Look.k.corner if raise != 0 and Look.k.corner > 0 else minf(z.x, z.y), raise, shadow)
	ring.call(0.0, Look.c.solder if sleeve == "metal" else colour.lerp(Look.c.clear, 0.6) if cable.get("clear", false) else colour, 0.6, 0.5)
	if sleeve == "braided": ring.call(0.22, Look.shade(colour, 0.25), 0.0, 0.0)
	if sleeve != "smooth": ring.call(0.3, colour, 0.0, 0.0)
	ring.call(0.5, Look.shade(colour, -0.5), 0.0, 0.0)
	var by := 0.55
	for s in shields:
		ring.call(by, Look.c.solder if s % 2 == 0 else Look.c.feed_b.lerp(Look.c.brass, 0.4), 0.0, 0.0)
		if s % 2: # a braid shows as a row of cut ends
			var n := int((half.x + half.y) * 7)
			for q in n:
				var a := q * TAU / n
				if not flat: p.circle(Vector2.from_angle(a) * (half.x - by - 0.15), 0.1, Look.shade(Look.c.solder, 0.2))
		by += 0.3
		ring.call(by, Look.shade(Look.c.rubber, 0.1), 0.0, 0.0)
		by += 0.05
	ring.call(by, { "foam": Look.shade(Look.c.clear, -0.1), "gel": Look.c.brass.lerp(Look.c.clear, 0.55) }.get(cable.get("filling", "air"), Look.shade(Look.c.rubber, -0.2)), 0.0, 0.0)
	if cable.get("strength", false): # fine yellow threads between everything
		for q in 260:
			var at := Vector2.from_angle(q * 2.4) * sqrt(MachineArt.dice(q + 0.5)) * (half - Vector2.ONE * (by + 0.15))
			p.circle(at, 0.09, Look.shade(Look.c.brass, 0.25))
	for o: Dictionary in things: _strand(p, o, o.get("mm", 0.5))
	p.px = was
	p.pop()

static func _things(cable: Dictionary) -> Array:
	var core: float = cable.get("wire", 0.5)
	var thick: float = cable.get("core", 1.2)
	var out := []
	for n: int in cable.get("hoses", 0): out.append({ sort = "hose", r = 3.2, i = n, pair = false })
	for n: int in cable.get("cores", 0): out.append({ sort = "wire", r = thick * 0.97, i = n, pair = false, mm = thick })
	for n: int in cable.get("wires", 8): out.append({ sort = "wire", r = core * 0.97, i = n, pair = cable.get("twist", 0.5) > 0 and not cable.get("flat", false), mm = core }) # twisted ones lie two by two
	for n: int in cable.get("fibres", 0): out.append({ sort = "fibre", r = 0.45, i = n, pair = false })
	return out
static func _skin(cable: Dictionary) -> float: return 0.55 + 0.35 * cable.get("shields", 0)
## Half the size of the cut in mm, and how thick everything around the wires is: { half, skin }.
static func cut_size(cable: Dictionary) -> Dictionary:
	var skin := _skin(cable)
	return { half = _pack(_things(cable), cable.get("flat", false)) + Vector2.ONE * (skin + 0.5), skin = skin }

static func _strand(p: Pen, o: Dictionary, core: float) -> void:
	match o.sort:
		"hose":
			p.circle(o.at, o.r, Look.c.rubber)
			p.circle(o.at, o.r * 0.78, Look.shade(Look.c.feed_a, -0.1))
			p.circle(o.at - Vector2(o.r, o.r) * 0.22, o.r * 0.3, Look.shade(Look.c.feed_a, 0.35))
		"fibre":
			p.circle(o.at, 0.45, wire(o.i))
			p.circle(o.at, 0.25, Look.c.clear)
			p.circle(o.at, 0.09, Look.c.fibre)
		_:
			var second: bool = o.pair and o.i % 2 == 1 # one of each pair is white with a stripe
			var c := wire(o.i / 2 if o.pair else o.i)
			p.circle(o.at, core * 0.93, Look.c.clear if second else c)
			if second: p.arc(o.at, core * 0.76, 0.3, 2.0, c, core * 0.3)
			p.circle(o.at, core * 0.52, Look.shade(Look.c.feed_b, -0.1))
			p.circle(o.at - Vector2.ONE * core * 0.14, core * 0.2, Look.shade(Look.c.feed_b, 0.4))

## Lay round things close together: in a row when flat, otherwise pushed towards the middle. Returns half the size of the whole.
static func _pack(things: Array, flat: bool) -> Vector2:
	if flat:
		var x := 0.0
		var r := 0.3
		for o: Dictionary in things: o.at = Vector2(x + o.r, 0); x += o.r * 2 + 0.12; r = maxf(r, o.r)
		for o: Dictionary in things: o.at.x -= x / 2
		return Vector2(maxf(x / 2, r), r + 0.1)
	var most := 0.3
	if things.all(func(o: Dictionary) -> bool: return o.r == things[0].r): # all the same: a honeycomb, walked from the middle outwards
		var spots := [Vector2i.ZERO]
		var ring := 1
		while spots.size() < things.size():
			var at := Vector2i(ring, 0)
			for way: Vector2i in [Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(0, 1)]:
				for n in ring: at += way; spots.append(at)
			ring += 1
		for i in things.size(): things[i].at = Vector2(spots[i].x + spots[i].y * 0.5, spots[i].y * 0.866) * (things[i].r * 2 + 0.04)
	else: for i in things.size():
		var o: Dictionary = things[i]
		var best := Vector2.INF
		for ring in 60: # the nearest free place, looking outwards
			var d := ring * 0.22
			for s in maxi(1, ring * 5):
				var at := Vector2.from_angle(s * TAU / maxi(1, ring * 5) + ring * 0.4) * d
				if range(i).all(func(j: int) -> bool: return things[j].at.distance_to(at) >= things[j].r + o.r + 0.04): best = at; break
			if best.is_finite(): break
		o.at = best if best.is_finite() else Vector2.ZERO
	var mid := Vector2.ZERO
	for o: Dictionary in things: mid += o.at * o.r * o.r
	var weight := 0.0
	for o: Dictionary in things: weight += o.r * o.r
	for o: Dictionary in things:
		o.at -= mid / maxf(weight, 0.01)
		most = maxf(most, o.at.length() + o.r)
	return Vector2(most, most)

# ---------- a cable along a line ----------

## `cut`: its ends are cut off straight. `coil` is up to coiled().
## A cable that rolls itself up, seen from the side: rings around a line, those at the back first.
static func coiled(p: Pen, line: PackedVector2Array, d: float, colour: Color, more := {}) -> void:
	var long := 0.0
	for i in line.size() - 1: long += line[i].distance_to(line[i + 1])
	var rings := maxi(3, int(long / (d * 1.18)))
	var at := func(t: float, side: float) -> Vector2:
		var x := clampf(t, 0, 1) * (line.size() - 1)
		var i := mini(int(x), line.size() - 2)
		return line[i].lerp(line[i + 1], x - i) + _side(line, i) * side * d * 1.25
	var plain := more.duplicate()
	for back in [true, false]: for i in rings:
		var pts := PackedVector2Array()
		for q in 9:
			var u := q / 8.0
			var way := -cos(u * PI) if back else cos(u * PI)
			pts.append(at.call((i + (0.5 if back else 0.0) + u * 0.5) / rings, way))
		cable(p, pts, d, Look.shade(colour, -0.35) if back else colour, plain.merged({ paint = "" }, true))

static func cable(p: Pen, line: PackedVector2Array, d: float, colour: Color, more := {}) -> void:
	if line.size() < 2: return
	colour = Color.from_string(str(more.get("paint", "")), colour)
	var sleeve: String = more.get("sleeve", "smooth")
	if more.get("clear", false): # you see its wires through the sleeve
		p.path(line, Color(colour, 0.35), d, not more.get("cut", false))
		var n := clampi(more.get("wires", 0) + more.get("fibres", 0), 2, 6)
		for i in n:
			var pts := PackedVector2Array()
			for k in line.size(): pts.append(line[k] + _side(line, k) * d * 0.3 * sin(k * 0.9 + i * TAU / n))
			p.path(pts, wire(i), d * 0.16)
	else: p.cable(line, d / Look.k.cable, Look.c.solder if sleeve == "metal" else colour, not more.get("cut", false))
	if p.px > d * 0.18: return
	var stripe := Color.from_string(str(more.get("stripe", "")), Look.shade(colour, 0.35))
	if sleeve != "smooth" or more.get("stripe"):
		var gone := 0.0
		var next: float = d * 0.55 if more.get("cut", false) else 0.0
		var step: float = d * (0.45 if sleeve == "braided" else 0.6 if sleeve == "metal" else 3.0)
		for k in line.size() - 1:
			var long := line[k].distance_to(line[k + 1])
			while next < gone + long:
				var at := line[k].lerp(line[k + 1], (next - gone) / long)
				var out := _side(line, k)
				var way := out.orthogonal()
				match sleeve:
					"braided": # threads that cross
						p.line(at - out * d * 0.42 - way * d * 0.2, at + out * d * 0.42 + way * d * 0.2, Color(stripe, 0.6), d * 0.07)
						p.line(at - out * d * 0.42 + way * d * 0.2, at + out * d * 0.42 - way * d * 0.2, Color(Look.shade(colour, -0.35), 0.6), d * 0.07)
					"metal": p.line(at - out * d * 0.46, at + out * d * 0.46, Look.shade(Look.c.solder, -0.45), d * 0.09)
					_: p.line(at - out * d * 0.3 - way * d * 0.5, at + out * d * 0.3 + way * d * 0.5, stripe, d * 0.24)
				next += step
			gone += long
static func _side(line: PackedVector2Array, k: int) -> Vector2:
	var way := line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]
	return Vector2.UP if way.is_zero_approx() else way.normalized().orthogonal()
