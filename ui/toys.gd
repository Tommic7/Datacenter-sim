## Water, magnets and loose robots on the floor of a room, seen from above.

static var _seen: Dictionary = {} # loose robot -> { at, turn }, so it glides and faces where it goes

static func add_to(view: RoomView) -> void:
	var wild: WildPart = App.game.part("wild")
	view.add_layer(func(p: Pen) -> void: _water(p, _here(wild, "puddles", view), Vector2(view.room().get("w", 1), view.room().get("h", 1)) * 1000), -5, true) # under everything that stands there
	view.add_layer(func(p: Pen) -> void: if wild.data.rain and wild.on(): _rain(p, view), 6, true)
	view.add_layer(func(_p: Pen) -> void: if wild.data.loose or wild.data.puddles or wild.data.fallen.values().any(func(f: Dictionary) -> bool: return f.t < 3.0): view._things.queue_redraw(), 5, true)
	for what: String in ["puddles", "magnets", "loose"]:
		view.add_things({
			list = func(room: Dictionary) -> Array: return [] if not wild.on() else wild.data[what].values().filter(func(t: Dictionary) -> bool: return t.room == room.get("id")).map(func(t: Dictionary) -> Dictionary: return { id = t.id, box = _box(what, t) }),
			free = func(_id: String, _b: Rect2) -> bool: return true,
			move = func(id: String, at: Vector2) -> Dictionary:
				var t := wild.find(id)
				if t: wild.move(id, at + _box(what, t).size / 2); App.game.end_group()
				return Game.yes(),
			draw = func(p: Pen, id: String, b: Rect2) -> void:
				if what == "magnets": _magnet(p, b.get_center(), id == App.selected)
				elif what == "loose": _robot(p, b.get_center(), wild.find(id)) })

static func _here(wild: WildPart, what: String, view: RoomView) -> Array: return wild.data[what].values().filter(func(t: Dictionary) -> bool: return wild.on() and t.room == view.room().get("id"))
static func _box(what: String, t: Dictionary) -> Rect2:
	var half: float = { puddles = clampf(t.get("r", 0.2) * 0.6, 0.15, 0.6), magnets = 0.2, loose = 0.22 }[what] # a puddle is held by its middle, so it never hides a rack
	return Rect2(t.x - half, t.y - half, half * 2, half * 2)

## A puddle has a wavy edge of its own, a darker rim and a light that lies on it.
static func _edge(w: Dictionary, r: float, room: Vector2) -> PackedVector2Array:
	var seed := hash(w.id) % 1000 / 159.0
	var out := PackedVector2Array()
	for i in 72:
		var a := i * TAU / 72
		out.append((Vector2(w.x, w.y) * 1000 + Vector2.from_angle(a) * r * (1 + 0.07 * sin(a * 3 + seed) + 0.05 * sin(a * 5 - seed * 2) + 0.02 * sin(a * 9 + seed * 3))).clamp(Vector2.ZERO, room))
	return out
