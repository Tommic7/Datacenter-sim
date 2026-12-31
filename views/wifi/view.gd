class_name WifiView extends View
## The storey around a room from above, with its walls, access points and everybody on Wi-Fi. The waves are the real sum of
## distance and walls. Drag an access point or a person and see who hears whom.

const M := 1000.0
const MOST := 8 ## transmitters that are drawn

var room_id := ""
var cover := false
var _floor: Layer
var _top: Layer
var _sheet: ColorRect
var _maps: Array[SubViewport] = []
var _key := ""
var _held := {}
var _last := 0.0
var time := 0.0

func title() -> String: return "Wi-Fi"
func order() -> int: return 31
func in_dock() -> bool: return false
func tools() -> Array:
	return [{ id = "map", label = "Network map", icon = "network", run = func() -> void: App.go("network") },
		{ id = "cover", label = "Show waves" if cover else "Show coverage", icon = "wifi", run = func() -> void: cover = not cover; _tune(); App.view_changed.emit() }]

func _wifi() -> WirelessPart: return game.part("wireless")

func _ready() -> void:
	_floor = add_layer(_draw_floor, -10)
	_sheet = ColorRect.new()
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.z_index = -5
	_sheet.material = ShaderMaterial.new()
	_sheet.material.shader = load("res://views/wifi/waves.gdshader")
	add_child(_sheet)
	for i in 2:
		var v := SubViewport.new()
		v.transparent_bg = true
		v.disable_3d = true
		v.use_hdr_2d = true # finer steps, so soft edges have no stripes
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var r := ColorRect.new()
		r.material = ShaderMaterial.new()
		r.material.shader = load("res://views/wifi/field.gdshader")
		v.add_child(r)
		add_child(v)
		_maps.append(v)
		_sheet.material.set_shader_parameter(["near", "far"][i], v.get_texture())
	_top = add_layer(_draw_top, 0)
	game.changed.connect(func(_w: String) -> void: if visible: _tune(); redraw())
	game.happened.connect(func(what: String, info: Dictionary) -> void:
		if what == "delivered" and _wifi().is_ap(game.device(info.device)): _arrived.call_deferred(info.device))
	App.selected_changed.connect(func() -> void: _top.queue_redraw())
	Player.setting_changed.connect(func(_n: String) -> void: _key = ""; if visible: _tune())

func _arrived(id: String) -> void: # an access point goes to a ceiling, not to the trolley
	App.go("wifi", { room = _wifi().place(id).get("room", "") })
	App.select(id)
	App.say("It hangs on the ceiling. Drag it where you want it.")

func enter(where: Dictionary) -> void:
	room_id = where.get("room", room_id)
	if not game.room.get_room(room_id): room_id = game.room.get_room().get("id", "")
	_key = ""
	_tune()
	redraw()
func home() -> Rect2:
	var s := _wifi().storey(room_id)
	return Rect2(-450, -450, s.w * M + 900, s.h * M + 900)
func bounds() -> Rect2: return home().grow(500)
func zooms() -> Vector2: return Vector2(0.02, 0.6)

## What can be tapped and dragged here: access points and people.
func _things() -> Dictionary: # id -> centre in mm
	var out := {}
	for d: Dictionary in _wifi().aps() : if _wifi().place(d.id).room == room_id: out[d.id] = Vector2(d.floor.x, d.floor.y) * M
	for id: String in _wifi().data.clients: if _wifi().place(id).room == room_id: out[id] = Vector2(_wifi().data.clients[id].x, _wifi().data.clients[id].y) * M
	return out
func pick(p: Vector2, reach: float) -> String:
	var best := ""
	var far := 330.0 + reach
	var all := _things()
	for id: String in all: if all[id].distance_to(p) < far: far = all[id].distance_to(p); best = id
	if best: return best
	for r: Dictionary in game.room.racks_in(room_id): if Rect2(game.room.box(r).position * M, game.room.box(r).size * M).has_point(p): return r.id
	return ""
func place_of(id: String) -> Rect2:
	var all := _things()
	return Rect2(all[id] - Vector2(300, 300), Vector2(600, 600)) if all.has(id) else Rect2()
func bring(id: String) -> bool:
	if not _wifi().is_ap(game.device(id)) and not _wifi().data.clients.has(id): return false
	var at := _wifi().place(id)
	if not at: return false
	if at.room != room_id: room_id = at.room; _key = ""; _tune(); redraw()
	return true

