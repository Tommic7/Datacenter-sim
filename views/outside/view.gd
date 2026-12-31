class_name OutsideView extends View
## Outside the building: panels on the roof, turbines on the hill, a wheel in the stream, night batteries by the wall, and the homes down the road.
## The light follows the clock of the game. Zero is the ground under the middle of the building; up is negative.
## Ids: "p1:sun", "p1:wind", "p1:water", "p1:store", "p1:homes".

const WALL := Rect2(-1010, -720, 1500, 720)
const ROOF := Rect2(-1110, -1190, 1700, 480)
const HOUSES := Rect2(-1980, -640, 700, 300)
const WHEEL := Vector2(1130, 250)
const FRAME := Rect2(-2020, -2060, 3860, 2720)

var place_id := ""
var time := 0.0
var _turned := [0.0, 0.0, 0.0] # turbine, turbine, wheel
var _sky: Layer
var _land: Layer
var _live: Layer
var _hour := -1

func title() -> String: return "Outside"
func icon() -> String: return "sun"
func order() -> int: return 31
func in_dock() -> bool: return false

func _ready() -> void:
	_sky = add_layer(_draw_sky, -20)
	_land = add_layer(_draw_land, -10)
	_live = add_layer(_draw_live, 0, true)
	game.changed.connect(func(_w: String) -> void: if visible: redraw())
	App.selected_changed.connect(func() -> void: _land.queue_redraw())

func place() -> Dictionary:
	if not game.room.data.rooms.has(place_id): place_id = App.stage.views.power.place().get("id", "")
	return game.room.data.rooms.get(place_id, {})
func enter(where: Dictionary) -> void:
	place_id = where.get("room", place_id)
	place()
	redraw()
func home() -> Rect2: return FRAME
func bounds() -> Rect2: return FRAME
func zooms() -> Vector2: return Vector2(0.1, 1.6)

func id_of(sort: String) -> String: return "%s:%s" % [place_id, sort]
func fits(sort: String) -> bool: return game.green.most(id_of(sort)) > 0
func box_of(sort: String) -> Rect2:
	match sort:
		"sun": return ROOF
		"wind": return Rect2(820, -1890, 960, 1500)
		"water": return Rect2(WHEEL - Vector2(330, 330), Vector2(660, 580))
		"store": return Rect2(530, -420, 60 + 150 * maxi(1, mini(4, game.green.most(id_of("store")))), 420)
		"homes": return HOUSES
	return Rect2()
func place_of(id: String) -> Rect2: return box_of(id.get_slice(":", 1)) if game.green.knows(id) else Rect2()
func bring(id: String) -> bool:
	if not game.green.knows(id): return false
	place_id = id.get_slice(":", 0)
	redraw()
	return true
func pick(p: Vector2, reach: float) -> String:
	for sort: String in ["store", "water", "wind", "homes", "sun"]: if fits(sort) and box_of(sort).grow(minf(reach, 60)).has_point(p): return id_of(sort)
	return ""
func tools() -> Array: return [{ id = "in", label = "Power room", icon = "power", run = func() -> void: App.go("power", { room = place_id }) }]

func _process(dt: float) -> void:
	time += dt
	if int(game.state.hours * 4) != _hour: # the sun moves
		_hour = int(game.state.hours * 4)
		_sky.queue_redraw()
		_land.queue_redraw()
	if Player.get_set("calm") or game.state.speed <= 0: return
	var w := game.green.wind()
	for i in 2: _turned[i] += dt * (0.4 + w * 3.4) * (1.0 + i * 0.07)
	_turned[2] += dt * 0.9

# ---------- light ----------

func dark() -> float: return 1.0 - smoothstep(0.0, 0.32, GreenPart.daylight(game.green.hour()) + (0.12 if game.green.hour() > 5.4 and game.green.hour() < 18.6 else 0.0))
## A colour as it looks at this hour.
func lit(c: Color) -> Color: return c.lerp((Look.c.night_sky as Color).darkened(0.25), dark() * 0.62)
func _dusk() -> float:
	var h := game.green.hour()
	return clampf(maxf(exp(-pow((h - 6.2) / 1.1, 2)), exp(-pow((h - 18.0) / 1.2, 2))), 0, 1)

