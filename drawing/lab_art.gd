class_name LabArt
## How gadgets and messages of the Lab look. Used by the Lab itself and by cards.

const ICONS := {
	button = "M5 18h14M7 18v-4h10v4M9 14v-3h6v3M12 4v4M10 6l2 2 2-2",
	note = "M6 4h12v12l-4 4H6zM9 9h6M9 13h4",
	draw = "M4 20l1-5L16 4l4 4L9 19zM14 6l4 4",
	melody = "M9 18V6l10-2v12M9 18a2.5 2 0 1 1-5 0 2.5 2 0 0 1 5 0zM19 16a2.5 2 0 1 1-5 0 2.5 2 0 0 1 5 0z",
	clock = "M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM12 8v4l3 2",
	dice = "M5 5h14v14H5zM9 9h.01M15 9h.01M12 12h.01M9 15h.01M15 15h.01",
	sensor = "M10 14V5a2 2 0 0 1 4 0v9a4 4 0 1 1-4 0zM12 9v8",
	near = "M4 19h16M7 15h10M8 11a5 5 0 0 1 8 0M10 7a7 7 0 0 1 4 0",
	meter = "M4 17a8 8 0 1 1 16 0M12 17l4-6M4 17h2M18 17h2M12 9v1",
	cipher = "M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3M12 15v2",
	shift = "M4 17l4-10 4 10M5.500 14h5M15 9h5l-2-2M20 15h-5l2 2",
	morse = "M4 9h.01M8 9h5M17 9h.01M4 15h5M13 15h.01M17 15h4",
	flip = "M20 8H6l3-3M4 16h14l-3 3",
	join = "M4 12h9M8.500 7.500v9M17 7v10M20 7v10",
	maths = "M5 8h6M8 5v6M14 8h6M5 14l6 6M11 14l-6 6M14 16h6M14 19h6",
	count = "M6 5v14M10 5v14M14 5v14M18 5v14M4 16L20 8",
	cast = "M4 8h11M12 5l3 3-3 3M20 16H9M12 13l-3 3 3 3",
	guard = "M12 3l7 3v5c0 5-3 8-7 10-4-2-7-5-7-10V6zM9 12l2 2 4-4",
	seal = "M5 12l4 4L19 6M5 20h14",
	array = "M5 4h14v4H5zM5 10h14v4H5zM5 16h14v4H5zM16 6h.01M16 12h.01M16 18h.01",
	only = "M4 5h16l-6 8v6l-4-2v-4z",
	wait = "M7 4h10M7 20h10M8 4c0 5 8 6 8 16M16 4c0 5-8 6-8 16",
	limit = "M4 12h6M14 12h6M10 6v12M14 6v12",
	both = "M4 7h5l4 5-4 5H4M13 12h7",
	turns = "M4 12h5l4-6h6M9 12l4 6h6M17 4l2 2-2 2M17 16l2 2-2 2",
	luck = "M4 12h4M16 12h4M10 9a2 2 0 1 1 3 2c-1 .5-1 1-1 2M12 16h.01",
	tx = "M12 11v9M9 20h6M8.500 11.500a5 5 0 0 1 0-7M15.500 11.500a5 5 0 0 0 0-7M5.500 14a9 9 0 0 1 0-12M18.500 14a9 9 0 0 0 0-12M12 8h.01",
	rx = "M5 10h14v9H5zM8 10l8-6M9 14.500h.01M13 13h3M13 16h3",
	jam = "M4 12l2-6 2 12 2-9 2 7 2-11 2 13 2-8 2 4",
	oven = "M3 6h18v12H3zM6 9h9v6H6zM18 9v.01M18 12v.01",
	wall = "M4 6h16v12H4zM4 12h16M12 6v6M8 12v6M16 12v6",
	send = "M4 12L20 4l-5 16-4-6zM11 14l9-10",
	ask = "M12 4v10M8 10l4 4 4-4M5 19h14",
	save = "M5 5h11l3 3v11H5zM8 5v5h7V5M8 19v-5h8v5",
	inbox = "M4 13l3-8h10l3 8v6H4zM4 13h5l1 2h4l1-2h5",
	tap = "M3 12h18M12 12v4M12 20a2 2 0 1 0 0-4 2 2 0 0 0 0 4M7 9l-3 3 3 3M17 9l3 3-3 3",
	screen = "M4 5h16v11H4zM9 20h6M12 16v4",
	lamp = "M9 17h6M10 20h4M8.500 14a5.500 5.500 0 1 1 7 0L15 17H9z",
	speaker = "M5 9h4l5-4v14l-5-4H5zM17 9a4 4 0 0 1 0 6",
	act = "M13 3L5 14h6l-1 7 9-12h-6z",
	robot = "M5 9h14v9H5zM12 9V5M12 4h.01M9 13h.01M15 13h.01M7 18v2M17 18v2",
	squeeze = "M4 7h16M4 17h16M12 3v4M12 21v-4M9 10l3-3 3 3M9 14l3 3 3-3",
	bad = "M3 12h5l2-4M21 12h-5l-2 4M12 5v2M12 17v2M7 6l1 1.500M17 18l-1-1.500",
}
const STEPS := [0, 2, 4, 7, 9] ## notes that always sound well together
static var _pictures: Dictionary = {}

