class_name PlugArt
## Connectors from a definition, see rules/parts/plugs.gd: from the front, and a port and its plug cut open from the side.
## In mm. Side view: the face of the machine is at x = 0 with its inside to the left, and the middle of the opening is at y = 0.
## inn is how far the plug is in: 0 just touching, 1 all the way.

const DEPTH := 16.0 ## how deep a plug goes
const TAIL := 34.0 ## where the cable leaves the plug, from its tip
const WIRES := ["#f08a24", "#fbd9ac", "#3f9e57", "#b9e3c0", "#3b78d8", "#bcd4f7", "#8a5a34", "#dcc3ab"]

## A box shaded from top to bottom, like a round or bent thing in light from above.
static func shade_box(p: Pen, r: Rect2, colour: Color, light := 0.35, dark := 0.35) -> void:
	var stops := [[0.0, 0.3], [0.18, 1.0], [0.5, 0.0], [1.0, -1.0]] if p.shading else [[0.0, 0.0], [1.0, 0.0]]
	for i in stops.size() - 1:
		var y0: float = r.position.y + r.size.y * stops[i][0]
		var y1: float = r.position.y + r.size.y * stops[i + 1][0]
		var a := _tone(colour, stops[i][1], light, dark)
		var b := _tone(colour, stops[i + 1][1], light, dark)
		p.to.draw_polygon(PackedVector2Array([Vector2(r.position.x, y0), Vector2(r.end.x, y0), Vector2(r.end.x, y1), Vector2(r.position.x, y1)]), PackedColorArray([a, a, b, b]))
static func _tone(c: Color, by: float, light: float, dark: float) -> Color: return Color(Look.shade(c, by * (light if by > 0 else dark)), c.a)

## Any outline, lighter at the top than at the bottom, with a clean edge.
static func shade_shape(p: Pen, pts: PackedVector2Array, colour: Color, light := 0.25, dark := 0.25, edge := Color.TRANSPARENT) -> void:
	var top := INF
	var foot := -INF
	for q in pts: top = minf(top, q.y); foot = maxf(foot, q.y)
	var tones := PackedColorArray()
	for q in pts: tones.append(_tone(colour, 1.0 - 2.0 * (q.y - top) / maxf(0.01, foot - top), light, dark) if p.shading else colour)
	p.to.draw_polygon(pts, tones)
	var ring := pts.duplicate()
	ring.append(pts[0])
	ring.append(pts[1])
	p.stroke(ring, edge if edge.a > 0 else Look.shade(colour, -0.3), maxf(0.1, 1.3 * p.px))

