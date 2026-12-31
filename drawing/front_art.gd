class_name FrontArt extends RefCounted
## The front of a server as the player made it: a cover with holes that hangs on its left edge, handles, a latch and a small screen.
## What is chosen comes from rules/parts/front.gd. A cover that is open is a state of the picture, not of the game.
##   FrontArt.toggle("d3")     open or close its cover, as a hand on the latch does
##   FrontArt.shut(d, front)   is there a cover in the way?

const U := Catalog.U
const W := Catalog.W
const WIDE := W - 36.0 ## a cover, between the two ears
const FAR := 1.68 ## radians it swings, a little past square
const CAP := 72.0 ## the closed left end of a flat cover, for the name and the screen

static var _open: Dictionary = {} # machine -> Spring, 0 closed to 1 open. Closed ones are not in it
static var _stamp := {} # machine -> the last moment it moved
static var _holes: Dictionary = {} # pattern and size -> [points, triangles, shares]

# ---------- open and closed ----------

static func has_cover(front: Dictionary) -> bool: return front.get("cover", "") != ""
static func shut(d: Dictionary, front: Dictionary) -> bool: return has_cover(front) and (not _open.has(d.get("id", "")) or _open[d.id].goal == 0.0)
static func moving(d: Dictionary) -> bool: return _open.has(d.get("id", ""))
static func toggle(id: String) -> void: set_open(id, not _open.has(id) or _open[id].goal == 0.0)
static func set_open(id: String, open: bool) -> void:
	if open == (_open.has(id) and _open[id].goal == 1.0): return
	var s: Spring = _open.get_or_add(id, Spring.new(0, 14))
	s.goal = 1.0 if open else 0.0
	App.felt.emit("click" if open else "thud", id, 0.5)
	if App.stage and App.stage.now: App.stage.now.redraw()
	App.selected_changed.emit()

## How far this cover stands open now. Its spring moves on when somebody draws it.
static func _angle(d: Dictionary) -> float:
	var id: String = d.get("id", "")
	if not _open.has(id): return 0.0
	var now := Time.get_ticks_usec() / 1e6
	var s: Spring = _open[id]
	if now != _stamp.get(id, 0.0): s.step(clampf(now - _stamp.get(id, now - 0.016), 0, 0.05))
	_stamp[id] = now
	if s.goal == 0.0 and s.x == 0.0 and s.v == 0.0: # it is back in its place, so it belongs to what stands still again
		_open.erase(id)
		if App.stage and App.stage.now: App.stage.now.redraw.call_deferred()
	return s.x

# ---------- where things are, in mm from the corner of the machine ----------

static func cover_box(u: int) -> Rect2: return Rect2(18, 1.6, WIDE, u * U - 3.2)
## Where the holes go. The name, the screen and the latch have the rest.
static func field(u: int) -> Rect2: return Rect2(18 + CAP + 4, 5.4, 346, U - 10.8) if u == 1 else Rect2(25, 6.5, 366, u * U - 13)
static func latch_at(u: int) -> Vector2: return Vector2(W - 30, U / 2) if u == 1 else Vector2(W - 52.5, maxf(u * U / 2, 53))
static func tape_at(u: int) -> Rect2: return Rect2(22, 7, 66, 14) if u == 1 else Rect2(399, u * U - 22, 62, 14)
static func screen_at(u: int) -> Rect2: return Rect2(22.5, 24, 65, 15) if u == 1 else Rect2(400, 9, 60, 26)
## One square of the player's own holes.
static func square(u: int, i: int) -> Rect2:
	var f := field(u)
	var z := f.size / Vector2(FrontPart.ACROSS, FrontPart.DOWN * u)
	return Rect2(f.position + z * Vector2(i % FrontPart.ACROSS, i / FrontPart.ACROSS), z)

# ---------- drawing ----------

static func paint_of(front: Dictionary, face: Color) -> Color: return Color.from_string(front.get("paint", ""), Look.shade(face, -0.05)) if front.get("paint") else Look.shade(face, -0.05 if Look.bright(face) else 0.06)
static func trim_of(front: Dictionary, k: Dictionary) -> Color: return Color.from_string(front.get("trim", ""), Look.c.accent) if front.get("trim") else Look.c.get("latch_" + str(k.get("latch", "")), Look.c.latch_compute)

