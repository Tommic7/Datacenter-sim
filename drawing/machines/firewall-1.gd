class_name FirewallArt extends MachineArt
## The three firewalls: a brick pattern on the front, one brick lit for every line it checks. The better the box, the more bricks.

func _wall(p: Pen, r: Rect2, colour: Color) -> void: # rounded bricks with thin joints
	inset(p, r, Look.shade(colour, -0.45))
	var high := 6.2
	var rows := floori((r.size.y - 2.4) / (high + 1.4))
	var wide := 19.0
	var top := r.position.y + (r.size.y - rows * (high + 1.4) + 1.4) / 2
	for y in rows:
		var x := r.position.x + 2.0 - (wide / 2 if y % 2 else 0.0)
		while x < r.end.x - 2:
			var a := maxf(x, r.position.x + 2)
			var b := minf(x + wide - 1.4, r.end.x - 2)
			if b - a > 2: p.rect(&"plastic", Rect2(a, top + y * (high + 1.4), b - a, high), Look.shade(colour, dice(y * 31 + x) * 0.12), 1.4, 0.4)
			x += wide

func front(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	var h: float = k.u * U
	var tier: int = k.get("tier", 1)
	plate(p, h, face_of(d, Look.c.dark_face))
	var brick: Color = [Color("#b8674f"), Color("#b05a68"), Color("#8b5a9c")][clampi(tier - 1, 0, 2)]
	_shield(p, Rect2(118, 8, 118 + tier * 34, h - 16), brick)
	p.vents(Rect2(252 + tier * 34, 12, 198 - tier * 34, h - 24), 8)
func _shield(p: Pen, r: Rect2, colour: Color) -> void: _wall(p, r, colour) ## what each maker puts on the front

func rear(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	var h: float = k.u * U
	plate(p, h, face_of(d, Look.c.dark_face))
	var in_ := {}
	for q: Dictionary in k.ports: in_[q.id] = q
	for i: int in k.pairs.size(): # each pair in its own frame, with an arrow from the street to your side
		var a: Dictionary = in_[k.pairs[i][0]]
		var b: Dictionary = in_[k.pairs[i][1]]
		inset(p, Rect2(a.x - 4, a.y - 9, b.x - a.x + 22, 24), Color("#353b46"))
		p.text("IN", Vector2(a.x + 7, a.y - 5), 5.2, Color("#e9ebef"), 0, 700)
		p.text("OUT", Vector2(b.x + 7, b.y - 5), 5.2, Color("#e9ebef"), 0, 700)
		var mid := Vector2((a.x + b.x + 14) / 2.0, a.y + 5)
		p.path(PackedVector2Array([mid + Vector2(-2.6, 0), mid + Vector2(2.4, 0)]), Color("#e9ebef"), 0.9)
		p.path(PackedVector2Array([mid + Vector2(0.6, -1.9), mid + Vector2(2.5, 0), mid + Vector2(0.6, 1.9)]), Color("#e9ebef"), 0.9)
	var last: Dictionary = in_[k.pairs[-1][1]]
	if last.x < 420: p.vents(Rect2(last.x + 26, 11, 440 - last.x, 22))
	if k.u > 1: p.vents(Rect2(28, U + 8, 426, U - 18), 8)
	ports(p, k)

func lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, face: String, t: float) -> void:
	var h: float = k.u * U
	var state := g.power.condition(d)
	p.lamp(Vector2(W - 8, h / 2) if face == "front" else Vector2(72 if k.pairs.size() == 1 else 200, 22), 2.0, light_of(d) if state in ["running", "starting"] else Look.c.warn if state in ["dark", "broken"] else Look.c.off, 0.5 + 0.5 * sin(t * 6) if state == "starting" else 1.0)
	if face == "front": tape(p, d, Rect2(26, 17, 78, 10))
	for i: int in k.pairs.size():
		var light: String = g.network.pair_state(d, i).light
		var colour: Color = { green = Look.c.live, amber = Look.c.warn, red = Color("#e5484d"), off = Look.c.off }[light]
		if face == "front": p.lamp(Vector2(108, h / 2 + (i - (k.pairs.size() - 1) / 2.0) * 7), 1.9, colour, beat(i + 5, t, 0.5) if light == "green" else 1.0)
		else: for q: Dictionary in k.ports: if q.id == k.pairs[i][1]: p.lamp(Vector2(q.x + 7, q.y + 13), 1.0, colour)
		# a short amber blink for every visitor it turns away
		if face == "front" and i == 0 and light == "green" and g.part("firewall").just_now(d.id): p.lamp(Vector2(108, h / 2 - (k.pairs.size() - 1) / 2.0 * 7), 1.9, Look.c.warn)
