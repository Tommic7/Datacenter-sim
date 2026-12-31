class_name RoomView extends View
## One place seen from above. Racks and air handlers stand here, and so can anything another part adds with add_things().

const M := 1000.0 ## the rules count in metres, drawing in millimetres

## Something that can stand in a room. Another part can give a list of its own things:
## { list = func(room) -> [{ id, box }] in metres, free = func(id, box) -> bool, move = func(id, at) -> result, draw = func(pen, id, box_in_mm) }
var kinds_of_things: Array[Dictionary] = []
var room_id := ""
var _held := {}
var _plan: Layer
var _things: Layer

func title() -> String: return "Room"
func icon() -> String: return "room"
func order() -> int: return 10

func _ready() -> void:
	_plan = add_layer(_draw_plan, -10)
	add_layer(_draw_water, -1, true)
	_things = add_layer(_draw_things, 0)
	add_layer(func(p: Pen) -> void: HeatLayer.over_room(p, self, Time.get_ticks_msec() / 1000.0), 5, true)
	game.changed.connect(func(_w: String) -> void: if visible: redraw())
	App.selected_changed.connect(func() -> void: _things.queue_redraw())
	add_things({ # outlets on the duct above the racks: drag one to where the air is needed
		list = func(room: Dictionary) -> Array: return room.vents.keys().map(func(v: String) -> Dictionary: return { id = "%s:vent%s" % [room.id, v], box = Rect2(_cell(v) * RoomPart.TILE, Vector2.ONE * RoomPart.TILE) }),
		free = func(id: String, b: Rect2) -> bool: return id.ends_with("vent%s" % _key(b.position)) or not room().vents.has(_key(b.position)),
		move = func(id: String, at: Vector2) -> Dictionary: return game.air.move_outlet(room_id, Vector2i(_cell(id.get_slice("vent", 1))), Vector2i((at / RoomPart.TILE).round())),
		draw = _draw_outlet })
	add_things({
		list = func(room: Dictionary) -> Array: return game.room.racks_in(room.id).map(func(r: Dictionary) -> Dictionary: return { id = r.id, box = game.room.box(r) }),
		free = func(id: String, b: Rect2) -> bool: return game.room.is_free(b, id, room_id),
		move = func(id: String, at: Vector2) -> Dictionary: return game.room.move_rack(id, at),
		draw = _draw_rack })
	add_things({
		list = func(room: Dictionary) -> Array: return room.coolers.values().map(func(c: Dictionary) -> Dictionary: return { id = c.id, box = game.room.cooler_box(c) }),
		free = func(id: String, b: Rect2) -> bool: return game.room.is_free(b, id, room_id),
		move = func(id: String, at: Vector2) -> Dictionary: return game.room.move_cooler(id, at),
		draw = _draw_cooler })
	add_things({
		list = func(room: Dictionary) -> Array: return game.water.units_in(room.id).map(func(u: Dictionary) -> Dictionary: return { id = u.id, box = WaterPart.box(u) }),
		free = func(id: String, b: Rect2) -> bool: return game.room.is_free(b, id, room_id),
		move = func(id: String, at: Vector2) -> Dictionary: return game.water.move_unit(id, at),
		draw = func(p: Pen, id: String, b: Rect2) -> void: WaterArt.unit(p, game, game.water.unit(id), b) })

func add_things(sort: Dictionary) -> void:
	kinds_of_things.append(sort)
	if _things: _things.queue_redraw()

static func _cell(v: String) -> Vector2: return Vector2(v.get_slice(",", 0).to_float(), v.get_slice(",", 1).to_float())
static func _key(at: Vector2) -> String: return "%d,%d" % [roundi(at.x / RoomPart.TILE), roundi(at.y / RoomPart.TILE)]

func room() -> Dictionary:
	if not game.room.get_room(room_id): room_id = game.room.get_room().get("id", "")
	return game.room.get_room(room_id)

func enter(where: Dictionary) -> void:
	room_id = where.get("room", room_id)
	redraw()

func home() -> Rect2: return Rect2(-250, -250, room().w * M + 500, room().h * M + 500)
func bounds() -> Rect2: return home().grow(500)
func zooms() -> Vector2: return Vector2(0.03, 1.0)

func things() -> Array: ## [{ id, box, sort }], boxes in metres
	var out := []
	for s in kinds_of_things: for t: Dictionary in s.list.call(room()): out.append(t.merged({ sort = s }))
	return out