func grab(p: Vector2, reach: float) -> bool:
	var id := pick(p, reach)
	if not _things().has(id): return false
	_held = { id = id, by = _things()[id] - p } # not chosen yet: a card that opens moves the floor away from under the finger
	return true
func drag(p: Vector2) -> void:
	_held.at = p + _held.by
	if time - _last < 0.07: return
	_last = time
	_wifi().move(_held.id, _held.at.x / M, _held.at.y / M)
func drop(p: Vector2) -> void:
	if p.is_finite() and _held.has("at"): _wifi().move(_held.id, _held.at.x / M, _held.at.y / M)
	var id: String = _held.id
	_held = {}
	game.end_group()
	App.select(id)

func _process(dt: float) -> void:
	time += dt
	if not Player.get_set("calm"): _sheet.material.set_shader_parameter("beat", fposmod(time * 0.55, 1.0))
	if _wifi().ether.list and int(time * 5) != int((time - dt) * 5): _tune()

# ---------- the waves ----------

## Everything that transmits here: { at, dbm at one metre, mhz, colour, wifi }
func _senders() -> Array:
	var out := []
	for d: Dictionary in _wifi().aps():
		if _wifi().place(d.id).room != room_id or not game.power.running(d): continue
		var s := _wifi().settings(d.id)
		out.append({ at = Vector2(d.floor.x, d.floor.y), dbm = s.pw + Wifi.GAIN - Wifi.path_loss(Wifi.BAND[s.band].mhz, 1.0), mhz = Wifi.BAND[s.band].mhz, wifi = true, band = s.band })
	if room_id == _wifi()._home(_wifi().ether_room): for e: Dictionary in _wifi().ether.list.values(): if e.on:
		out.append({ at = Vector2(e.x, e.y), dbm = e.pw - Wifi.path_loss(e.mhz, 1.0), mhz = e.mhz, wifi = false, band = 0 })
	return out.slice(0, MOST)
static func colour_of(band: int) -> Color: return Look.c.copper if band == 5 else Look.c.carrier if band == 2 else Look.c.warn

func _tune() -> void:
	var s := _wifi().storey(room_id)
	var list := _senders()
	var walls: Array = _wifi().walls(room_id).slice(0, 96)
	var key := str(list, walls, cover, Look.night)
	if key == _key: return
	_key = key
	var size := Vector2(s.w, s.h)
	_sheet.size = size * M
	_sheet.visible = not list.is_empty()
	var at := []
	var colours := []
	for i in MOST:
		var e: Dictionary = list[i] if i < list.size() else {}
		at.append(Vector4(e.at.x, e.at.y, clampf(3000.0 / e.mhz, 0.4, 3.0), 1.0 if e.wifi else 0.0) if e else Vector4(0, 0, 1, 0)) # crests ten times further apart than real ones, or nobody would see them
		var c := colour_of(e.get("band", 0))
		colours.append(Vector4(c.r, c.g, c.b, 1))
	for v: Array in [["size", size], ["at", at], ["colour", colours], ["count", list.size()], ["cover", cover], ["good", Look.c.live], ["poor", Look.c.warn]]: _sheet.material.set_shader_parameter(v[0], v[1])
	var lines := walls.map(func(w: Array) -> Vector4: return Vector4(w[0], w[1], w[2], w[3]))
	while lines.size() < 96: lines.append(Vector4.ZERO)
	var px := minf(48, 1100 / maxf(s.w, s.h))
	for n in 2:
		var mine := list.slice(n * 4, n * 4 + 4)
		var from := range(4).map(func(i: int) -> Vector4: return Vector4(mine[i].at.x, mine[i].at.y, mine[i].dbm, 1) if i < mine.size() else Vector4.ZERO)
		var loss := range(96).map(func(w: int) -> Vector4:
			var out := Vector4.ZERO
			if w < walls.size(): for i in mine.size(): out[i] = Wifi.WALL[walls[w][4]][mine[i].band] if mine[i].wifi else Ether.wall_loss(walls[w][4], mine[i].mhz)
			return out)
		_maps[n].size = Vector2i(size * px)
		var r: ColorRect = _maps[n].get_child(0)
		r.size = _maps[n].size
		for v: Array in [["size", size], ["from", from], ["walls", lines], ["loss", loss], ["count", walls.size()]]: r.material.set_shader_parameter(v[0], v[1])
		_maps[n].render_target_update_mode = SubViewport.UPDATE_ONCE