func _slope(p: Pen, top: float, bottom: float, a: Color, b: Color) -> void:
	p.to.draw_polygon(PackedVector2Array([Vector2(-9000, top), Vector2(9000, top), Vector2(9000, bottom), Vector2(-9000, bottom)]), PackedColorArray([a, a, b, b]))

static func ridge(x: float) -> float: return -430 - 190 * exp(-pow((x - 1300) / 760, 2)) - 70 * exp(-pow((x + 1650) / 560, 2)) + 26 * sin(x / 410)

func _draw_sky(p: Pen) -> void:
	var d := dark()
	var cloud := game.green.cloud()
	var top: Color = (Look.c.sky as Color).lerp(Look.c.night_sky, d)
	var low: Color = (Look.c.sky_low as Color).lerp((Look.c.night_sky as Color).lightened(0.12), d).lerp(Look.c.dusk, _dusk() * 0.75)
	p.to.draw_rect(Rect2(-9000, -9000, 18000, 7000), top)
	_slope(p, -2000, -300, top, low)
	if d > 0.5: for i in 60:
		var at := Vector2(-2600 + MachineArt.dice(i) * 5200, -2000 + MachineArt.dice(i + 71) * 1300)
		p.circle(at, 3.0 + MachineArt.dice(i + 9) * 3.5, Color(Look.c.moon, (d - 0.5) * 1.5 * (0.4 + MachineArt.dice(i + 33) * 0.6)))
	var h := game.green.hour()
	var t := (h - 6.0) / 12.0
	if t > -0.06 and t < 1.06: _orb(p, Vector2(lerpf(-1900, 1700, t), -420 - sin(t * PI) * 1330), 96, Look.c.sun, 1.0 - cloud * 0.5)
	else:
		var n := fposmod(h - 18.0, 24.0) / 12.0
		_orb(p, Vector2(lerpf(-1900, 1700, n), -420 - sin(n * PI) * 1330), 68, Look.c.moon, 0.7)
	for i in 5: # soft clouds, as many as there are
		var a := clampf(cloud * 7 - i, 0, 1)
		if a > 0: _cloud(p, Vector2(-2300 + fposmod(i * 1130 + game.state.hours * 46, 4700), -1780 + MachineArt.dice(i + 5) * 560), 1.0 + MachineArt.dice(i) * 0.7, Color(Color.WHITE.lerp(top, 0.25 + d * 0.6), 0.8 * a))

static var _light: GradientTexture2D
static func _glow() -> Texture2D:
	if _light == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.22))
		_light = GradientTexture2D.new()
		_light.gradient = g
		_light.width = 256
		_light.height = 256
		_light.fill = GradientTexture2D.FILL_RADIAL
		_light.fill_from = Vector2(0.5, 0.5)
		_light.fill_to = Vector2(1, 0.5)
	return _light
func _orb(p: Pen, at: Vector2, r: float, colour: Color, strength: float) -> void:
	if p.shading: p.to.draw_texture_rect(_glow(), Rect2(at - Vector2.ONE * r * 4, Vector2.ONE * r * 8), false, Color(colour, 0.5 * strength))
	p.circle(at, r, colour)
func _cloud(p: Pen, at: Vector2, s: float, colour: Color) -> void:
	var pts := PackedVector2Array() # one outline, so the puffs do not show through each other
	var puffs := [[-190.0, -14.0, 62.0], [-95.0, -62.0, 92.0], [30.0, -84.0, 112.0], [150.0, -40.0, 82.0], [225.0, -8.0, 52.0]]
	for i in 61:
		var x := lerpf(-250, 276, i / 60.0)
		var y := 0.0
		for q: Array in puffs: if absf(x - q[0]) < q[2]: y = minf(y, q[1] - sqrt(q[2] * q[2] - (x - q[0]) * (x - q[0])) * 0.72)
		pts.append(at + Vector2(x, minf(y, -2)) * s)
	for i in 9: pts.append(at + (Vector2(258, 0) + Vector2.from_angle(i / 8.0 * PI / 2) * 18) * s)
	for i in 9: pts.append(at + (Vector2(-232, 0) + Vector2.from_angle(PI / 2 + i / 8.0 * PI / 2) * 18) * s)
	p.shape(pts, colour)

# ---------- land ----------

