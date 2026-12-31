class_name PartArt
## How a loose part looks: in the opened machine, on the shelf and in the hand. Drawn to fill `r`.

static func draw(p: Pen, s: Dictionary, r: Rect2, part := {}) -> void:
	var name: String = s.name
	match s.goes:
		"cpu":
			p.rect(&"plastic", r, Color("#2f6b4f"), 3, 0.8)
			var lid := r.grow(-minf(r.size.x, r.size.y) * 0.12)
			p.rect(&"steel", lid, Color("#c9ccd3"), 4, 1.2)
			_words(p, name, lid, Color("#2b2f38"))
		"mem":
			p.rect(&"plastic", r, Color("#2f6b4f"), 1.5, 0.6)
			var n := 8 if s.feeds > 4 else 4
			for i in n: p.rect(&"plastic", Rect2(r.position.x + r.size.x * (i + 0.18) / n, r.position.y + r.size.y * 0.18, r.size.x / n * 0.64, r.size.y * 0.42), Color("#20232b"), 0.8)
			p.rect(&"steel", Rect2(r.position.x + 2, r.end.y - r.size.y * 0.2, r.size.x - 4, r.size.y * 0.16), Look.c.brass)
		"disk":
			p.rect(&"plastic", r, Look.c.bay, 2.4, 0.8)
			p.rect(&"plastic", Rect2(r.position + Vector2(3, 4), Vector2(4, r.size.y - 8)), { flash = Look.c.latch_compute, big = Look.c.latch_storage }.get(part.get("sort", ""), Look.c.latch_gpu), 2)
			_words(p, name, r.grow_individual(-9, 0, 0, 0), Color("#e8eaf0"))
		"fan":
			p.rect(&"plastic", r, Color("#2a2e37"), 3, 0.8)
			var at := r.get_center()
			var size := minf(r.size.x, r.size.y) * 0.43
			p.circle(at, size, Look.c.hole)
			for i in 7: p.line(at, at + Vector2.from_angle(i * TAU / 7 + 0.3) * size * 0.9, Color("#8a919f"), size * 0.24)
			p.circle(at, size * 0.32, Color("#5e6573"))
		"card":
			p.rect(&"enamel", r, Color("#343a46"), 4, 1.2)
			var tall := r.size.y > r.size.x
			var fans: int = 2 if s.graphics > 1 else 1
			for i in fans:
				var at := r.position + (Vector2(r.size.x / 2, r.size.y * (i + 0.5) / (fans + 0.6)) if tall else Vector2(r.size.x * (i + 0.5) / (fans + 0.6), r.size.y / 2))
				p.circle(at, minf(r.size.x, r.size.y) * 0.3, Look.c.hole)
				p.circle(at, minf(r.size.x, r.size.y) * 0.1, Color("#8a919f"))
		"psu":
			p.rect(&"steel", r, Look.c.metal, 2, 0.8)
			p.vents(Rect2(r.position + r.size * Vector2(0.5, 0.18), r.size * Vector2(0.42, 0.64)))
			p.rect(&"plastic", Rect2(r.position + r.size * Vector2(0.08, 0.62), r.size * Vector2(0.32, 0.12)), Look.c.latch_compute, 1.5)
		"bay":
			p.rect(&"steel", r, Look.c.metal, 2, 0.8)
			var k := minf(r.size.x / 46.0, r.size.y / 40.0)
			p.push(r.get_center() - Vector2(20, 22) * k, Vector2.ONE * k)
			for q: Array in s.ports: MachineArt.socket(p, { type = q[0], flip = q[0] == "rj45" and q[2] < 12 }, Vector2(q[1], q[2]))
			p.pop()
			if not s.ports: p.vents(r.grow(-6))
		_:
			p.rect(&"plastic", r, Color("#2b3a55"), 3, 0.8)
			_words(p, name, r, Color("#e8eaf0"))
	if part.get("broken", false):
		p.line(r.position + Vector2(4, 4), r.end - Vector2(4, 4), Look.c.warn, 3)
		p.line(Vector2(r.end.x - 4, r.position.y + 4), Vector2(r.position.x + 4, r.end.y - 4), Look.c.warn, 3)
	elif part.get("wear", 0.0) > 0.02: # how much life is left
		var bar := Rect2(r.position.x + 4, r.end.y - 4, r.size.x - 8, 2.4)
		p.rect(&"plastic", bar, Color("#20232b"), 1.2)
		p.rect(&"plastic", Rect2(bar.position, Vector2(bar.size.x * (1 - part.wear), bar.size.y)), Look.c.live if part.wear < 0.6 else Look.c.warn, 1.2)

## A name in the middle, over two lines when it is long.
static func _words(p: Pen, t: String, r: Rect2, colour: Color) -> void:
	var size := clampf(r.size.y * 0.24, 5.0, 13.0)
	if Pen.width(t, size, 600) <= r.size.x - 6 or not t.contains(" "): p.text(t, r.get_center(), size, colour, 0, 600, r.size.x - 6); return
	var cut := t.find(" ", t.length() / 3)
	if cut < 0: cut = t.find(" ")
	p.text(t.left(cut), r.get_center() - Vector2(0, size * 0.6), size, colour, 0, 600, r.size.x - 6)
	p.text(t.substr(cut + 1), r.get_center() + Vector2(0, size * 0.6), size, colour, 0, 600, r.size.x - 6)