static func icon(kind: String) -> String: return ICONS.get(kind, Icons.paths.more)
static func glyph(p: Pen, kind: String, at: Vector2, size: float, colour: Color) -> void:
	p.to.draw_texture_rect(Icons.picture(icon(kind), 48), Rect2(at - Vector2.ONE * size / 2, Vector2.ONE * size), false, colour)

## The height of a note, 0 to 15, where 0 is a rest.
static func note(b: int) -> int: return b % 16
static func hertz(b: int) -> float:
	var n := note(b)
	return 261.63 * pow(2, (STEPS[(n - 1) % 5] + 12 * ((n - 1) / 5)) / 12.0) if n else 0.0

## Bytes as a drawing of soft round dots, 24 across. Drawn once and kept.
static func dots(bytes: PackedByteArray) -> Texture2D:
	var b := bytes.slice(0, 216)
	var key := b.hex_encode()
	if not _pictures.has(key):
		if _pictures.size() > 200: _pictures.clear()
		var rows := maxi(1, ceili(b.size() / 3.0))
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 %d"><g fill="none" stroke="#fff" stroke-width="1.15" stroke-linecap="round">' % [24, rows, rows]
		for y in rows: # dots side by side run together, so lines look drawn
			for x in 24:
				if not _bit(b, x, y): continue
				var alone := true
				for to: Array in [[1, 0], [0, 1], [1, 1], [-1, 1]]:
					if _bit(b, x + to[0], y + to[1]) and not (to[0] and (_bit(b, x + to[0], y) or _bit(b, x, y + 1)) and to[1]):
						svg += '<path d="M%s %sl%d %d"/>' % [x + 0.5, y + 0.5, to[0], to[1]]
						alone = false
				if alone: svg += '<path d="M%s %sh.01"/>' % [x + 0.5, y + 0.5]
		var img := Image.new()
		img.load_svg_from_string(svg + "</g></svg>", 10)
		img.generate_mipmaps()
		_pictures[key] = ImageTexture.create_from_image(img)
	return _pictures[key]
static func _bit(b: PackedByteArray, x: int, y: int) -> bool: return x >= 0 and x < 24 and y >= 0 and y * 3 + (x >> 3) < b.size() and b[y * 3 + (x >> 3)] & (128 >> (x & 7)) != 0