func pick(p: Vector2, reach: float) -> String:
	var all := things()
	all.reverse() # what is drawn last lies on top
	for grow: float in [0.0, reach]:
		for t: Dictionary in all: if Rect2(t.box.position * M, t.box.size * M).grow(grow).has_point(p): return t.id
	return ""
func place_of(id: String) -> Rect2:
	for t: Dictionary in things(): if t.id == id: return Rect2(t.box.position * M, t.box.size * M)
	return Rect2()
func bring(id: String) -> bool:
	for r: Dictionary in game.room.rooms():
		for s in kinds_of_things: for t: Dictionary in s.list.call(r): if t.id == id: room_id = r.id; redraw(); return true
	return false

func grab(p: Vector2, reach: float) -> bool:
	var id := pick(p, reach)
	for t: Dictionary in things(): if t.id == id:
		_held = t.merged({ offset = p / M - t.box.position, to = t.box.position })
		App.select("")
		return true
	return false
func drag(p: Vector2) -> void:
	_held.to = game.room.snap(p / M - _held.offset, _held.box.size, room_id)
	if ":vent" in _held.id: _held.to = (_held.to / RoomPart.TILE).round() * RoomPart.TILE
	_things.queue_redraw()
func drop(p: Vector2) -> void:
	var h := _held
	_held = {}
	if p.is_finite() and h.to != h.box.position: App.did(h.sort.move.call(h.id, h.to))
	redraw()

# ---------- drawing ----------

func _draw_plan(p: Pen) -> void:
	var r := room()
	if not r: return
	var size := Vector2(r.w, r.h) * M
	p.rect(&"wall", Rect2(-30000, -30000, 90000, 90000), Look.c.wall) # everything outside this room
	var wall := Color.from_string(r.paint.get("wall", ""), Look.c.room_wall)
	p.rect(&"enamel", Rect2(-120, -120, size.x + 240, size.y + 240), wall, 30, 0, 60)
	p.rect(&"floor", Rect2(Vector2.ZERO, size), Color.from_string(r.paint.get("floor", ""), Look.c.room_floor))
	var t := RoomPart.TILE * M
	for x in range(1, ceili(size.x / t)): p.line(Vector2(x * t, 0), Vector2(x * t, size.y), Look.c.line, 6)
	for y in range(1, ceili(size.y / t)): p.line(Vector2(0, y * t), Vector2(size.x, y * t), Look.c.line, 6)
	for v: String in r.vents: # the shadow of the duct that brings each outlet its air
		var c := _source(r, v)
		if c == Vector2.INF: continue
		var to := (_cell(v) + Vector2(0.5, 0.5)) * t
		p.to.draw_polyline(PowerView.bend([c, Vector2(c.x, to.y), to], 160), Look.shade(Look.c.metal, -0.16), 230, true)
		p.to.draw_polyline(PowerView.bend([c, Vector2(c.x, to.y), to], 160), Look.c.metal, 206, true)
	var d: Dictionary = r.door # the only door so far is in the bottom wall
	p.rect(&"floor", Rect2(d.x * M, size.y - 2, d.w * M, 124), Look.c.wall)
	p.line(Vector2(d.x * M, size.y + 60), Vector2(d.x * M + d.w * M, size.y + 60), Look.shade(wall, 0.4), 40)
	p.text(r.name, Vector2(0, -190), 130, Look.c.soft, -1, 600)

func _draw_things(p: Pen) -> void:
	if not room(): return
	for t: Dictionary in things():
		if _held.get("id") == t.id: continue
		t.sort.draw.call(p, t.id, Rect2(t.box.position * M, t.box.size * M))
		if t.id == App.selected: p.outline(Rect2(t.box.position * M, t.box.size * M).grow(5 * p.px), Look.c.accent, 3 * p.px, 40)
	if _held:
		var b := Rect2(_held.to * M, _held.box.size * M)
		var fine: bool = _held.sort.free.call(_held.id, Rect2(_held.to, _held.box.size))
		p.rect(&"enamel", b, Color.TRANSPARENT, 30, 0, 90)
		_held.sort.draw.call(p, _held.id, b)
		p.outline(b.grow(4 * p.px), Look.c.accent if fine else Look.c.warn, 4 * p.px, 40)

