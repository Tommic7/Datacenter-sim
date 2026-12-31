class_name NetChain extends Control
## A small drawing of things on one string: what is joined, and what comes next. links: [{ art, name, done }], where art is
## "ap", "phone", "globe" or a machine's kind. A link is done when the cable to the one before it is there.

var links: Array = []

func _init(list: Array) -> void:
	links = list
	custom_minimum_size = Vector2(260, 92)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE

func _draw() -> void:
	var p := Pen.new(self, 1.0)
	var step := size.x / links.size()
	var mid := func(i: int) -> Vector2: return Vector2(step * (i + 0.5), 34)
	for i in range(1, links.size()):
		var a: Vector2 = mid.call(i - 1)
		var b: Vector2 = mid.call(i)
		var sag := PackedVector2Array()
		for t in 25: sag.append(a.lerp(b, t / 24.0) + Vector2(0, sin(t / 24.0 * PI) * 13))
		if links[i].get("air", false):
			for t in range(8, 17, 2): p.circle(a.lerp(b, t / 24.0), 2.2, Look.c.accent if links[i].done else Look.c.line)
		elif links[i].done: p.path(sag, Look.c.copper, 4)
		else: for t in range(1, 24, 2): p.path(PackedVector2Array([sag[t], sag[t + 1]]), Look.c.warn, 3)
	for i in links.size():
		var at: Vector2 = mid.call(i)
		var l: Dictionary = links[i]
		match l.art:
			"ap": NetworkView.draw_puck(p, at, 21, l.get("on", l.done))
			"globe": NetworkView._draw_globe(p, at, 21)
			"phone", "laptop": NetworkView.draw_person(p, l.art, at, 46)
			_:
				var k := App.game.catalog.kind(l.art)
				var s := minf(0.2, (step - 14) / Catalog.W)
				p.px = 1 / s
				p.push(at - Vector2(Catalog.W * s, k.u * Catalog.U * s) / 2, Vector2.ONE * s)
				MachineArt.of(k).front(p, App.game, { id = "0", kind = l.art, name = "", paint = "", light = "", on = true, broken = false }, k)
				p.pop()
				p.px = 1.0
		p.text(l.name, Vector2(at.x, 78), 13.5, Look.c.ink if l.done else Look.c.warn_ink, 0, 600, step - 6)