# ---------- drawing ----------

func _draw_floor(p: Pen) -> void:
	var s := _wifi().storey(room_id)
	p.rect(&"enamel", Rect2(-200, -200, s.w * M + 400, s.h * M + 400), Look.shade(Look.c.room_wall, -0.1), 60, 0, 90)
	p.rect(&"floor", Rect2(0, 0, s.w * M, s.h * M), Look.c.room_floor)
	for r: Array in s.rooms: if r[0] != s.rooms[0][0]: p.rect(&"floor", Rect2(r[1] * M, r[2] * M, r[3] * M, r[4] * M), Look.shade(Look.c.room_floor, 0.05 if Look.night else -0.035))

const THICK := { conc = 200.0, brick = 200.0, dry = 110.0, glass = 70.0 }
func _draw_top(p: Pen) -> void:
	var s := _wifi().storey(room_id)
	var room: RoomView = App.stage.views.room
	var place := game.room.get_room(room_id)
	var was := room.room_id
	room.room_id = room_id
	if place: for sort in room.kinds_of_things: for t: Dictionary in sort.list.call(place): sort.draw.call(p, t.id, Rect2(t.box.position * M, t.box.size * M))
	room.room_id = was
	for w: Array in s.walls:
		var a := Vector2(w[0], w[1]) * M
		var b := Vector2(w[2], w[3]) * M
		var h: float = THICK[w[4]] / 2
		var r := Rect2(a, Vector2.ZERO).expand(b).grow(h)
		var colour: Color = { conc = Look.c.room_wall, brick = Look.shade(Look.c.room_wall, -0.14), dry = Look.shade(Look.c.room_wall, 0.3), glass = Color("#9fc6e6") }[w[4]]
		p.rect(&"glass" if w[4] == "glass" else &"enamel", r, colour, 0 if w[4] != "glass" else 30)
	for d: Array in s.doors: # a leaf that stands open, and the arc it swings along
		var hinge := Vector2(d[0], d[1]) * M
		var long: float = minf(d[2], 1.0) * M
		var arc := PackedVector2Array()
		for i in 25: arc.append(hinge + Vector2(cos(i * PI / 48), sin(i * PI / 48) * d[3]) * long)
		p.to.draw_polyline(arc, Color(Look.c.soft, 0.45), maxf(16, p.px), true)
		p.path(PackedVector2Array([hinge, hinge + Vector2(0, d[3] * long)]), Look.shade(Look.c.room_wall, -0.2), 45)
	for r: Array in s.rooms: p.text(r[0], Vector2(r[1] * M + 170, (r[2] + r[4]) * M - 210), 200, Look.c.soft, -1, 600, r[3] * M - 300)
	var air := _wifi().air()
	var all := _things()
	for id: String in all: if air.get(id, {}): # who is on which access point
		var to: Vector2 = all.get(air[id].ap, Vector2.INF)
		if not to.is_finite(): continue
		var n := int(all[id].distance_to(to) / 190)
		for i in range(2, n - 1): p.circle(all[id].lerp(to, i / float(n)), 26, Color(Look.c.accent, 0.75))
	for id: String in all:
		if id == App.selected: p.circle(all[id], 400, Color(Look.c.accent, 0.22)); p.outline(Rect2(all[id] - Vector2.ONE * 400, Vector2.ONE * 800), Look.c.accent, maxf(30, 3 * p.px), 400)
		if game.device(id):
			NetworkView.draw_puck(p, all[id], 260, game.power.running(game.device(id)))
			_tag(p, game.device(id).name, all[id] + Vector2(0, 500), Look.c.ink)
		else:
			var c: Dictionary = _wifi().data.clients[id]
			NetworkView.draw_person(p, c.kind, all[id], 520)
			_tag(p, "%s, %d Mb/s" % [c.name, roundi(air[id].rate)] if air.get(id) else "%s, no signal" % c.name, all[id] + Vector2(0, 500), Look.c.ink if air.get(id) else Look.c.warn_ink)
func _tag(p: Pen, text: String, at: Vector2, ink: Color) -> void:
	var size := clampf(13 * p.px, 130, 330)
	var w := Pen.width(text, size, 600) + size
	p.rect(&"plastic", Rect2(at - Vector2(w / 2, size * 0.75), Vector2(w, size * 1.5)), Color(Look.c.panel, 0.93), size * 0.5)
	p.text(text, at, size, ink, 0, 600)