## Draw the cover as far open as it is. `still` is true in the layer that is only drawn now and then: a cover that moves is not in it.
static func cover(p: Pen, d: Dictionary, k: Dictionary, front: Dictionary, face: Color, still: bool) -> void:
	if not has_cover(front) or still == moving(d): return
	var a := _angle(d) * FAR
	var box := cover_box(k.u)
	if a < 0.004: _plate(p, d, k, front, face, 0.0); return
	var x := cos(a)
	p.rect(&"hole", Rect2(box.position, Vector2(box.size.x * maxf(x, 0.0), box.size.y)).grow_individual(0, 0, 26 * sin(a) * maxf(x, 0), 0), Color(Look.c.shadow, 0.16 * sin(a))) # its shadow runs ahead of it
	p.push(box.position, Vector2(x if absf(x) > 0.012 else 0.012, 1))
	p.push(-box.position)
	_plate(p, d, k, front, face, a)
	p.pop()
	p.pop()
	if a > 0.6: # its edge comes into view, with the two hinges
		p.rect(&"enamel", Rect2(box.position.x - 2.2 + minf(0, box.size.x * x), box.position.y, 3.4, box.size.y), Look.shade(paint_of(front, face), -0.22), 1, 0.6)
		for y: float in [7.0, box.size.y - 13]: p.rect(&"steel", Rect2(box.position.x - 3.5, box.position.y + y, 5.4, 7), Look.c.metal, 1.6, 0.8)

static func _plate(p: Pen, d: Dictionary, k: Dictionary, front: Dictionary, face: Color, a: float) -> void:
	var colour := paint_of(front, face)
	var back := a > PI / 2
	var lit := Look.shade(colour, -0.34 * sin(minf(a, PI / 2)) if not back else -0.3)
	var box := cover_box(k.u)
	p.rect(&"enamel", box, lit, 3.2, 1, 3)
	var f := field(k.u)
	p.rect(&"enamel", f.grow(2.2), Look.shade(lit, -0.05 if Look.bright(lit) else 0.05), 2.4, -0.35)
	_punch(p, f, k.u, front, lit)
	if back: return
	latch(p, latch_at(k.u), front.get("latch", ""), trim_of(front, k), clampf(a * 6, 0, 1))
	MachineArt.tape(p, d, tape_at(k.u))
	if a > 0 and d.get("parts", {}).has("screen1"): screen(p, screen_at(k.u), App.game.front.says(d), front, App.view == "bench" or App.game.power.running(d))
	if k.u > 1: p.rect(&"enamel", Rect2(396, 7, 0.8, box.size.y - 11), Look.shade(lit, -0.14))

## All holes are one mesh with soft edges, made once for each pattern: hundreds of holes cost as much as one box.
static func _punch(p: Pen, f: Rect2, u: int, front: Dictionary, on: Color) -> void:
	var pattern: String = front.cover
	var pitch: float = { slots = 8.6, mesh = 5.4, honey = 9.4, waves = 11.0, own = 8.3 }[pattern]
	if pitch / p.px < 3.6: # too far away for holes: the tone they give together
		p.rect(&"hole", f, on.lerp(Look.c.deep, FrontPart.open_share(front) * 0.95), 2)
		return
	var soft := pow(1.35, roundf(log(p.px) / log(1.35))) # the width of the soft edge, in a few steps so the mesh is kept
	var key := hash([pattern, u, front.get("holes", "") if pattern == "own" else "", soft])
	if not _holes.has(key):
		if _holes.size() > 60: _holes.clear()
		_holes[key] = _mesh(pattern, u, front.get("holes", ""), Rect2(Vector2.ZERO, f.size), soft)
	var m: Array = _holes[key]
	if not m[1]: return
	p.push(f.position)
	if p.shading and Look.k.shade > 0 and p.px < 0.6: # the lower rim of every hole catches light
		p.push(Vector2(0, 0.45))
		_fill(p, m, Color(1, 1, 1, 0.42 * Look.k.shade))
		p.pop()
	_fill(p, m, Look.c.deep)
	p.pop()

static func _fill(p: Pen, m: Array, colour: Color) -> void:
	var cols := PackedColorArray()
	cols.resize(m[0].size())
	cols.fill(colour)
	var none := Color(colour, 0)
	for i: int in m[2]: cols[i] = none
	RenderingServer.canvas_item_add_triangle_array(p.to.get_canvas_item(), m[1], m[0], cols)