## A message, as large as fits.
static func message(p: Pen, m: Dictionary, r: Rect2, ink: Color) -> void:
	var b: PackedByteArray = m.bytes
	match m.type:
		"picture":
			if not b: return
			var t := dots(b)
			var k := minf(r.size.x / t.get_width(), r.size.y / t.get_height())
			var size := t.get_size() * k
			p.to.draw_texture_rect(t, Rect2(r.get_center() - size / 2, size), false, ink)
		"tune":
			var n := clampi(b.size(), 1, 32)
			var w := r.size.x / n
			for i in mini(b.size(), n):
				var h := r.size.y * (0.08 + 0.92 * note(b[i]) / 15.0)
				p.rect(&"glass", Rect2(r.position.x + i * w + w * 0.14, r.end.y - h, w * 0.72, h), Color(ink, 1.0 if note(b[i]) else 0.35), w * 0.36)
		_:
			var text := Bits.read(m).left(160).replace("\n", " ")
			var size := r.size.y * (0.42 if text.length() < 9 else 0.29 if text.length() < 34 else 0.21)
			var lines := [""]
			for word: String in text.split(" "):
				while Pen.width(word, size) > r.size.x and word.length() > 1: # one very long word
					var cut := maxi(1, int(word.length() * r.size.x / Pen.width(word, size)))
					if lines[-1]: lines.append("")
					lines[-1] = word.left(cut)
					lines.append("")
					word = word.substr(cut)
				var more: String = (lines[-1] + " " + word) if lines[-1] else word
				if Pen.width(more, size) > r.size.x: lines.append(word)
				else: lines[-1] = more
			var most := int(r.size.y / (size * 1.16))
			if lines.size() > most: lines = lines.slice(0, most); lines[-1] = lines[-1].left(-1) + "…"
			for i in lines.size(): p.text(lines[i], Vector2(r.get_center().x, r.get_center().y + (i - (lines.size() - 1) / 2.0) * size * 1.16), size, ink, 0, 550)

## What a gadget shows on its little screen.
static func face(p: Pen, lab: LabPart, g: Dictionary, r: Rect2) -> void:
	var n := lab.now(g)
	var ink: Color = Look.shade(Look.c.live, 0.45)
	var mid := r.get_center()
	match g.kind:
		"scan":
			var w := r.size.x / 8
			var top: int = n.get("top", 0)
			for i in 8:
				var high: float = clampf(((n.bars[i] if n.has("bars") else -130.0) + 135) / 120.0, 0.04, 1.0)
				var c: Color = Look.c.warn if i + 1 == top else ink
				p.rect(&"glass", Rect2(r.position.x + (i + 0.16) * w, r.end.y - r.size.y * high, w * 0.68, r.size.y * high), c, w * 0.2)
		"jam":
			var line := PackedVector2Array()
			for i in 61: # noise that never repeats while it is on
				var t := i / 60.0
				var a: float = (sin(t * 61 + lab.clock * 23) * sin(t * 37 - lab.clock * 11) + 0.6 * sin(t * 97 + lab.clock * 41)) * sin(t * PI) if g.p.on else 0.0
				line.append(Vector2(r.position.x + r.size.x * t, mid.y + a * r.size.y * 0.32))
			p.path(line, Look.c.feed_b if g.p.on else Color(ink, 0.35), r.size.y * 0.055)
		"oven":
			if g.p.on: p.lamp(mid, r.size.y * 0.42, Look.c.warn, 0.8)
			var turn := lab.clock * 0.9 if g.p.on else 0.4
			p.push(mid + Vector2(0, r.size.y * 0.28), Vector2(1, 0.4))
			p.circle(Vector2.ZERO, r.size.y * 0.55, Color(1, 1, 1, 0.16))
			p.to.draw_arc(Vector2.ZERO, r.size.y * 0.55, 0, TAU, 48, Color(1, 1, 1, 0.35), r.size.y * 0.03, true)
			p.pop()
			var cup := mid + Vector2(cos(turn) * r.size.y * 0.3, r.size.y * (0.16 + sin(turn) * 0.1)) # a cup going round
			p.rect(&"enamel", Rect2(cup - Vector2(0.13, 0.3) * r.size.y, Vector2(0.26, 0.36) * r.size.y), Look.c.face, r.size.y * 0.07)
			p.to.draw_arc(cup + Vector2(0.14, -0.13) * r.size.y, r.size.y * 0.08, -PI / 2, PI / 2, 16, Look.c.face, r.size.y * 0.04, true)
		"sat":
			var s := r.size.y / 2
			var good := clampf((n.get("snr", -30.0) + 6) / 21.0, 0, 1)
			var arc := func(k: float, c: Color, w: float) -> void: p.to.draw_arc(mid + Vector2(0, s * 0.55), s * 1.25, PI * 1.2, PI * (1.2 + 0.6 * k), 40, c, w, true)
			arc.call(1.0, Color(ink, 0.25), s * 0.16)
			if good > 0: arc.call(good, Look.c.live if good > 0.6 else Look.c.warn, s * 0.16)
			p.text("%d°" % g.p.aim, mid + Vector2(0, s * 0.3), s * 0.72, ink, 0, 600)
		"note", "button": message(p, Bits.text(g.p.text), r, ink)
		"draw": message(p, { type = "picture", bytes = g.p.pic.hex_decode() }, r, ink)
		"melody": message(p, { type = "tune", bytes = g.p.notes.hex_decode() }, r, ink)
		"clock":
			var s := r.size.y / 2
			p.to.draw_arc(mid, s * 0.92, 0, TAU, 48, Color(ink, 0.35), s * 0.07, true)
			var a: float = n.get("t", 0.0) / g.p.every * TAU
			p.to.draw_arc(mid, s * 0.92, -PI / 2, a - PI / 2, 48, ink, s * 0.12, true)
			p.text("%d s" % g.p.every, mid, s * 0.62, ink, 0, 600)
		"lamp":
			var on: bool = n.get("lit", false)
			var s := r.size.y * 0.34
			if on: p.lamp(mid, s, Look.c.warn)
			else: p.circle(mid, s, Color(ink, 0.13))
			p.to.draw_arc(mid, s, 0, TAU, 48, Look.c.warn if on else Color(ink, 0.5), s * 0.1, true)
			if on: p.circle(mid - Vector2(s, s) * 0.32, s * 0.2, Color(1, 1, 1, 0.6))
		"array":
			var a := Disks.from_text(g.p.disks)
			var w := r.size.x / Disks.N
			for d in Disks.N:
				var b := Rect2(r.position.x + d * w + w * 0.1, r.position.y, w * 0.8, r.size.y)
				var out: bool = a.disks[d] == null
				p.rect(&"glass", b, Color(ink, 0.06 if out else 0.16), w * 0.1)
				if out: p.outline(b, Color(ink, 0.35), w * 0.03, w * 0.1); continue
				var full: float = a.disks[d].size() / float(maxi(1, a.stripes() * Disks.B))
				p.rect(&"glass", Rect2(b.position.x, b.end.y - b.size.y * minf(1, full), b.size.x, b.size.y * minf(1, full)), Color(ink, 0.75), w * 0.1)
		"speaker":
			if n.get("got"): message(p, { type = "tune", bytes = n.got.bytes }, r, ink)
			else: glyph(p, g.kind, mid, r.size.y, Color(ink, 0.6))
		"sensor":
			var v := lab.measure(g.p.what)
			message(p, Bits.text(v if v else "?"), r, ink)
		_:
			var m: Variant = n.get("show", n.get("last", n.get("got")))
			if m: message(p, m, r, ink)
			else: glyph(p, g.kind, mid, r.size.y * 0.9, Color(ink, 0.6))