static func grown(pts: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := Geometry2D.offset_polygon(pts, by, Geometry2D.JOIN_ROUND)
	return out[0] if out else pts
static func moved(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in pts: out.append(q + by)
	return out

static func metal_of(def: Dictionary) -> Color: return Color(PlugsPart.METALS[def.metal].colour)

## A port seen from the front, its middle at `at`. `full`: with a plug in it, of this colour.
static func front(p: Pen, def: Dictionary, at: Vector2, full := false, colour := Color.WHITE) -> void:
	p.push(at)
	var o := PlugsPart.outline(def)
	var shell := Color(def.shell)
	var wall := clampf(minf(def.w, def.h) * 0.12, 0.5, 1.6)
	shade_shape(p, grown(o, wall), shell, 0.28, 0.3)
	if "shield" in def.features: _loop(p, grown(o, wall * 0.45), Color("#d5d9e0"), wall * 0.45)
	shade_shape(p, o, Color(def.inside), 0.0, 0.0, Look.shade(shell, -0.55))
	if p.shading: # the depth of the hole: darker at the top, where the light does not come
		var deep := PackedColorArray()
		for q in o: deep.append(Color(0, 0, 0, clampf(0.5 - q.y / def.h, 0, 1) * 0.55))
		p.to.draw_polygon(o, deep)
	if full:
		var body := grown(o, -minf(0.5, minf(def.w, def.h) * 0.06))
		shade_shape(p, body, colour, 0.25, 0.3)
		shade_shape(p, grown(body, -minf(def.w, def.h) * 0.2), Look.shade(colour, -0.12), 0.1, 0.35)
	else:
		for c: Dictionary in PlugsPart.contacts_at(def): contact(p, def, c)
	p.pop()

static func contact(p: Pen, def: Dictionary, c: Dictionary) -> void:
	var r: float = def.thick / 2
	match c.job:
		"glass":
			p.circle(c.at, maxf(r, 0.4) * 1.35, Color("#8f98a8"))
			p.circle(c.at, maxf(r, 0.4) * 1.1, Color("#f7f8fa"))
			p.circle(c.at, maxf(r, 0.4) * 0.32, Color("#58b7e8"))
		"power":
			var m := metal_of(def)
			p.rect(&"steel", Rect2(c.at - Vector2(r, r * 1.7), Vector2(r * 2, r * 3.4)), Look.shade(m, -0.35), r * 0.6)
			shade_box(p, Rect2(c.at - Vector2(r, r * 1.7) * 0.8, Vector2(r * 2, r * 3.4) * 0.8), m)
		_:
			p.circle(c.at, r * 1.12, Look.shade(metal_of(def), -0.5))
			p.circle(c.at, r, metal_of(def))
			p.circle(c.at - Vector2(r, r) * 0.28, r * 0.42, Look.shade(metal_of(def), 0.55))

static func _loop(p: Pen, pts: PackedVector2Array, colour: Color, width: float) -> void:
	var ring := pts.duplicate()
	ring.append(pts[0])
	ring.append(pts[1])
	p.stroke(ring, colour, maxf(width, p.px))

## Rows of contacts as seen from the side: [{ y, job, first }], one for each height.
static func rows(def: Dictionary) -> Array:
	var out := []
	for c: Dictionary in PlugsPart.contacts_at(def):
		var same := out.filter(func(r: Dictionary) -> bool: return absf(r.y - c.at.y) < maxf(0.7, def.thick * 0.8))
		if same: same[0].first = same[0].first or c.first
		else: out.append({ y = c.at.y, job = c.job, first = c.first })
	return out

## The port in the wall of a machine, cut through the middle. lit: 0 to 1, how bright its lamp burns.
static func cut_port(p: Pen, def: Dictionary, inn: float, lit: float) -> void:
	var h: float = def.h / 2
	var shell := Color(def.shell)
	var t := 1.7
	# the board it is soldered to
	shade_box(p, Rect2(-46, h + t + 2.2, 44, 1.9), Color("#2f7a50"), 0.2, 0.3)
	for x: float in [-44.0, -39.5, -35.0]: shade_box(p, Rect2(x, h + t + 0.7, 2.6, 1.5), Color("#2b303a"))
	# the wall, above and below the opening
	for r: Rect2 in [Rect2(-1.6, -h - 60, 1.6, 60 - t), Rect2(-1.6, h + t, 1.6, 60)]:
		p.rect(&"steel", r, Color("#aeb4bf"))
		p.rect(&"steel", Rect2(r.end.x - 0.45, r.position.y, 0.45, r.size.y), Color("#dfe3e9"))
	# housing: back, roof and floor, cut open
	p.rect(&"hole", Rect2(-22, -h, 22, h * 2), Look.shade(Color(def.inside), 0.03))
	if p.shading: for i in 5: p.rect(&"hole", Rect2(-22, -h, 22, h * 2 * (0.35 - i * 0.07)), Color(0, 0, 0, 0.12))
	shade_box(p, Rect2(-24, -h - t, 25, t), shell)
	shade_box(p, Rect2(-24, h, 25, t), shell)
	shade_box(p, Rect2(-24, -h - t, 3.4, h * 2 + t * 2), shell, 0.2, 0.2)
	if "shield" in def.features:
		p.rect(&"steel", Rect2(-24.7, -h - t - 0.7, 25.9, 0.7), Color("#d5d9e0"))
		p.rect(&"steel", Rect2(-24.7, h + t, 25.9, 0.7), Color("#b4bac5"))
	var m := metal_of(def)
	for r: Dictionary in rows(def):
		match r.job:
			"power":
				var long: float = 17.0 if r.first else 13.5
				shade_box(p, Rect2(-22, r.y - def.thick / 2, long, def.thick), m)
				p.circle(Vector2(-22 + long, r.y), def.thick / 2, Look.shade(m, 0.05))
				p.path(PackedVector2Array([Vector2(-22, r.y), Vector2(-26, r.y), Vector2(-28, h + t + 2)]), Look.shade(m, -0.2), 0.8)
			"glass":
				var th := maxf(1.1, def.thick)
				shade_box(p, Rect2(-22, r.y - th, 12, th * 2), Color("#cfd4dc"))
				shade_box(p, Rect2(-22, r.y - th * 0.55, 6.2, th * 1.1), Color("#f4f6f9"), 0.1, 0.15)
				p.path(PackedVector2Array([Vector2(-34, r.y + 1.4), Vector2(-28, r.y + 0.3), Vector2(-16, r.y)]), Color("#58b7e8"), 0.4)
			_: # a spring, pushed aside by the plug
				var side := -1.0 if r.y <= 0 else 1.0
				var tip: float = -6.0 if r.first else -8.5
				var touch := clampf((inn * DEPTH + tip) / 4.0, 0, 1)
				var from := Vector2(-21, r.y)
				var bow := Vector2((tip - 21) / 2, r.y + side * lerpf(0.4, 0.9, touch))
				var end := Vector2(tip, r.y - side * lerpf(1.2, 0.0, touch))
				var line := PackedVector2Array()
				for i in 13: line.append(from.lerp(bow, i / 12.0).lerp(bow.lerp(end, i / 12.0), i / 12.0))
				line.append(end + Vector2(1.5, side * 0.9))
				p.path(line, Look.shade(m, -0.35), maxf(0.5, def.thick * 0.55) + 0.25)
				p.path(line, m, maxf(0.5, def.thick * 0.55))
				p.path(PackedVector2Array([from, Vector2(-26, r.y), Vector2(-26 - absf(r.y) * 0.2, h + t + 2)]), Look.shade(m, -0.15), 0.55)
	# what the lock grips
	match def.lock:
		"clip": p.rect(&"steel", Rect2(-7.5, h - 1.3, 3.0, 1.4), Look.shade(shell, -0.1), 0.3)
		"magnet": for y: float in [-h - t, h]: shade_box(p, Rect2(-4.5, y, 4.5, t), Color("#c2463c"))
		"screw", "twist": for y: float in [-h - t - 1.6, h + t]: for i in 4: p.rect(&"steel", Rect2(0.2 + i * 1.3, y, 0.8, 1.6), Color("#c9ced6"), 0.2)
	if "light" in def.features: for y: float in [-h - t * 0.5, h + t * 0.5]: p.lamp(Vector2(0.9, y), 0.8, Look.c.live if lit > 0 else Look.c.off, lit)
	else: p.lamp(Vector2(-3.5, -h - t - 0.2), 0.75, Look.c.live if lit > 0 else Look.c.off, lit)

## The plug, cut open: tip at (0, 0). `held`: 0 open to 1 locked, how far its screw ring, lever or key is turned.
static func cut_plug(p: Pen, def: Dictionary, turned: bool, colour: Color, inn: float, held := 1.0) -> void:
	var h: float = def.h / 2 - 0.35
	var up := -1.0 if turned else 1.0
	p.push(Vector2.ZERO, Vector2(1, up))
	var back := maxf(3.2, h * 0.75) # half the height of the boot where the cable leaves
	var clear := Color("#dfe7f1")
	# nose
	p.rect(&"plastic", Rect2(0, -h, 19, h * 2), Color(clear, 0.30), 0.5)
	for y: float in [-h, h - 0.9]: shade_box(p, Rect2(0.3, y, 18.5, 0.9), Color(clear, 0.9), 0.4, 0.2)
	p.rect(&"plastic", Rect2(0, -h, 0.8, h * 2), Color(clear, 0.75), 0.3)
	if "shield" in def.features: for y: float in [-h - 0.05, h - 0.35]: p.rect(&"steel", Rect2(1, y, 18, 0.4), Color("#c2c8d2"))
	var list := rows(def)
	var i := 0
	for r: Dictionary in list:
		var y: float = clampf(r.y, -h + 1.0, h - 1.0)
		var into := Vector2(20, clampf(y, -back + 1.2, back - 1.2) * 0.6)
		match r.job:
			"glass":
				shade_box(p, Rect2(-1.0, y - 0.62, 13, 1.24), Color("#f7f8fa"), 0.2, 0.2)
				p.rect(&"glass", Rect2(-1.0, y - 0.12, 13, 0.24), Color("#58b7e8"))
				for n in 6: p.line(Vector2(12.4 + n, y - 1.1), Vector2(12.9 + n, y + 1.1), Color("#9aa3b2"), 0.3)
				p.path(PackedVector2Array([Vector2(12, y), Vector2(18, y), into]), Color("#f1c84a"), 0.55)
			"power":
				var th: float = def.thick
				shade_box(p, Rect2(1.2, y - th * 0.8, 12, th * 0.35), metal_of(def))
				shade_box(p, Rect2(1.2, y + th * 0.45, 12, th * 0.35), metal_of(def))
				p.path(PackedVector2Array([Vector2(13, y), Vector2(17, y), into]), Color(["#8a5a34", "#4f86d8", "#6aa84f"][i % 3]), 1.5)
			_:
				p.path(PackedVector2Array([Vector2(5.5, y), Vector2(16, y), into]), Color(WIRES[i * 2 % 8]), 0.95)
				p.path(PackedVector2Array([Vector2(5.5, y + 0.55), Vector2(16, y + 0.55), into + Vector2(0, 0.7)]), Color(WIRES[(i * 2 + 1) % 8]), 0.6)
				shade_box(p, Rect2(2.0 if r.first else 3.2, y - 0.8, 5.0 if r.first else 3.8, 0.75), metal_of(def))
		i += 1
	# boot
	var line := PackedVector2Array()
	var hb := maxf(h + 0.9, back + 0.6)
	for q: Vector2 in [Vector2(17, -hb), Vector2(24, -hb), Vector2(28, -back), Vector2(TAIL + 1, -back * 0.82), Vector2(TAIL + 1, back * 0.82), Vector2(28, back), Vector2(24, hb), Vector2(17, hb)]: line.append(q)
	shade_shape(p, PlugsPart.rounded(line, 0.5), colour, 0.3, 0.4)
	for n in 4: p.line(Vector2(26.4 + n * 2, -back * 0.86), Vector2(26.4 + n * 2, back * 0.86), Look.shade(colour, -0.35), 0.55)
	# lock
	match def.lock:
		"clip":
			var bend := clampf(1.0 - absf(inn - 0.72) / 0.28, 0, 1) if inn > 0.4 and inn < 1.0 else 0.0
			var arm := PackedVector2Array([Vector2(1.5, h + 0.1), Vector2(8, h + 1.6 - bend * 1.4), Vector2(18, h + 3.6 - bend * 2.4)])
			p.path(arm, Color(clear.darkened(0.25), 1), 1.5)
			p.path(arm, clear, 1.0)
			p.rect(&"plastic", Rect2(8.6, h + 0.6 - bend * 1.3, 1.6, 1.5), clear, 0.3)
		"magnet": for y: float in [-h - 0.4, h - 1.0]: shade_box(p, Rect2(12.6, y, 3.2, 1.5), Color("#c2463c"))
		"screw", "twist":
			var from := lerpf(20.0, 15.4, held)
			for y: float in [-hb - 1.5, hb - 0.4]:
				shade_box(p, Rect2(from, y, 7.5, 1.9), Color("#b9bfca"))
				for n in 6: p.line(Vector2(from + 0.8 + n * 1.2, y + 0.2), Vector2(from + 0.8 + n * 1.2 + (0.5 if def.lock == "twist" else 0.0), y + 1.7), Color("#7f8796"), 0.3)
		"lever":
			var a := lerpf(-1.9, -0.05, held)
			p.path(PackedVector2Array([Vector2(18, -hb + 0.6), Vector2(18, -hb + 0.6) + Vector2.from_angle(a) * 13]), Color("#6f7787"), 1.9)
			p.path(PackedVector2Array([Vector2(18, -hb + 0.6), Vector2(18, -hb + 0.6) + Vector2.from_angle(a) * 13]), Color("#c5cad3"), 1.2)
			p.circle(Vector2(18, -hb + 0.6), 1.3, Color("#5b6372"))
		"push":
			shade_box(p, Rect2(lerpf(15.8, 16.6, held), -hb - 0.9, 5, 1.3), Color("#d9dde4"))
			shade_box(p, Rect2(lerpf(15.8, 16.6, held), hb - 0.4, 5, 1.3), Color("#d9dde4"))
		"key":
			p.circle(Vector2(21, 0), 2.3, Color("#8d95a3"))
			p.circle(Vector2(21, 0), 1.9, Color("#d7dbe2"))
			var way := Vector2.from_angle(lerpf(0.0, PI / 2, held)) * 1.1
			p.line(Vector2(21, 0) - way, Vector2(21, 0) + way, Color("#2b303a"), 0.7)
	p.pop()