func _draw_land(p: Pen) -> void:
	if not place(): return
	var hill := PackedVector2Array()
	for i in 121: hill.append(Vector2(lerpf(-4500, 4500, i / 120.0), ridge(lerpf(-4500, 4500, i / 120.0))))
	hill.append(Vector2(4500, 300)); hill.append(Vector2(-4500, 300))
	p.shape(hill, lit(Look.c.hill))
	var front := PackedVector2Array()
	for i in 81:
		var x := lerpf(-4500, 4500, i / 80.0)
		front.append(Vector2(x, -36 - 26 * sin(x / 700 + 0.6)))
	front.append(Vector2(4500, 6000)); front.append(Vector2(-4500, 6000))
	p.shape(front, lit(Look.c.grass))
	for t: Vector3 in [Vector3(-1180, -330, 1.0), Vector3(640, -420, 0.8), Vector3(-2160, -400, 1.2), Vector3(1960, -330, 1.0)]: _tree(p, Vector2(t.x, t.y + 80), t.z)
	_houses(p)
	_stream(p)
	_building(p)
	_panels(p)
	_store(p)
	if fits("wind"):
		for i in mini(2, game.green.most(id_of("wind"))): if i < game.green.count(id_of("wind")): _tower(p, _hub(i))
		if game.green.count(id_of("wind")) == 0: _spot(p, Vector2(1130, ridge(1130) - 330), "Wind turbine")
	if fits("water") and game.green.count(id_of("water")) == 0: _spot(p, WHEEL + Vector2(0, -110), "Water wheel")
	if game.green.knows(App.selected): p.outline(place_of(App.selected).grow(6 * p.px), Look.c.accent, 3 * p.px, 40)

func _spot(p: Pen, at: Vector2, words: String) -> void: ## something fits here: a small sign
	var size := maxf(58, 12.5 * p.px)
	var w := Pen.width(words, size, 600) + size * 2.6
	p.rect(&"plastic", Rect2(at - Vector2(w / 2, size), Vector2(w, size * 2)), Look.c.panel, size, 0, 26)
	var x := at.x - w / 2 + size * 1.15
	p.line(Vector2(x - size * 0.34, at.y), Vector2(x + size * 0.34, at.y), Look.c.accent, size * 0.16)
	p.line(Vector2(x, at.y - size * 0.34), Vector2(x, at.y + size * 0.34), Look.c.accent, size * 0.16)
	p.text(words, Vector2(x + size * 0.75, at.y), size, Look.c.ink, -1, 600)

func _tree(p: Pen, at: Vector2, s: float) -> void:
	p.rect(&"wall", Rect2(at + Vector2(-9, -60) * s, Vector2(18, 90) * s), lit((Look.c.roof as Color).lerp(Look.c.hill, 0.3)), 6)
	var leaf := lit((Look.c.hill as Color).darkened(0.24))
	for q: Vector3 in [Vector3(0, -170, 92), Vector3(-58, -112, 66), Vector3(58, -108, 70)]: p.circle(at + Vector2(q.x, q.y) * s, q.z * s, leaf)
	p.circle(at + Vector2(-22, -196) * s, 50 * s, leaf.lightened(0.08))

func _houses(p: Pen) -> void:
	if not fits("homes"): return
	var warm := game.green.count(id_of("homes")) > 0
	if warm: # the pipe that brings the heat
		var pipe := PowerView.bend([Vector2(WALL.position.x + 30, -110), Vector2(-1230, -110), Vector2(-1330, -300), Vector2(-1900, -330)], 90)
		p.to.draw_polyline(pipe, lit((Look.c.hot as Color).darkened(0.4)), 34, true)
		p.to.draw_polyline(pipe, lit(Look.c.hot), 24, true)
	for i in 3:
		var x := -1960.0 + i * 232
		var y := ridge(x) + 66 + i * 12
		var h := 190.0 + (i % 2) * 34
		p.rect(&"wall", Rect2(x, y - h, 180, h), lit((Look.c.brick as Color).lerp([Look.c.dusk, Look.c.sky, Look.c.hill][i], 0.28)), 4)
		p.shape(PackedVector2Array([Vector2(x - 20, y - h + 4), Vector2(x + 90, y - h - 104), Vector2(x + 200, y - h + 4)]), lit((Look.c.roof as Color).lerp(Look.c.hot, 0.16 * i)))
		for w in 2: # windows: warm when they get heat, lit when it is dark
			var r := Rect2(x + 28 + w * 74, y - h + 40, 50, 56)
			p.rect(&"glass", r, (Look.c.window as Color) if dark() > 0.45 or warm else lit((Look.c.panel_glass as Color).lightened(0.35)), 5)
			p.line(r.position + Vector2(25, 0), r.position + Vector2(25, 56), lit(Look.c.brick), 5)
		p.rect(&"wall", Rect2(x + 68, y - 74, 44, 74), lit((Look.c.roof as Color).darkened(0.2)), 5)
	if not warm: _spot(p, Vector2(-1625, -760), "Heat for homes")