## The whole gadget, in a box.
static func gadget(p: Pen, lab: LabPart, g: Dictionary, b: Rect2, raised := false) -> void:
	var u := b.size.x / 100.0
	var k: Dictionary = lab.gadgets[g.kind]
	var body: Color = Look.c.face
	var ink := Look.ink_on(body)
	for side: Array in [[k.takes, b.position.x], [k.sends, b.end.x]]: # the sockets stick out at the sides
		if not side[0]: continue
		var at := Vector2(side[1], b.get_center().y)
		p.circle(at + Vector2(0, u), 7 * u, Color(Look.c.shadow, 0.2))
		p.circle(at, 6.6 * u, Look.c.brass)
		p.circle(at, 4.6 * u, Look.shade(Look.c.brass, -0.35))
		p.circle(at, 3.5 * u, Look.c.hole)
	p.rect(&"enamel", b, body, 9 * u, 1.6 * u, (16 if raised else 6) * u)
	p.text(k.name, b.position + Vector2(7, 9.5) * u, 8.6 * u, ink, -1, 600, (72 if k.has("act") else 80) * u)
	var glass := Rect2(b.position + Vector2(6, 18) * u, Vector2(88, 43) * u)
	p.rect(&"glass", glass, Look.c.deep, 5 * u, -1.2 * u)
	face(p, lab, g, glass.grow_individual(-6 * u, -5 * u, -6 * u, -5 * u))
	var n := lab.now(g)
	if n.get("say") or g.kind in ["tx", "rx"]: p.text(n.say if n.get("say") else tuned(g), b.position + Vector2(50, 67) * u, 5.4 * u, Color(ink, 0.75), 0, 500, 90 * u)
	var fresh := clampf(1.0 - (lab.clock - n.get("blink", -9.0)) * 2.0, 0.0, 1.0)
	if k.has("act"):
		var knob := knob_at(b)
		p.circle(knob + Vector2(0, 0.9 * u), 5.8 * u, Look.shade(Look.c.accent, -0.35))
		p.circle(knob + Vector2(0, 0.7 * u if fresh > 0.7 else 0.0), 5.2 * u, Look.c.accent)
		p.circle(knob + Vector2(-1.4, -1.6) * u, 1.3 * u, Color(1, 1, 1, 0.35))
	elif fresh > 0: p.lamp(b.position + Vector2(92, 9.5) * u, 1.9 * u, Look.c.live, fresh)
	else: p.circle(b.position + Vector2(92, 9.5) * u, 1.9 * u, Look.shade(body, -0.25))
