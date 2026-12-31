class_name PowerView extends View
## Where the electricity of a place comes in: meter, switchboard, battery cabinets and generators, joined by pipes along the wall.
## Zero is on the floor under the middle of the switchboard. Up is negative.
## Ids: "p1" the switchboard, "p1:A" a feed, "p1:0" a generator, "p1:new" the space for one.

const BOARD := Rect2(-330, -1790, 660, 900)
const METER := Rect2(-960, -1690, 290, 430)
const CABINET := Vector2(560, 1330)
const ENGINE := Vector2(1240, 860)
const TRAY := -2010.0 ## the cable tray to the racks
const LEVER := Vector2(74, 190)

var place_id := ""
var time := 0.0
var _flow := 0.0
var _levers: Dictionary = {} # feed -> Spring, 0 = off, 1 = on
var _held := {} # { feed, start, from }
var _back: Layer
var _still: Layer
var _moving: Layer

func title() -> String: return "Power"
func icon() -> String: return "power"
func order() -> int: return 30

func _ready() -> void:
	_back = add_layer(_draw_back, -10)
	_still = add_layer(_draw_still, 0)
	_moving = add_layer(_draw_moving, 1, true)
	game.changed.connect(func(_w: String) -> void: if visible: redraw())
	App.selected_changed.connect(func() -> void: _still.queue_redraw())

func place() -> Dictionary:
	if not game.room.data.rooms.has(place_id): place_id = App.stage.views.room.room().get("id", "")
	return game.room.data.rooms.get(place_id, {})
func enter(where: Dictionary) -> void:
	place_id = where.get("room", App.stage.views.room.room_id if place_id == "" or where.is_empty() else place_id)
	redraw()
func resized() -> void: redraw()
func leave() -> void: _held = {}

## On an upright phone the generators stand in front, otherwise beside the switchboard.
func upright() -> bool: return App.stage != null and App.stage.get_viewport_rect().size.x < App.stage.get_viewport_rect().size.y * 0.9
func feeds() -> Array: return place().get("feeds", []).map(func(f: String) -> String: return "%s:%s" % [place_id, f])
## Generators, and a free space when another one fits.
func engines() -> Array:
	var n := game.supply.generators(place_id).size()
	return range(n).map(func(i: int) -> String: return "%s:%d" % [place_id, i]) + (["%s:new" % place_id] if n < game.supply.most(place_id) else [])

func home() -> Rect2:
	var right := 520 + feeds().size() * (CABINET.x + 110)
	if upright(): return Rect2(-1090, TRAY - 160, right + 1090, -TRAY + 260 + (ENGINE.y + 330 if engines() else 0.0))
	var left := maxf(1090, 440 + engines().size() * (ENGINE.x + 90))
	return Rect2(-left, TRAY - 160, right + left, -TRAY + 340)
func bounds() -> Rect2: return home().grow(700)
func zooms() -> Vector2: return Vector2(0.08, 1.6)

func box_of(id: String) -> Rect2:
	if id == place_id: return BOARD
	var i := feeds().find(id)
	if i >= 0: return Rect2(Vector2(470 + i * (CABINET.x + 110), -CABINET.y), CABINET)
	i = engines().find(id)
	if i < 0: return Rect2()
	if upright(): return Rect2(Vector2(-1000 + i * (ENGINE.x + 60), ENGINE.y * 0.36 + 60), ENGINE)
	return Rect2(Vector2(-440 - ENGINE.x - i * (ENGINE.x + 90), -ENGINE.y), ENGINE)
func place_of(id: String) -> Rect2: return box_of(id) if place() else Rect2()
func bring(id: String) -> bool:
	if not game.supply.knows(id): return false
	place_id = id.get_slice(":", 0)
	redraw()
	return true
func pick(p: Vector2, reach: float) -> String:
	for f: String in feeds(): if lever(f).grow(minf(reach, 40)).has_point(p): return f
	for id: String in feeds() + engines() + [place_id]: if box_of(id).grow(minf(reach, 40)).has_point(p): return id
	return place_id if METER.has_point(p) else ""