static func _flow(t: float) -> Vector2: return Vector2(lerpf(2600, -2600, t), 330 + 150 * t + 44 * sin(t * 9)) ## the middle of the stream
func _stream(p: Pen) -> void:
	var bank := PackedVector2Array()
	var water := PackedVector2Array()
	for side in 2:
		for i in 121:
			var t := i / 120.0 if side == 0 else 1.0 - i / 120.0
			var mid := _flow(t * 3 - 1)
			var half := 82.0 + 50 * clampf(t * 3 - 1, 0, 1)
			bank.append(mid + Vector2(0, -half - 20 if side == 0 else half + 16))
			water.append(mid + Vector2(0, -half if side == 0 else half))
	p.shape(bank, lit((Look.c.grass as Color).darkened(0.18)))
	p.shape(water, lit(Look.c.stream))

func _building(p: Pen) -> void:
	var r := WALL
	p.rect(&"wall", Rect2(r.position + Vector2(20, r.size.y - 14), Vector2(r.size.x - 40, 34)), Color(Look.c.shadow, 0.16), 14)
	p.rect(&"wall", r, lit(Look.c.brick), 6, 1)
	p.rect(&"wall", Rect2(r.position.x, r.end.y - 70, r.size.x, 70), lit((Look.c.brick as Color).darkened(0.16)), 4)
	for i in 6: p.line(Vector2(r.position.x, r.position.y + 96 * (i + 1)), Vector2(r.end.x, r.position.y + 96 * (i + 1)), lit((Look.c.brick as Color).darkened(0.07)), 4)
	var small: bool = place().get("sort", "") == "closet"
	for i in 4: # windows; the server room glows
		var w := Rect2(r.position.x + 110 + i * 250, r.position.y + 150, 170, 220)
		p.rect(&"wall", w.grow(16), lit((Look.c.brick as Color).lightened(0.22)), 6, 1)
		var on := (i == 1 if small else i in [1, 2])
		p.rect(&"glass", w, (Look.c.live as Color).lerp(Look.c.deep, 0.9 - 0.12 * dark()) if on else lit((Look.c.panel_glass as Color).lightened(0.2)), 4)
		if on: _racks_inside(p, w)
		elif p.shading: p.shape(PackedVector2Array([w.position + Vector2(92, 0), w.position + Vector2(138, 0), w.position + Vector2(58, 220), w.position + Vector2(12, 220)]), Color(1, 1, 1, 0.07))
		p.line(w.position + Vector2(85, 0), w.position + Vector2(85, 220), lit((Look.c.brick as Color).lightened(0.22)), 9)
	var door := Rect2(r.end.x - 330, r.end.y - 400, 210, 400)
	p.rect(&"wall", door.grow(14), lit((Look.c.brick as Color).lightened(0.22)), 6)
	p.rect(&"enamel", door, lit(Look.c.frame), 6, 2)
	p.rect(&"glass", Rect2(door.position + Vector2(36, 40), Vector2(138, 130)), lit((Look.c.panel_glass as Color).lightened(0.2)), 6)
	p.rect(&"steel", Rect2(door.end.x - 40, door.get_center().y + 10, 14, 64), lit(Look.c.metal), 6, 1)
	p.shape(PackedVector2Array([Vector2(ROOF.position.x, ROOF.end.y), Vector2(ROOF.position.x + 130, ROOF.position.y), Vector2(ROOF.end.x - 130, ROOF.position.y), Vector2(ROOF.end.x, ROOF.end.y)]), lit(Look.c.roof))
	for i in 8:
		var t := i / 8.0
		p.line(Vector2(lerpf(ROOF.position.x + 130, ROOF.position.x, t), lerpf(ROOF.position.y, ROOF.end.y, t)), Vector2(lerpf(ROOF.end.x - 130, ROOF.end.x, t), lerpf(ROOF.position.y, ROOF.end.y, t)), lit((Look.c.roof as Color).darkened(0.12)), 4)
	p.rect(&"steel", Rect2(ROOF.position.x - 14, ROOF.end.y - 10, ROOF.size.x + 28, 28), lit(Look.c.metal), 12, 2)