func _source(r: Dictionary, v: String) -> Vector2: ## the air handler an outlet hangs on, the middle of its lower edge in mm
	var best := Vector2.INF
	for c: Dictionary in r.coolers.values():
		var b := game.room.cooler_box(c)
		var q := Vector2(b.get_center().x, b.end.y - 0.1) * M
		if best == Vector2.INF or q.distance_to(_cell(v) * RoomPart.TILE * M) < best.distance_to(_cell(v) * RoomPart.TILE * M): best = q
	return best
func _draw_outlet(p: Pen, _id: String, b: Rect2) -> void:
	p.rect(&"steel", b.grow(-24), Look.shade(Look.c.metal, 0.35), 44, 3, 26)
	var at := b.get_center()
	for i in 4: # square rings that spread the air
		var q := Rect2(at, Vector2.ZERO).grow(226 - i * 54)
		p.rect(&"steel", q, Look.shade(Look.c.metal, -0.45 if i % 2 == 0 else 0.3), 26 - i * 4)
		p.rect(&"steel", q.grow(-15), Look.shade(Look.c.metal, 0.3), 20 - i * 3)
	p.rect(&"hole", Rect2(at, Vector2.ZERO).grow(34), Look.shade(Look.c.metal, -0.5), 8)

## Where a thing is now, also while it is being dragged.
func _corner(id: String, own: Vector2) -> Vector2: return _held.to if _held.get("id") == id else own
## The hoses from the nearest cooling unit to every rack that has water.
func _draw_water(p: Pen) -> void:
	if not room() or not game.water.data.hoses: return
	var units := game.water.units_in(room_id)
	if not units: return
	var warm := game.water.degrees(room_id)
	var time := Time.get_ticks_msec() / 1000.0 * 1.6 if game.water.flows(room_id) and not Player.get_set("calm") else 0.0
	for r: Dictionary in game.room.racks_in(room_id):
		if not game.water.data.hoses.has(r.id): continue
		var at := _corner(r.id, Vector2(r.x, r.y))
		var up: bool = r.facing == "up"
		var to := (at + Vector2(RoomPart.RACK.x / 2, RoomPart.RACK.y - 0.05 if up else 0.05)) * M
		var from := Vector2.INF
		for u: Dictionary in units:
			var q := (_corner(u.id, Vector2(u.x, u.y)) + Vector2(WaterPart.UNIT.x / 2, WaterPart.UNIT.y - 0.05)) * M
			if from == Vector2.INF or q.distance_to(to) < from.distance_to(to): from = q
		WaterArt.run(p, from, to, 1.0 if up else -1.0, WaterArt.colour(warm), WaterArt.colour(warm + 12), time)

func _draw_rack(p: Pen, id: String, b: Rect2) -> void:
	var r := game.rack(id)
	if game.water.is_bath(id): WaterArt.bath(p, game, r, b); return
	if game.water.data.doors.has(id): WaterArt.door(p, Rect2(b.position.x + 30, b.position.y - 70 if r.facing == "down" else b.end.y - 25, b.size.x - 60, 95), WaterArt.colour(game.water.degrees(room_id)))
	var colour := Look.paint(r, Look.c.frame)
	p.rect(&"enamel", b.grow(-15), colour, 30, 8, 40)
	var all := game.gear.in_rack(id).filter(func(d: Dictionary) -> bool: return game.power.inlets(d).size() > 0)
	var on := all.filter(game.power.running).size()
	var y := b.end.y - 90 if r.facing == "down" else b.position.y + 50
	p.rect(&"glass", Rect2(b.position.x + 70, y, b.size.x - 140, 40), Look.c.deep, 20) # the front, filled as far as the machines run
	if on: p.rect(&"glass", Rect2(b.position.x + 70, y, (b.size.x - 140) * on / all.size(), 40), Look.c.live, 20)
	p.text(r.name, b.get_center(), 130, Look.ink_on(colour), 0, 600, b.size.x - 100)

func _draw_cooler(p: Pen, id: String, b: Rect2) -> void:
	var c := game.room.cooler(id)
	var colour := Look.paint(c, Look.c.face)
	p.rect(&"enamel", b.grow(-15), colour, 40, 8, 40)
	p.vents(Rect2(b.position.x + 110, b.end.y - 230, b.size.x - 220, 130), 70)
	p.text("%d°C" % roundi(game.air.room(room_id)), Vector2(b.get_center().x, b.position.y + b.size.y * 0.36), 190, Look.ink_on(colour), 0, 600)

func tools() -> Array: return [HeatLayer.tool()]