func tap(p: Vector2, reach: float) -> void:
	super(p, reach)
	if not App.selected or not upright(): return
	await get_tree().create_timer(0.2).timeout # until the card has taken its place
	if App.selected and visible: App.stage.look_at_box(box_of(App.selected).grow(160))

# ---------- hands ----------

## The main switch of a feed on the board.
func lever(f: String) -> Rect2:
	var n := feeds().size()
	return Rect2(Vector2(BOARD.get_center().x + (feeds().find(f) - (n - 1) / 2.0) * 280 - LEVER.x / 2, BOARD.position.y + 600), LEVER)
func grab(p: Vector2, reach: float) -> bool:
	for f: String in feeds(): if lever(f).grow(minf(reach, 60)).has_point(p):
		_held = { feed = f, start = p.y, was = _lever(f).x }
		App.felt.emit("grab", f, 0.5)
		return true
	return false
func drag(p: Vector2) -> void: _lever(_held.feed).jump(clampf(_held.was - (p.y - _held.start) / (LEVER.y * 0.6), 0, 1))
func drop(p: Vector2) -> void:
	var f: String = _held.get("feed", "")
	_held = {}
	if not f: return
	var on: bool = _lever(f).x > 0.5 if p.is_finite() else not game.power.data.down.has(f)
	if on == game.power.data.down.has(f):
		App.felt.emit("thud", f, 0.8)
		App.did(game.power.switch_feed(f, on), "Feed %s is %s." % [f.get_slice(":", 1), "on" if on else "off"])
func _lever(f: String) -> Spring:
	if not _levers.has(f): _levers[f] = Spring.new(0.0 if game.power.data.down.has(f) else 1.0, 6.0)
	return _levers[f]

func tools() -> Array:
	var out := [{ id = "out", label = "Outside", icon = "sun", run = func() -> void: App.go("outside", { room = place_id }) }]
	var all: Array = game.room.rooms()
	if all.size() < 2: return out
	var next: Dictionary = all[(all.find(place()) + 1) % all.size()]
	return out + [{ id = "place", label = next.name, icon = "next", run = func() -> void: App.select(""); App.go("power", { room = next.id }); App.stage.fit() }]

func _process(dt: float) -> void:
	if not place(): return
	time += dt
	if not Player.get_set("calm"): _flow = fposmod(_flow + dt * 260, 10000)
	for f: String in feeds():
		if _held.get("feed") == f: continue
		_lever(f).goal = 0.0 if game.power.data.down.has(f) else 1.0
		_lever(f).step(dt)

# ---------- drawing ----------

func _size(p: Pen, mm: float, least := 12.0) -> float: return maxf(mm, least * p.px)

func _draw_back(p: Pen) -> void:
	if not place(): return
	var paint: Dictionary = place().get("paint", {})
	var wall := Color.from_string(paint.get("wall", ""), Look.c.wall)
	var floor_at := 0.0
	p.rect(&"wall", Rect2(-9000, -9000, 20000, 9000), wall)
	p.rect(&"floor", Rect2(-9000, floor_at, 20000, 6000), Color.from_string(paint.get("floor", ""), Look.c.floor))
	p.rect(&"enamel", Rect2(-9000, -90, 20000, 90), Look.shade(wall, 0.1 if Look.night else -0.12))
	p.rect(&"enamel", Rect2(-9000, -6, 20000, 6), Look.shade(wall, -0.3))
	for x in range(-6000, 8000, 1200): p.line(Vector2(x, 0), Vector2(x * 1.5, 900), Look.c.line, 5)
	for y: float in [300.0, 900.0]: p.line(Vector2(-9000, y), Vector2(11000, y), Look.c.line, 5)
	# the tray that carries the feeds to the racks
	var x0 := 410.0
	for y: float in [TRAY - 62, TRAY + 62]: p.rect(&"steel", Rect2(x0, y - 9, 9000, 18), Look.c.metal, 6, 2, 8)
	for x in range(int(x0) + 60, 4000, 150): p.rect(&"steel", Rect2(x, TRAY - 60, 16, 120), Look.shade(Look.c.metal, -0.12), 4)