## Puddles that touch are one sheet of water.
static func _joined(all: Array, k: float, room: Vector2) -> Array:
	var out: Array = []
	for w: Dictionary in all:
		var mine := _edge(w, w.r * 1000 * k, room)
		var apart: Array = []
		for o: PackedVector2Array in out:
			var both := Geometry2D.merge_polygons(mine, o).filter(func(q: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(q)) # clockwise ones are holes
			if both.size() == 1: mine = both[0]
			else: apart.append(o)
		apart.append(mine)
		out = apart
	return out
static func _water(p: Pen, all: Array, room: Vector2) -> void:
	var c: Color = Look.c.copper.lerp(Look.c.feed_a, 0.5)
	for deep: Array in [[1.0, 0.26], [0.88, 0.13]]:
		for q: PackedVector2Array in _joined(all, deep[0], room):
			if Geometry2D.triangulate_polygon(q): p.shape(q, Color(c, deep[1]))
			if deep[0] < 1: continue
			q.append(q[0])
			p.to.draw_polyline(q, Color(c, 0.55), 2 * p.px, true)
	for w: Dictionary in all:
		var r: float = w.r * 1000
		var light := PackedVector2Array()
		for i in 13: light.append((Vector2(w.x, w.y) * 1000 + Vector2.from_angle(PI * 1.1 + i * 0.055) * r * 0.72).clamp(Vector2.ZERO, room))
		p.path(light, Color(1, 1, 1, 0.5), maxf(r * 0.035, 1.5 * p.px))

static func _rain(p: Pen, view: RoomView) -> void:
	var size := Vector2(view.room().w, view.room().h) * 1000
	var t := Time.get_ticks_msec() / 1000.0 if not Player.get_set("calm") else 0.3
	for i in 36: # rings where drops land, each on its own clock
		var clock := t * 1.4 + i * 0.37
		var at := Vector2(fposmod(sin(floorf(clock) * 12.9 + i * 78.2) * 43758.5, 1), fposmod(sin(floorf(clock) * 39.3 + i * 11.1) * 24634.6, 1)) * size
		var k := fposmod(clock, 1.0)
		p.to.draw_arc(at, 20 + 130 * k, 0, TAU, 28, Color(Look.c.copper, 0.5 * (1 - k)), maxf(7 * (1 - k), p.px), true)

static func _magnet(p: Pen, at: Vector2, picked: bool) -> void:
	if picked: # where it pulls, weaker further out
		for i in 5: for side: float in [-1.0, 1.0]:
			var loop := PackedVector2Array()
			var wide := 170.0 + i * 130
			for k in 25: loop.append(at + Vector2(side * wide * sin(k * PI / 24) * 0.8, 90 - wide * (1 - cos(k * PI / 24)) * 0.5 + wide * 0.5))
			p.to.draw_polyline(loop, Color(Look.c.accent, 0.4 - i * 0.07), 2 * p.px, true)
	for pass_: Array in [[Color(Look.c.shadow, 0.16), Vector2(0, 14)], [Look.shade(Color("#b4483a"), -0.2), Vector2(0, 5)], [Color("#c8513f"), Vector2.ZERO]]:
		var bow := PackedVector2Array([at + Vector2(-95, 120)])
		for k in 17: bow.append(at + Vector2(-95 * cos(k * PI / 16), -40 - 95 * sin(k * PI / 16)))
		bow.append(at + Vector2(95, 120))
		for k in bow.size(): bow[k] += pass_[1]
		p.to.draw_polyline(bow, pass_[0], 66, true)
	for x: float in [-95.0, 95.0]: p.rect(&"steel", Rect2(at.x + x - 33, at.y + 74, 66, 62), Look.c.metal, 8, 2)

static func _robot(p: Pen, at: Vector2, t: Dictionary) -> void:
	if not t: return
	var s: Dictionary = _seen.get_or_add(t.id, { at = at, turn = 0.0 })
	var step: Vector2 = at - s.at
	if step.length() > 3: s.turn = lerp_angle(s.turn, step.angle() + PI / 2, 0.15)
	s.at = s.at.lerp(at, 0.3) if step.length() < 900 else at
	var busy: bool = t.say.begins_with("Poking")
	var wave: float = sin(Time.get_ticks_msec() * 0.012) * (14.0 if busy else 4.0)
	p.push(s.at, Vector2.ONE, s.turn)
	for x: float in [-1.0, 1.0]: # tracks and arms
		p.rect(&"rubber", Rect2(x * 128 - 26, -120, 52, 240), Look.c.deep, 24, 0, 24)
		p.path(PackedVector2Array([Vector2(x * 92, -80), Vector2(x * 120, -165 + x * wave), Vector2(x * 62, -215 - x * wave)]), Look.c.metal, 24)
	p.rect(&"enamel", Rect2(-108, -115, 216, 230), Look.c.face, 62, 5, 20)
	p.rect(&"glass", Rect2(-76, -96, 152, 80), Look.c.deep, 34)
	for x: float in [-32.0, 32.0]: p.circle(Vector2(x, -58 - (6 if busy else 0)), 13, Look.c.warn if busy else Look.c.live)
	p.rect(&"enamel", Rect2(-48, 22, 96, 62), Look.c.accent, 18, 2)
	p.pop()
