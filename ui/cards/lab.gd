extends CardPart
## The card of a gadget or a wire in the Lab.
var _open := "" # the setting whose long list is open
var lab: LabPart:
	get: return game.part("lab")
func order() -> int: return 10
func title(id: String) -> String: return "Wire" if lab.data.wires.has(id) else lab.gadgets[lab.thing(id).kind].name if lab.thing(id) else ""

func fill(into: VBoxContainer, id: String) -> void:
	if lab.data.wires.has(id):
		into.add_child(Kit.button("Take the wire away", func() -> void: lab.cut(id); App.select("")))
		return
	var g := lab.thing(id)
	if not g: return
	var k: Dictionary = lab.gadgets[g.kind]
	into.add_child(Kit.words(k.about + "."))
	if k.has("act"): into.add_child(Kit.button(k.act[0], lab.act.bind(id), "Main"))
	for s: Dictionary in k.settings:
		if s.has("when") and g.p[s.when[0]] != s.when[1] or s.has("unless") and g.p[s.unless[0]] == s.unless[1]: continue
		_setting(into, g, s)
	if lab.now(g).get("heard"): into.add_child(Dots.new(lab, id))
	if g.kind in ["screen", "seal", "guard", "bad", "cipher", "squeeze", "cast", "rx"]: into.add_child(Face.new(lab, id))
	if k.sends and not lab.wires_from(id): into.add_child(Kit.words("Drag from the socket on its right to join it to another gadget."))
	into.add_child(Kit.button("Remove it", func() -> void: lab.remove(id); App.select("")))

func _setting(into: VBoxContainer, g: Dictionary, s: Dictionary) -> void:
	var now: Variant = g.p[s.k]
	var put := func(v: Variant) -> void: lab.change(g.id, s.k, v)
	match s.sort:
		"choice": into.add_child(_part(s.name, Kit.choice(s.list, now, put)))
		"number" when s.get("turns"): into.add_child(Kit.slider(s.name, now, 0, 359, 1, func(v: float) -> String: return "%d°" % v, func(v: float) -> void: put.call(int(v))))
		"number": into.add_child(Kit.stepper(s.name, "%d%s" % [now, " " + s.unit if s.unit else ""], func(by: int) -> void: put.call(now + by * _step(now, by))))
		"words":
			var f := Kit.field(now, s.name, put)
			f.max_length = s.longest
			f.focus_exited.connect(func() -> void: if is_instance_valid(f) and f.text != g.p[s.k]: put.call(f.text))
			into.add_child(_part(s.name, f))
		"hex": into.add_child(Paint.new(lab, g.id, s.k))
		"disks":
			var a := Disks.from_text(now)
			into.add_child(Kit.flow(range(Disks.N).map(func(d: int) -> Button: return Kit.button(("Put disk %d back" if a.disks[d] == null else "Pull disk %d") % (d + 1), lab.swap_disk.bind(g.id, d), "Tint" if a.disks[d] == null else "")), 6))
			into.add_child(Kit.button("Turn over one bit", func() -> void:
				for d in Disks.N: if a.disks[d]: lab.flip_bit(g.id, d, randi() % a.disks[d].size(), randi() % 8); return))
			into.add_child(Kit.words("A disk you put back is blank. The other three fill it again."))
		_: # one out of a list that may be long
			var all := lab.options(s.sort)
			var name := "Choose"
			for o: Dictionary in all: if o.id == now: name = o.name
			var kids := [Kit.pick(name, func() -> void: _open = "" if _open == g.id + s.k else g.id + s.k; again(), "Tint" if _open == g.id + s.k else "")]
			if _open == g.id + s.k: for o: Dictionary in all: if o.id != now: kids.append(Kit.pick(o.name, func() -> void: _open = ""; put.call(o.id)))
			into.add_child(_part(s.name, Kit.column(kids, 4)))

static func _step(v: int, by: int) -> int: ## larger numbers move in larger steps
	var a := absi(v + (by if (v > 0) == (by < 0) else 0))
	return 100 if a >= 1000 else 10 if a >= 100 else 5 if a >= 30 else 1
func _part(name: String, c: Control) -> VBoxContainer: return Kit.column([Kit.label(name, 15, 600, true), c], 6)

## What a receiver really heard. Every dot is a few bits: near one of the marks they are clear, in between it has to guess.
class Dots extends Control:
	var lab: LabPart
	var id: String
	func _init(l: LabPart, g: String) -> void: lab = l; id = g; custom_minimum_size = Vector2(0, 200); size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _process(_dt: float) -> void: queue_redraw()
	func _draw() -> void:
		var p := Pen.new(self)
		p.rect(&"glass", Rect2(Vector2.ZERO, size), Look.c.deep, 14)
		var ink: Color = Look.shade(Look.c.live, 0.45)
		var h: Dictionary = lab.now(lab.thing(id)).get("heard", {}) if lab.thing(id) else {}
		if not h: return
		var r := minf(size.x * 0.5, size.y) / 2 - 16
		var mid := Vector2(r + 18, size.y / 2)
		p.line(mid - Vector2(r, 0), mid + Vector2(r, 0), Color(ink, 0.25), 1)
		p.line(mid - Vector2(0, r), mid + Vector2(0, r), Color(ink, 0.25), 1)
		for d: Array in h.dots: p.circle(mid + (Vector2(d[0], -d[1]) * r * 0.62).limit_length(r), 2.6, Color(ink, 0.8) if d[2] else Look.c.feed_b)
		var x := mid.x + r + 20
		var room := size.x - x - 12
		var facts := [["Signal above noise", "%.0f dB" % h.snr], ["Wrong bits", "%d of %d" % [h.flips, h.bytes.size() * 8]]]
		if h.rssi: facts.insert(0, ["Strength", "%.0f dBm" % h.rssi])
		for i in facts.size():
			p.text(facts[i][0], Vector2(x, 34 + i * 54), 13, Color(ink, 0.7), -1, 500, room)
			p.text(facts[i][1], Vector2(x, 54 + i * 54), 19, ink, -1, 600, room)