## The pipes: [{ pts, colour, on }]
func _pipes() -> Array:
	var out := []
	var s := game.supply
	var grid := s.grid_up(place_id)
	out.append({ pts = [Vector2(METER.get_center().x, TRAY - 1500), Vector2(METER.get_center().x, METER.position.y)], colour = Look.c.carrier, on = grid })
	out.append({ pts = [Vector2(METER.end.x, METER.get_center().y), Vector2(BOARD.position.x, METER.get_center().y)], colour = Look.c.carrier, on = grid })
	var gens := s.generators(place_id)
	for i in gens.size():
		var b := box_of("%s:%d" % [place_id, i])
		var y := BOARD.end.y - 130 + i * 60
		var from := Vector2(b.end.x - 150 - (0 if not upright() else i * 60), b.position.y + 40)
		var pts := [from, Vector2(from.x, y), Vector2(BOARD.position.x, y)]
		if upright(): pts = [from, Vector2(from.x, 110 + i * 60), Vector2(-180 + i * 90, 110 + i * 60), Vector2(-180 + i * 90, BOARD.end.y)]
		out.append({ pts = pts, colour = Look.c.engine, on = gens[i].state == "on" })
	for i in feeds().size():
		var f: String = feeds()[i]
		var b := box_of(f)
		var colour: Color = Look.c.feed_b if f.ends_with("B") else Look.c.feed_a
		var y := BOARD.position.y + 150 + i * 70 if feeds().size() > 1 else BOARD.position.y + 180
		y = BOARD.position.y + 150 + (feeds().size() - 1 - i) * 90
		out.append({ pts = [Vector2(BOARD.end.x, y), Vector2(b.position.x + 150, y), Vector2(b.position.x + 150, b.position.y)], colour = colour, on = s.bus(place_id) and not game.power.data.down.has(f) })
		out.append({ pts = [Vector2(b.end.x - 150, b.position.y), Vector2(b.end.x - 150, TRAY - 26 + i * 50), Vector2(11000, TRAY - 26 + i * 50)], colour = colour, on = game.power.feed_up(f), feed = f })
	return out

static func bend(pts: Array, r := 70.0) -> PackedVector2Array: ## a line with round corners
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size() - 1):
		var q := minf(r, minf(pts[i].distance_to(pts[i - 1]), pts[i].distance_to(pts[i + 1])) / 2)
		var u: Vector2 = pts[i] + (pts[i - 1] - pts[i]).normalized() * q
		var v: Vector2 = pts[i] + (pts[i + 1] - pts[i]).normalized() * q
		for s in 7: out.append(u.lerp(pts[i], s / 6.0).lerp((pts[i] as Vector2).lerp(v, s / 6.0), s / 6.0))
	out.append(pts[-1])
	return out