func _racks_inside(p: Pen, w: Rect2) -> void: ## two racks behind the glass, with their lights
	for side in 2:
		var r := Rect2(w.position + Vector2(14 + side * 84, 24), Vector2(58, 196))
		p.rect(&"enamel", r, lit(Look.c.frame), 4)
		for k in 9:
			p.rect(&"plastic", Rect2(r.position + Vector2(5, 7 + k * 21), Vector2(48, 15)), lit(Look.c.dark_face), 2)
			if MachineArt.dice(k + side * 11) > 0.25: p.circle(r.position + Vector2(45, 14.5 + k * 21), 3.2, Look.c.live)

## A point on the roof: u and v from 0 to 1.
static func on_roof(u: float, v: float) -> Vector2:
	var inset := lerpf(130, 0, v)
	return Vector2(lerpf(ROOF.position.x + inset, ROOF.end.x - inset, u), lerpf(ROOF.position.y, ROOF.end.y, v))

func _panels(p: Pen) -> void:
	var n := game.green.count(id_of("sun"))
	var most := maxi(12, game.green.most(id_of("sun")))
	var across := ceili(most / 2.0)
	for i in n: # each row is four panels, dark glass with thin silver lines
		var c := i % across
		var row := i / across
		for k in 4:
			var u0 := 0.03 + (c + (k % 2) * 0.47 + 0.03) / across * 0.94
			var u1 := u0 + 0.44 / across * 0.94
			var v0 := 0.09 + row * 0.44 + (k / 2) * 0.2
			var v1 := v0 + 0.185
			var q := PackedVector2Array([on_roof(u0, v0), on_roof(u1, v0), on_roof(u1, v1), on_roof(u0, v1)])
			p.shape(q, lit(Look.c.panel_glass))
			var bright := GreenPart.daylight(game.green.hour()) * (1 - game.green.cloud())
			if p.shading: p.shape(PackedVector2Array([q[0].lerp(q[1], 0.5), q[1], q[1].lerp(q[2], 0.55)]), Color(1, 1, 1, 0.06 + 0.16 * bright))
			for m: float in [0.333, 0.667]: p.line(q[0].lerp(q[1], m), q[3].lerp(q[2], m), lit((Look.c.panel_glass as Color).lightened(0.3)), 2)
			p.line(q[0].lerp(q[3], 0.5), q[1].lerp(q[2], 0.5), lit((Look.c.panel_glass as Color).lightened(0.3)), 2)
			q.append(q[0])
			p.to.draw_polyline(q, lit(Look.c.metal), 5, true)
	if n == 0: _spot(p, ROOF.get_center(), "Solar panels")

func _store(p: Pen) -> void:
	var n := game.green.count(id_of("store"))
	if n == 0: _spot(p, Vector2(850, -120), "Night battery"); return
	for i in n:
		var r := Rect2(545 + i * 150, -400, 136, 390)
		p.rect(&"enamel", r, lit(Look.c.face), 16, 3, 16)
		p.vents(Rect2(r.position + Vector2(24, 300), Vector2(88, 50)), 18)
		p.rect(&"glass", Rect2(r.position + Vector2(48, 40), Vector2(40, 220)), Look.c.deep, 12)