## The last message, large, with its first bytes: the same data in two ways.
class Face extends Control:
	var lab: LabPart
	var id: String
	func _init(l: LabPart, g: String) -> void: lab = l; id = g; custom_minimum_size = Vector2(0, 190); size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _process(_dt: float) -> void: queue_redraw()
	func _draw() -> void:
		var p := Pen.new(self)
		p.rect(&"glass", Rect2(Vector2.ZERO, size), Look.c.deep, 14)
		var n := lab.now(lab.thing(id)) if lab.thing(id) else {}
		var m: Variant = n.get("show", n.get("last", n.get("got")))
		var ink: Color = Look.shade(Look.c.live, 0.45)
		if not m: p.text("Nothing yet", size / 2, 16, Color(ink, 0.7), 0); return
		LabArt.message(p, m, Rect2(16, 14, size.x - 32, size.y - 48), ink)
		p.text("%d bytes   %s" % [m.bytes.size(), " ".join(Array(m.bytes.slice(0, 10)).map(func(b: int) -> String: return "%02x" % b))], Vector2(16, size.y - 18), 13, Color(ink, 0.7), -1, 500, size.x - 32)

## Draws a picture dot by dot, or a tune note by note, with a finger.
class Paint extends Control:
	var lab: LabPart
	var id: String
	var k: String
	var tune: bool
	var put := true
	var last := Vector2i(-1, -1)
	func _init(l: LabPart, g: String, key: String) -> void:
		lab = l; id = g; k = key; tune = key == "notes"
		name = "Paint"
		custom_minimum_size = Vector2(0, 170 if tune else 290)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
	func grid() -> Vector2i: return Vector2i(16, 15) if tune else Vector2i(24, 24)
	func area() -> Rect2:
		if tune: return Rect2(10, 10, size.x - 20, size.y - 20)
		var s := minf(size.x, size.y) - 16
		return Rect2((size - Vector2(s, s)) / 2, Vector2(s, s))
	func bytes() -> PackedByteArray: return lab.thing(id).p[k].hex_decode()
	func _draw() -> void:
		var p := Pen.new(self)
		p.rect(&"glass", Rect2(Vector2.ZERO, size), Look.c.deep, 14)
		var r := area()
		var ink: Color = Look.shade(Look.c.live, 0.45)
		var cell := r.size / Vector2(grid())
		if tune: for x in 17: p.line(r.position + Vector2(x * cell.x, 0), r.position + Vector2(x * cell.x, r.size.y), Color(ink, 0.12 if x % 4 else 0.3), 1)
		else: for x in 25: p.line(r.position + Vector2(x * cell.x, 0), r.position + Vector2(x * cell.x, r.size.y), Color(ink, 0.06 if x % 8 else 0.16), 1); p.line(r.position + Vector2(0, x * cell.y), r.position + Vector2(r.size.x, x * cell.y), Color(ink, 0.06 if x % 8 else 0.16), 1)
		LabArt.message(p, { type = "tune" if tune else "picture", bytes = bytes() }, r, ink)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: _dot(e.position, true)
			else: last = Vector2i(-1, -1); lab.game.end_group()
			accept_event()
		elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT: _dot(e.position, false); accept_event()
	func _dot(at: Vector2, first: bool) -> void:
		var c := Vector2i(((at - area().position) / area().size * Vector2(grid())).floor())
		if c.x < 0 or c.x >= grid().x or (not tune and (c.y < 0 or c.y >= grid().y)): last = Vector2i(-1, -1); return
		var b := bytes()
		if tune:
			var v := clampi(15 - c.y, 0, 15)
			b[c.x] = 0 if first and LabArt.note(b[c.x]) == v else v
		else:
			var on := b[c.y * 3 + (c.x >> 3)] & (128 >> (c.x & 7)) != 0
			if first: put = not on
			var from := c if first or last.x < 0 else last
			var steps := maxi(1, maxi(absi(c.x - from.x), absi(c.y - from.y)))
			for i in steps + 1: # no gaps when the finger is fast
				var q := Vector2i(Vector2(from).lerp(Vector2(c), i / float(steps)).round())
				if put: b[q.y * 3 + (q.x >> 3)] |= 128 >> (q.x & 7)
				else: b[q.y * 3 + (q.x >> 3)] &= ~(128 >> (q.x & 7))
			last = c
		lab.change(id, k, b.hex_encode())
		queue_redraw()