func _draw_still(p: Pen) -> void:
	if not place(): return
	for w: Dictionary in _pipes():
		var line := bend(w.pts)
		var under := PackedVector2Array()
		for q in line: under.append(q + Vector2(10, 16))
		if p.shading: p.to.draw_polyline(under, Color(Look.c.shadow, 0.10), 34, true)
		p.to.draw_polyline(line, Look.shade(w.colour, -0.4), 34, true)
		p.to.draw_polyline(line, w.colour if w.on else Look.shade(w.colour, -0.28).lerp(Look.c.rail, 0.45), 26, true)
		var light := PackedVector2Array()
		for q in line: light.append(q - Vector2(5, 5))
		if p.shading: p.to.draw_polyline(light, Color(1, 1, 1, 0.22), 6, true)
		for i in range(1, w.pts.size()): # clips that hold the pipe to the wall
			var a: Vector2 = w.pts[i - 1]
			var b: Vector2 = w.pts[i]
			var n := int(minf(a.distance_to(b), 5000) / 420)
			for k in range(1, n + 1):
				var at := a + (b - a).normalized() * k * 420
				if at.y > 0: continue
				var flat := absf(b.x - a.x) > absf(b.y - a.y)
				p.rect(&"steel", Rect2(at - (Vector2(13, 26) if flat else Vector2(26, 13)), Vector2(26, 52) if flat else Vector2(52, 26)), Look.c.metal, 6, 2)
	_draw_meter(p)
	_draw_board(p)
	for f: String in feeds(): _draw_cabinet(p, f)
	for g: String in engines(): _draw_engine(p, g)
	if App.selected and game.supply.knows(App.selected) and place_of(App.selected).size.x > 0: p.outline(place_of(App.selected).grow(6 * p.px), Look.c.accent, 3 * p.px, 34)

func _draw_meter(p: Pen) -> void:
	var r := METER
	p.rect(&"enamel", r, Look.c.face, 26, 3, 34)
	for y: float in [r.position.y + 26, r.end.y - 26]: for x: float in [r.position.x + 26, r.end.x - 26]: MachineArt.screw(p, Vector2(x, y), Look.c.face)
	p.circle(Vector2(r.get_center().x, r.position.y + 160), 112, Look.shade(Look.c.face, -0.22))
	p.circle(Vector2(r.get_center().x, r.position.y + 160), 100, Look.c.tape)
	p.text("Grid", Vector2(r.get_center().x, r.end.y - 60), minf(_size(p, 50), 70), Look.ink_on(Look.c.face), 0, 600)

func _draw_board(p: Pen) -> void:
	var r := BOARD
	p.rect(&"enamel", r, Look.c.face, 22, 4, 46)
	p.rect(&"enamel", r.grow(-34), Look.shade(Look.c.face, -0.05), 12, -2)
	for y: float in [r.position.y + 120, r.end.y - 120]: p.rect(&"steel", Rect2(r.position.x - 9, y - 40, 20, 80), Look.c.metal, 6, 2) # hinges
	p.rect(&"glass", Rect2(r.position.x + 74, r.position.y + 74, r.size.x - 148, 190), Look.c.deep, 14, -2)
	for f: String in feeds():
		var l := lever(f)
		var colour: Color = Look.c.feed_b if f.ends_with("B") else Look.c.feed_a
		var gauge := Vector2(l.get_center().x, r.position.y + 440)
		p.circle(gauge, 112, Look.shade(Look.c.face, -0.3))
		p.circle(gauge, 102, Look.c.tape)
		for i in 11:
			var a := PI * 1.25 + i / 10.0 * PI * 0.5 * 1.0
			a = PI + PI * 0.12 + i / 10.0 * PI * 0.76
			var out := Vector2.from_angle(a)
			p.line(gauge + Vector2(0, 28) + out * 104, gauge + Vector2(0, 28) + out * (84 if i % 5 == 0 else 92), Look.c.hot if i >= 9 else Look.c.tape_ink, 6 if i % 5 == 0 else 3)
		p.text("kW", gauge + Vector2(0, 62), 34, Look.c.tape_ink, 0, 600)
		p.rect(&"plastic", l.grow(16), Look.shade(Look.c.face, -0.16), 16, 1)
		p.rect(&"hole", Rect2(l.get_center().x - 13, l.position.y + 14, 26, l.size.y - 28), Look.c.hole, 13)
		p.rect(&"plastic", Rect2(l.get_center().x - 80, l.end.y + 26, 160, 50), colour, 10, 1)
		p.text("Feed " + f.get_slice(":", 1), Vector2(l.get_center().x, l.end.y + 51), minf(_size(p, 34, 10), 44), Color.WHITE, 0, 700)