static func knob_at(b: Rect2) -> Vector2: return b.position + Vector2(90.5, 9.2) * b.size.x / 100.0

## The place a radio gadget is tuned to, in words.
static func tuned(g: Dictionary) -> String:
	if g.p.get("hop") and g.p.band: return "%s, hopping" % LabRadio.BANDS[g.p.band].name
	return "%s, channel %d" % [LabRadio.BANDS[g.p.band].name, g.p.ch] if g.p.get("band") else "%d MHz" % g.p.get("mhz", 0)

## A free-standing wall between two points.
static func wall(p: Pen, sort: String, a: Vector2, b: Vector2) -> void:
	var c: Color = { glass = Look.shade(Look.c.live, 0.55), dry = Look.c.face, brick = Look.shade(Look.c.copper, 0.0), conc = Look.c.wall }.get(sort)
	if sort == "brick": c = Look.c.warn.lerp(Look.c.hole, 0.35)
	var t := 130.0
	var r := Rect2(a.min(b) - Vector2.ONE * t / 2, (b - a).abs() + Vector2.ONE * t)
	p.rect(&"glass" if sort == "glass" else &"concrete", r, Color(c, 0.55) if sort == "glass" else c, 16, 14, 70)
	if sort != "brick": return
	var up := absf(b.y - a.y) > absf(b.x - a.x)
	var long := maxf(r.size.x, r.size.y)
	var x := 210.0
	while x < long - 40: # joints between the bricks
		var q := r.position + (Vector2(0, x) if up else Vector2(x, 0))
		p.line(q, q + (Vector2(t, 0) if up else Vector2(0, t)), Look.shade(c, 0.35), 9)
		x += 210

## An antenna that points somewhere: a panel or a dish, seen from above.
static func antenna(p: Pen, at: Vector2, aim: float, size: float, dish: bool) -> void:
	p.push(at, Vector2.ONE, deg_to_rad(aim))
	p.line(Vector2.ZERO, Vector2(0, -size * 0.75), Look.c.frame, size * 0.13)
	if dish:
		var bowl := PackedVector2Array()
		for i in 25: var k := i / 12.0 - 1; bowl.append(Vector2(k * size * 0.75, -size * (0.62 + 0.4 * k * k)))
		p.path(bowl, Look.shade(Look.c.face, -0.25), size * 0.2)
		p.path(bowl, Look.c.face, size * 0.13)
		p.line(Vector2(0, -size * 0.62), Vector2(0, -size * 1.15), Look.c.frame, size * 0.07)
		p.circle(Vector2(0, -size * 1.17), size * 0.1, Look.c.accent)
	else:
		p.rect(&"enamel", Rect2(-size * 0.6, -size * 0.95, size * 1.2, size * 0.24), Look.c.face, size * 0.1, 2, 8)
		p.circle(Vector2(0, -size * 0.83), size * 0.05, Look.c.accent)
	p.pop()