static func _mesh(pattern: String, u: int, own: String, f: Rect2, soft: float) -> Array:
	var pts := PackedVector2Array()
	var tris := PackedInt32Array()
	var clear := PackedInt32Array()
	var add := func(ring: PackedVector2Array, mid: Vector2) -> void: # a hole: its shape a little smaller and full, and a little larger and clear
		var n := ring.size()
		var at := pts.size()
		for v in ring: pts.append(v - (v - mid).normalized() * soft * 0.5)
		for v in ring: clear.append(pts.size()); pts.append(v + (v - mid).normalized() * soft * 0.5)
		for i in range(1, n - 1): tris.append_array([at, at + i, at + i + 1])
		for i in n:
			var j := (i + 1) % n
			tris.append_array([at + i, at + j, at + n + i, at + j, at + n + j, at + n + i])
	var round := func(mid: Vector2, r: float, n: int, turn := 0.0) -> void:
		var ring := PackedVector2Array()
		for i in n: ring.append(mid + Vector2.from_angle(turn + i * TAU / n) * r)
		add.call(ring, mid)
	match pattern:
		"slots":
			var n := int(f.size.x / 8.6)
			var rows := u
			for y in rows: for i in n:
				var h := (f.size.y - (rows - 1) * 5.0) / rows
				var top := y * (h + 5.0) + 1
				var x := (i + 0.5) * f.size.x / n
				var ring := PackedVector2Array()
				for q in 9: ring.append(Vector2(x, top + 2.3) + Vector2.from_angle(PI + q * PI / 8) * 2.3)
				for q in 9: ring.append(Vector2(x, top + h - 4.3) + Vector2.from_angle(q * PI / 8) * 2.3)
				add.call(ring, Vector2(x, top + h / 2))
		"mesh":
			var cols := int(f.size.x / 5.4)
			var rows := int(f.size.y / 4.75)
			for y in rows: for x in cols - y % 2: round.call(Vector2((x + 0.5 + 0.5 * (y % 2)) * f.size.x / cols, (y + 0.5) * f.size.y / rows), 1.95, 10)
		"honey":
			var cols := int(f.size.x / 9.4)
			var step := f.size.x / cols
			var rows := maxi(3, roundi(f.size.y / (step * 0.87)))
			for y in rows: for x in cols - y % 2: round.call(Vector2((x + 0.5 + 0.5 * (y % 2)) * step, (y + 0.5) * f.size.y / rows), minf(step * 0.51, f.size.y / rows * 0.59), 6, PI / 6)
		"waves": # long slits that rise and fall together
			var rows := roundi(f.size.y / 8.4)
			for y in rows: for piece in 4:
				var x0 := f.size.x * piece / 4.0 + 3.5
				var x1 := f.size.x * (piece + 1) / 4.0 - 3.5
				var mid_y := (y + 0.5) * f.size.y / rows
				var up := PackedVector2Array()
				var down := PackedVector2Array()
				for q in 17:
					var x := lerpf(x0, x1, q / 16.0)
					var wide := 2.0 * sqrt(maxf(0.0, 1 - pow(absf(q - 8) / 8.0, 6))) + 0.05
					var at := Vector2(x, mid_y + sin(x / f.size.x * TAU * 2 + y * 0.35) * 1.7)
					up.append(at - Vector2(0, wide))
					down.append(at + Vector2(0, wide))
				var from := pts.size() # too long for a fan from one point: a band, with its soft edge above and below
				for q in 17: pts.append(up[q]); pts.append(down[q]); clear.append(pts.size()); pts.append(up[q] - Vector2(0, soft)); clear.append(pts.size()); pts.append(down[q] + Vector2(0, soft))
				for q in 16:
					var i := from + q * 4
					tris.append_array([i, i + 4, i + 1, i + 4, i + 5, i + 1, i + 2, i + 6, i, i + 6, i + 4, i, i + 1, i + 5, i + 3, i + 5, i + 7, i + 3])
		"own":
			var z := f.size / Vector2(FrontPart.ACROSS, FrontPart.DOWN * u)
			for i in mini(own.length(), FrontPart.ACROSS * FrontPart.DOWN * u): if own[i] == "1":
				round.call(z * Vector2(i % FrontPart.ACROSS + 0.5, i / FrontPart.ACROSS + 0.5), minf(z.x, z.y) * 0.4, 14)
	return [pts, tris, clear]

## What holds the cover shut, and how it looks while a finger works it. `t` goes from 0 to 1.
static func latch(p: Pen, at: Vector2, style: String, trim: Color, t := 0.0) -> void:
	var dark := Look.shade(trim, -0.35)
	match style:
		"lever":
			p.rect(&"plastic", Rect2(at - Vector2(7, 14), Vector2(14, 28)), dark, 4, -0.7)
			p.push(at + Vector2(0, 10), Vector2.ONE, t * 0.7)
			p.rect(&"plastic", Rect2(-4.4, -22, 8.8, 25), trim, 4, 1, 2)
			for i in 3: p.rect(&"plastic", Rect2(-2.8, -19 + i * 3, 5.6, 1.2), Look.shade(trim, -0.2), 0.6)
			p.pop()
		"slide":
			p.rect(&"plastic", Rect2(at - Vector2(6.5, 14), Vector2(13, 28)), dark, 6.5, -0.8)
			p.rect(&"plastic", Rect2(at + Vector2(-5, -12.5 + t * 11), Vector2(10, 14)), trim, 5, 1, 1.5)
			for i in 3: p.rect(&"plastic", Rect2(at + Vector2(-2.6, -8.2 + t * 11 + i * 2.6), Vector2(5.2, 1)), Look.shade(trim, -0.25), 0.5)
		"key":
			p.circle(at, 8.4, Look.shade(Look.c.metal, -0.3))
			p.circle(at, 7.5, Look.c.metal)
			p.circle(at, 5.2, trim)
			p.push(at, Vector2.ONE, t * PI / 2)
			p.circle(Vector2(0, -1), 1.7, Look.c.deep)
			p.rect(&"hole", Rect2(-0.8, -1, 1.6, 4.4), Look.c.deep, 0.5)
			p.pop()
		_:
			p.circle(at, 7.6, dark)
			p.circle(at + Vector2(0, 0.3 * t), 6.3 - 0.5 * t, trim)
			if p.shading and Look.k.shade > 0: p.to.draw_arc(at, 5.3, PI * 1.15, PI * 1.85, 14, Color(1, 1, 1, 0.5 * Look.k.shade), 0.8, true)