func _ghost(p: Pen, r: Rect2, words: String) -> void: ## a marked space on the floor where something fits
	var c := Color(Look.c.soft, 0.55)
	var w := maxf(5, 1.6 * p.px)
	var d := 46.0
	for i in int(r.size.x / d / 2) + 1:
		var x := r.position.x + i * d * 2
		for y: float in [r.position.y, r.end.y]: p.line(Vector2(x, y), Vector2(minf(x + d, r.end.x), y), c, w)
	for i in int(r.size.y / d / 2) + 1:
		var y := r.position.y + i * d * 2
		for x: float in [r.position.x, r.end.x]: p.line(Vector2(x, y), Vector2(x, minf(y + d, r.end.y)), c, w)
	p.line(r.get_center() - Vector2(52, 40), r.get_center() + Vector2(52, -40), Look.c.accent, 14)
	p.line(r.get_center() - Vector2(0, 92), r.get_center() + Vector2(0, 12), Look.c.accent, 14)
	p.text(words, r.get_center() + Vector2(0, 90), _size(p, 54), Look.c.soft, 0, 550, r.size.x - 30)

## A cabinet with trays of batteries behind a glass door, and the electronics above them.
func _draw_cabinet(p: Pen, f: String) -> void:
	var r := box_of(f)
	var b := game.supply.feed(f)
	var colour: Color = Look.c.feed_b if f.ends_with("B") else Look.c.feed_a
	if b.kw <= 0.0:
		_ghost(p, r, "Batteries")
		var a := Vector2(r.position.x + 150, r.position.y) # without batteries the pipe goes straight on
		p.to.draw_polyline(bend([a, a + Vector2(0, 60), Vector2(r.end.x - 150, a.y + 60), Vector2(r.end.x - 150, a.y)], 60), Look.shade(colour, -0.4), 34, true)
		p.to.draw_polyline(bend([a, a + Vector2(0, 60), Vector2(r.end.x - 150, a.y + 60), Vector2(r.end.x - 150, a.y)], 60), colour, 26, true)
		return
	for x: float in [r.position.x + 60, r.end.x - 110]: p.rect(&"rubber", Rect2(x, r.end.y - 24, 50, 24), Look.c.hole, 6)
	r.size.y -= 20
	p.rect(&"enamel", r, Look.c.face, 18, 4, 40)
	p.rect(&"enamel", Rect2(r.position + Vector2(0, 0), Vector2(r.size.x, 16)), colour, 8)
	p.rect(&"glass", Rect2(r.position + Vector2(50, 60), Vector2(r.size.x - 100, 170)), Look.c.deep, 14, -2)
	p.text("Feed " + f.get_slice(":", 1), Vector2(r.get_center().x, r.position.y + 285), minf(_size(p, 46), 62), Look.ink_on(Look.c.face), 0, 650)
	var door := Rect2(r.position + Vector2(42, 340), Vector2(r.size.x - 84, r.size.y - 480))
	p.rect(&"glass", door, Look.c.deep, 12, -3)
	var trays := clampi(1 + game.rules.battery_kw.filter(func(k: Variant) -> bool: return float(k) > 0.0 and float(k) <= b.kw).size(), 2, 5)
	var h := (door.size.y - 40) / 5
	for i in 5:
		var t := Rect2(door.position + Vector2(20, 20 + (4 - i) * h), Vector2(door.size.x - 40, h - 14))
		p.rect(&"steel", Rect2(t.position.x, t.end.y - 6, t.size.x, 12), Look.c.rail, 3)
		if i >= trays: continue
		for k in 4:
			var w := t.size.x / 4
			var q := Rect2(t.position + Vector2(k * w + 5, 22), Vector2(w - 10, h - 42))
			var body: Color = Look.c.bay if b.health > 0.5 else Look.c.bay.lerp(Look.c.hot, 0.25)
			p.rect(&"plastic", q, body, 8, 2)
			p.rect(&"plastic", Rect2(q.position + Vector2(8, 26), Vector2(q.size.x - 16, 20)), colour, 4)
			for s: float in [0.26, 0.74]: p.rect(&"steel", Rect2(q.position + Vector2(q.size.x * s - 8, -8), Vector2(16, 12)), Look.c.brass, 3)
			if k < 3: p.line(q.position + Vector2(q.size.x * 0.74, -5), q.position + Vector2(q.size.x * 1.26 + 10, -5), Look.c.hole, 7)
	if p.shading: # light on the glass
		p.shape(PackedVector2Array([door.position + Vector2(door.size.x * 0.62, 6), door.position + Vector2(door.size.x * 0.84, 6), door.position + Vector2(door.size.x * 0.4, door.size.y - 6), door.position + Vector2(door.size.x * 0.18, door.size.y - 6)]), Color(1, 1, 1, 0.05))
	p.rect(&"steel", Rect2(door.end.x + 8, door.get_center().y - 60, 16, 120), Look.c.metal, 8, 2)
	p.vents(Rect2(r.position + Vector2(70, r.size.y - 100), Vector2(r.size.x - 140, 60)), 30)