func _hub(i: int) -> Vector2: return Vector2(1130 + i * 400, -1480 + i * 130)
func _tower(p: Pen, hub: Vector2) -> void:
	var foot := ridge(hub.x) + 24
	p.shape(PackedVector2Array([hub + Vector2(-11, 0), hub + Vector2(11, 0), Vector2(hub.x + 26, foot), Vector2(hub.x - 26, foot)]), lit(Look.c.face))
	p.shape(PackedVector2Array([hub + Vector2(3, 0), hub + Vector2(11, 0), Vector2(hub.x + 26, foot), Vector2(hub.x + 8, foot)]), lit((Look.c.face as Color).darkened(0.13)))
	p.rect(&"enamel", Rect2(hub + Vector2(-20, -24), Vector2(62, 46)), lit(Look.c.face), 20, 2)

# ---------- what moves ----------

func _draw_live(p: Pen) -> void:
	if not place(): return
	var calm: bool = Player.get_set("calm")
	for i in game.green.count(id_of("wind")):
		if i > 1: break
		var hub := _hub(i)
		for b in 3:
			var way := Vector2.from_angle(_turned[i] + b * TAU / 3 + i)
			var side := way.orthogonal()
			p.shape(PackedVector2Array([hub + side * 9, hub + way * 70 + side * 24, hub + way * 380 + side * 3, hub + way * 384 - side * 3, hub + way * 60 - side * 7, hub - side * 9]), lit(Look.c.face))
			p.line(hub + way * 66 + side * 22, hub + way * 380 + side * 2, lit((Look.c.face as Color).darkened(0.18)), 4)
		p.circle(hub, 22, lit(Look.c.metal))
	for i in 14: # ripples run down the stream
		var t := fposmod(i / 14.0 + (0.0 if calm else time * 0.035), 1.0)
		var mid := _flow(t) + Vector2(0, (MachineArt.dice(i) - 0.5) * 110)
		var way := Vector2(-5200, 150 + 396 * cos(t * 9)).normalized()
		p.line(mid - way * 60, mid + way * 60, Color(lit((Look.c.stream as Color).lightened(0.45)), 0.75 * sin(PI * t)), 9)
	if game.green.count(id_of("water")): _wheel(p)
	var x := game.green.place(place_id)
	if x.store: # one bar over all the cabinets
		var full: float = x.kwh / game.green.most_kwh(place_id)
		for i: int in x.store:
			var part := clampf(full * x.store - i, 0, 1)
			var r := Rect2(545 + i * 150 + 54, -354, 28, 208)
			if part > 0.02: p.rect(&"glass", Rect2(r.position.x, r.end.y - r.size.y * part, r.size.x, r.size.y * part), Look.c.live, 8)
	if x.homes and not calm: # the warmth rises from the chimneys
		for i in 3: for k in 3:
			var t := fposmod(time * 0.22 + k / 3.0 + i * 0.13, 1.0)
			p.circle(Vector2(-1840 + i * 232 + sin(t * 6 + i) * 14, ridge(-1840 + i * 232) - 270 - t * 210), 16 + t * 34, Color(Look.c.moon, 0.13 * sin(t * PI)))

func _wheel(p: Pen) -> void:
	var at := WHEEL - Vector2(0, 30)
	var wood := lit((Look.c.roof as Color).lerp(Look.c.dusk, 0.35))
	p.rect(&"wall", Rect2(at.x + 60, at.y - 210, 190, 250), lit(Look.c.brick), 6, 1) # the small house with the generator
	p.shape(PackedVector2Array([at + Vector2(40, -206), at + Vector2(155, -300), at + Vector2(270, -206)]), lit(Look.c.roof))
	var a: float = -_turned[2]
	for ring: float in [190.0, 150.0]: p.to.draw_arc(at, ring, 0, TAU, 72, wood, 15, true)
	for i in 12:
		var way := Vector2.from_angle(a + i * TAU / 12)
		p.line(at, at + way * 190, wood.darkened(0.12), 8)
		p.line(at + way * 150 - way.orthogonal() * 4, at + way * 214 - way.orthogonal() * 16, wood.lightened(0.1), 17)
	p.circle(at, 26, lit(Look.c.metal))
	var drops := 0 if Player.get_set("calm") else 7
	for i in drops: # splashes where it dips into the water
		var t := fposmod(time * 1.3 + i / 7.0, 1.0)
		p.circle(at + Vector2(-60 + i * 22 - t * 60, 196 - sin(t * PI) * 46), 7 * (1 - t) + 2, Color(lit((Look.c.stream as Color).lightened(0.6)), 0.9 * (1 - t)))