## Something to hold on to, on both ears. "" is as the machine came: bars, when it is heavy.
static func handles(p: Pen, h: float, face: Color, front: Dictionary, heavy: bool) -> void:
	var trim: Color = Color.from_string(front.get("trim", ""), face) if front.get("trim") else Look.shade(face, 0.16 if not Look.bright(face) else -0.16)
	var long := minf(h - 12, 30 + (h - U) * 0.45)
	match front.get("handle", ""):
		"none": return
		"": if heavy: MachineArt.handles(p, h, face)
		"bar": for x: float in [4.4, W - 11.6]:
			for y: float in [-long / 2 + 3, long / 2 - 3]: p.circle(Vector2(x + 3.6, h / 2 + y), 4.4, Look.shade(trim, -0.35))
			p.rect(&"steel", Rect2(x, h / 2 - long / 2, 7.2, long), trim, 3.6, 1, 4)
		"loop": for side: float in [0.0, 1.0]: # a bow that stands away from the ear
			var out := PackedVector2Array()
			for i in 21: out.append(Vector2(8 + (W - 16) * side, h / 2) + Vector2((-7.5 if side == 0 else 7.5) * sin(i * PI / 20), -cos(i * PI / 20) * long / 2))
			p.path(out, Color(Look.c.shadow, 0.25), 6.4)
			p.path(out, Look.shade(trim, -0.3), 5)
			p.path(out, trim, 3.4)
		"grip": for x: float in [3.2, W - 13.2]:
			p.rect(&"rubber", Rect2(x, h / 2 - long / 2, 10, long), Look.shade(trim, -0.1), 4.6, 1, 3)
			for i in int(long / 4) - 2: p.rect(&"rubber", Rect2(x + 2, h / 2 - long / 2 + 5 + i * 4, 6, 1.5), Look.shade(trim, -0.4), 0.7)

## The small screen, on the cover when there is one. `says` comes from FrontPart.says.
static func screen(p: Pen, r: Rect2, says: Dictionary, front: Dictionary, on: bool) -> void:
	p.rect(&"plastic", r.grow(1.4), Look.shade(Look.c.screen, 0.1), 2.6, 0.7)
	p.rect(&"glass", r, Look.c.screen, 1.6)
	if not on: return
	var ink: Color = Color.from_string(front.get("ink", ""), Look.c.screen_ink) if front.get("ink") else Look.c.screen_ink
	if p.shading and Look.k.glow > 0: p.light(r.get_center(), r.size.x * 0.75, Color(ink, 0.16 * Look.k.glow))
	var bar: bool = says.line >= 0
	var body := r.grow_individual(-3, -1.5, -3, -4.2 if bar else -1.5)
	var two: bool = says.small != "" and body.size.y > 15
	var most := body.size.y * (0.56 if two else 0.84)
	var size := minf(most, most * body.size.x / maxf(1, Pen.width(says.text, most, 600)))
	p.text(says.text, Vector2(r.get_center().x, body.position.y + (body.size.y * 0.66 if two else body.size.y / 2)), size, ink, 0, 600, body.size.x + 0.5)
	if two: p.text(says.small, Vector2(r.get_center().x, body.position.y + body.size.y * 0.17), minf(5.4, body.size.y * 0.3), Color(ink, 0.7), 0, 500, body.size.x)
	if bar:
		var line := Rect2(r.position.x + 3, r.end.y - 3.4, r.size.x - 6, 1.6)
		p.rect(&"glass", line, Color(ink, 0.22), 0.8)
		if says.line > 0.01: p.rect(&"glass", Rect2(line.position, Vector2(maxf(1.6, line.size.x * says.line), 1.6)), ink, 0.8)