## A generator in its housing: louvres, control panel, tank underneath, exhaust.
func _draw_engine(p: Pen, id: String) -> void:
	var r := box_of(id)
	if id.ends_with(":new"): _ghost(p, r, "Generator"); return
	var i := id.get_slice(":", 1).to_int()
	var g: Dictionary = game.supply.generators(place_id)[i]
	var body: Color = Look.c.engine
	var x := r.position.x
	var y := r.position.y
	if not upright(): # exhaust pipe along the wall and out
		var pipe := bend([Vector2(x + 190, y + 60), Vector2(x + 190, y - 760), Vector2(x + 60, y - 760)], 90)
		p.to.draw_polyline(pipe, Look.shade(Look.c.rail, -0.35), 74, true)
		p.to.draw_polyline(pipe, Look.c.metal, 62, true)
		p.to.draw_polyline(pipe, Color(1, 1, 1, 0.2), 14, true)
		p.circle(Vector2(x + 50, y - 760), 66, Look.shade(Look.c.metal, -0.2))
		p.circle(Vector2(x + 50, y - 760), 44, Look.c.hole)
	else:
		p.rect(&"steel", Rect2(x + 150, y - 70, 80, 120), Look.c.metal, 14, 3)
		p.rect(&"steel", Rect2(x + 136, y - 84, 108, 26), Look.shade(Look.c.metal, -0.2), 12, 2)
	p.rect(&"rubber", Rect2(x + 70, r.end.y - 34, r.size.x - 140, 30), Look.c.hole, 8, 0, 30)
	for q: float in [x + 90, r.end.x - 190]: p.rect(&"rubber", Rect2(q, r.end.y - 34, 100, 34), Look.c.hole, 6)
	p.rect(&"steel", Rect2(x + 10, r.end.y - 190, r.size.x - 20, 160), Look.c.bay, 14, 3) # the tank is the base
	p.rect(&"enamel", Rect2(x, y, r.size.x, r.size.y - 180), body, 34, 5, 30)
	p.rect(&"enamel", Rect2(x + 20, y + 16, r.size.x - 40, 44), Look.shade(body, 0.12), 20)
	for k in 9: # louvres, each with its own shade
		var l := Rect2(x + 70, y + 120 + k * 54, 420, 30)
		p.rect(&"hole", l, Look.shade(body, -0.55), 10)
		p.rect(&"enamel", Rect2(l.position, Vector2(l.size.x, 14)), Look.shade(body, 0.1), 7)
	p.rect(&"enamel", Rect2(x + 530, y + 110, 290, 500), Look.shade(body, -0.1), 14, -2) # a door
	p.rect(&"steel", Rect2(x + 780, y + 320, 20, 90), Look.c.metal, 8, 2)
	p.rect(&"plastic", Rect2(x + 860, y + 110, 310, 330), Look.c.rubber, 16, 3)
	p.rect(&"glass", Rect2(x + 885, y + 135, 260, 120), Look.c.deep, 8, -2)
	p.text(str(i + 1), Vector2(x + 675, y + 220), 150, Color(Look.shade(body, 0.45), 0.9), 0, 700)
	p.text("%d kW" % roundi(g.kw), Vector2(x + 1015, y + 520), minf(_size(p, 60), 84), Look.ink_on(body), 0, 650)

func _draw_moving(p: Pen) -> void:
	if not place(): return
	for w: Dictionary in _pipes(): if w.on: _dashes(p, bend(w.pts), w.colour)
	var s := game.supply
	var up := s.bus(place_id)
	var kw := 0.0
	for f: String in feeds(): kw += game.power.feed_watts(f) / 1000.0
	var all: float = kw * (1.0 + game.rules.cooling_power) if s.grid_up(place_id) else 0.0
	# the disc in the meter turns with what it counts
	var m := Vector2(METER.get_center().x, METER.position.y + 160)
	p.text("%.1f" % all, m - Vector2(0, 30), 74, Look.c.tape_ink, 0, 650)
	p.text("kW", m + Vector2(0, 32), 40, Look.c.tape_ink, 0, 550)
	p.rect(&"steel", Rect2(m.x - 62, m.y + 62, 124, 10), Look.c.metal, 5)
	var turn := fposmod(time * (0.15 + all * 0.35), 1.0) if all > 0.0 and not Player.get_set("calm") else 0.2
	p.rect(&"steel", Rect2(m.x - 62 + turn * 108, m.y + 62, 16, 10), Look.c.hot, 4)
	# the board
	var screen := Rect2(BOARD.position + Vector2(74, 74), Vector2(BOARD.size.x - 148, 190))
	var word := "From the grid" if s.grid_up(place_id) else "Generators" if up else "Batteries" if feeds().any(game.power.feed_up) else "No power"
	var tint: Color = Look.c.live if s.grid_up(place_id) else Look.c.warn
	p.text(word, Vector2(screen.get_center().x, screen.position.y + 62), minf(_size(p, 52, 11), 60), tint, 0, 600, screen.size.x - 40)
	p.text("%.1f kW" % kw, Vector2(screen.get_center().x, screen.position.y + 136), minf(_size(p, 62), 74), Look.c.screen_ink, 0, 650)
	for f: String in feeds():
		var l := lever(f)
		var gauge := Vector2(l.get_center().x, BOARD.position.y + 468)
		var most := maxf(1.0, _gauge_most(f))
		var t := clampf(game.power.feed_watts(f) / 1000.0 / most, 0, 1.05)
		var shake := 0.004 * sin(time * 17) if t > 0.02 and not Player.get_set("calm") else 0.0
		p.line(gauge, gauge + Vector2.from_angle(PI * 1.12 + (t + shake) * PI * 0.76) * 88, Look.c.hot, 7)
		p.circle(gauge, 13, Look.c.rubber)
		var h := Vector2(l.get_center().x, lerpf(l.end.y - 42, l.position.y + 42, _lever(f).x))
		p.rect(&"plastic", Rect2(h - Vector2(56, 24), Vector2(112, 48)), Look.c.rubber, 14, 4, 14)
		p.rect(&"plastic", Rect2(h - Vector2(40, 5), Vector2(80, 10)), Look.c.live if game.power.feed_up(f) else Look.c.warn, 5)
	for f: String in feeds(): _cabinet_screen(p, f)
	for i in s.generators(place_id).size(): _engine_panel(p, i)

## The gauge ends at what the racks here may take together.
func _gauge_most(f: String) -> float:
	var n := 0.0
	for r: Dictionary in game.room.racks_in(place_id):
		for d: Dictionary in game.devices(): if d.rack == r.id and game.gear.is_strip(d) and game.power.feed_of(d) == f: n += game.power.limit(d) / 1000.0
	return ceilf(n)

func _dashes(p: Pen, line: PackedVector2Array, colour: Color) -> void:
	var seen := Rect2(App.stage.to_mm(Vector2.ZERO), get_viewport_rect().size * p.px).grow(100)
	var to_next := 220.0 - fposmod(_flow, 220.0)
	for i in range(1, line.size()):
		var a := line[i - 1]
		var gone := a.distance_to(line[i])
		var way := (line[i] - a).normalized()
		var at := to_next
		while at < gone:
			var q := a + way * at
			if seen.has_point(q): p.line(q - way * 24, q + way * 24, Look.shade(colour, 0.75), 9)
			at += 220
			if at > 12000: break
		to_next = at - gone

func _cabinet_screen(p: Pen, f: String) -> void:
	var b := game.supply.feed(f)
	if b.kw <= 0.0: return
	var r := Rect2(box_of(f).position + Vector2(50, 60), Vector2(CABINET.x - 100, 170))
	var using := not game.supply.bus(place_id) or game.supply.short(place_id) > 0.0
	var tint: Color = Look.c.warn if b.bad or using or b.health < 0.5 else Look.c.live
	var bar := Rect2(r.position + Vector2(28, 112), Vector2(r.size.x - 56, 30))
	p.rect(&"glass", bar, Color(1, 1, 1, 0.13), 10)
	if b.batt > 0.01: p.rect(&"glass", Rect2(bar.position, Vector2(maxf(20, bar.size.x * b.batt), 30)), tint, 10)
	var left := game.supply.seconds_left(f)
	p.text("Broken" if b.bad else "%d s left" % roundi(left) if using and is_finite(left) and b.batt > 0.0 else "Empty" if b.batt <= 0.0 else "%d%%" % roundi(b.batt * 100), Vector2(r.get_center().x, r.position.y + 58), minf(_size(p, 68), 80), Look.c.screen_ink, 0, 650, r.size.x - 30)

func _engine_panel(p: Pen, i: int) -> void:
	var r := box_of("%s:%d" % [place_id, i])
	var g: Dictionary = game.supply.generators(place_id)[i]
	var shake := Vector2(sin(time * 91), cos(time * 83)) * 2.5 if g.state in ["on", "crank"] and not Player.get_set("calm") else Vector2.ZERO
	p.push(r.position + shake)
	var tint: Color = Look.c.warn if g.bad or g.state == "stuck" or g.fuel <= 0.0 else Look.c.live if g.state == "on" else Look.c.off
	p.text({ idle = "Ready", crank = "Starting", on = "Running", stuck = "Failed" }[g.state] if not g.bad else "Broken", Vector2(1015, 195), minf(_size(p, 58, 11), 70), Look.c.screen_ink, 0, 600, 250)
	p.lamp(Vector2(905, 300), 15, tint, 0.55 + 0.45 * sin(time * 7) if g.state == "crank" else 1.0)
	p.text("Fuel", Vector2(940, 300), minf(_size(p, 40, 9), 52), Look.c.screen_ink, -1, 550)
	p.rect(&"glass", Rect2(885, 345, 260, 34), Color(1, 1, 1, 0.13), 10)
	if g.fuel > 0.01: p.rect(&"glass", Rect2(885, 345, maxf(20, 260 * g.fuel), 34), Look.c.warn if g.fuel < 0.25 else Look.c.carrier, 10)
	if g.state == "on" and not Player.get_set("calm"): # warm air above the exhaust
		for k in 5:
			var t := fposmod(time * 0.5 + k / 5.0, 1.0)
			var at := Vector2(190, -110 - t * 300) if upright() else Vector2(10 - t * 260, -760 - t * 90)
			p.circle(at + Vector2(sin(t * 9 + k) * 18, 0), 26 + t * 46, Color(Look.c.soft, 0.16 * (1 - t)))
	p.pop()
