class_name LabView extends RoomView
## The Lab: the room from above, with gadgets on the floor and wires between them. Only while playing in the sandbox.
## Racks, water, magnets and loose robots are here too, because they work on the gadgets.

var _wires: Layer
var _gadgets: Layer
var _pulled := {} # a wire on its way: { a, to, at }
var _moved := "" # the gadget in the hand
var _offset := Vector2.ZERO
var _waves: Layer
var _turned := "" # the gadget whose antenna is in the hand
var _reach := {} # emitter id -> { key, rays }: how strong it is all around, worked out once
var _sound: AudioStreamPlayer
var lab: LabPart:
	get: return game.part("lab")

func title() -> String: return "Lab"
func icon() -> String: return "lab"
func order() -> int: return 7
func in_dock() -> bool: return game.state.mode == "sandbox"

func _ready() -> void:
	super()
	_waves = add_layer(_draw_waves, 6, true)
	_wires = add_layer(_draw_wires, 7, true)
	_gadgets = add_layer(_draw_gadgets, 8, true)
	_sound = AudioStreamPlayer.new()
	add_child(_sound)
	game.happened.connect(func(what: String, info: Dictionary) -> void: if what == "lab_sound" and visible: _play(info.bytes))

func tools() -> Array:
	return [{ id = "add", label = "Add a gadget", icon = "plus", run = func() -> void: App.open_sheet("" if App.sheet == "gadgets" else "gadgets") }]

# ---------- where things are ----------

func all() -> Array: return lab.data.things.values().filter(func(g: Dictionary) -> bool: return g.room == room().get("id", "") or not g.room)
## A gadget is as wide as looks right in this room, so a closet is as easy to work in as a hall.
func wide() -> float: return clampf(room().get("w", 7.2) * M / 7.6, 300, 950)
func box_of(g: Dictionary) -> Rect2:
	if g.kind == "wall":
		var e := LabRadio.ends(g)
		return Rect2(e[0] * M, Vector2.ZERO).expand(e[1] * M).grow(75)
	var size := Vector2(wide(), wide() * 0.72)
	return Rect2(Vector2(g.x, g.y) * M - size / 2, size)
func out_of(g: Dictionary) -> Vector2: var b := box_of(g); return Vector2(b.end.x, b.get_center().y)
func into(g: Dictionary) -> Vector2: var b := box_of(g); return Vector2(b.position.x, b.get_center().y)

func curve(a: Vector2, b: Vector2) -> PackedVector2Array:
	var far := a.distance_to(b)
	var side := clampf(absf(b.x - a.x) * 0.5, wide() * 0.35, wide() * 1.6) if b.x > a.x else wide() * 0.9
	var sag := minf(far * 0.07, wide() * 0.25)
	var out := PackedVector2Array()
	for i in 33: out.append(a.bezier_interpolate(a + Vector2(side, sag), b + Vector2(-side, sag), b, i / 32.0))
	return out
func line_of(w: Dictionary) -> PackedVector2Array: return curve(out_of(lab.thing(w.a)), into(lab.thing(w.b)))

func gadget_at(p: Vector2, reach := 0.0) -> Dictionary:
	var here := all()
	here.reverse()
	for grow: float in [0.0, reach]: for g: Dictionary in here: if box_of(g).grow(grow).has_point(p): return g
	return {}
func pick(p: Vector2, reach: float) -> String:
	var g := gadget_at(p)
	if g: return g.id
	for w: Dictionary in lab.data.wires.values():
		if not g_here(w.a): continue
		var line := line_of(w)
		for i in line.size() - 1: if Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1]).distance_to(p) < reach + 20: return w.id
	g = gadget_at(p, reach)
	return g.id if g else super(p, reach)
func g_here(id: String) -> bool: return lab.thing(id) and lab.thing(id).room in ["", room().get("id", "")]

func place_of(id: String) -> Rect2:
	if lab.thing(id): return box_of(lab.thing(id))
	if lab.data.wires.has(id): return Rect2(out_of(lab.thing(lab.data.wires[id].a)), Vector2.ZERO).expand(into(lab.thing(lab.data.wires[id].b))).grow(40)
	return super(id)
func bring(id: String) -> bool:
	if not in_dock(): return false
	var g := lab.thing(lab.data.wires[id].a if lab.data.wires.has(id) else id)
	if not g: return false
	if g.room: room_id = g.room; redraw()
	return true

## A place for a new gadget: where the player is looking, beside what is there.
func free_place() -> Vector2:
	var mid: Vector2 = App.stage.to_mm(App.stage.free.get_center()) if visible else Vector2(room().w, room().h) * M / 2
	var step := Vector2(wide() * 1.25, wide() * 0.95)
	var end := Vector2(room().w, room().h) * M - Vector2(wide(), wide() * 0.72) / 2
	for ring in 8:
		for x in range(-ring, ring + 1): for y in range(-ring, ring + 1):
			if maxi(absi(x), absi(y)) != ring: continue
			var at := (mid + Vector2(x, y) * step).clamp(Vector2(wide(), wide() * 0.72) / 2, end)
			var here := Rect2(at - step * 0.45, step * 0.9)
			var clear := all().all(func(g: Dictionary) -> bool: return not here.intersects(box_of(g)))
			for i in 9: if pick(here.position + here.size * Vector2(i % 3, i / 3) / 2.0, 0): clear = false # not on a rack either
			if clear: return at / M
	return mid / M

# ---------- hands ----------

func aims(g: Dictionary) -> bool: return g.kind == "sat" or g.p.get("beam", 0) > 0
func handle(g: Dictionary) -> Vector2: return Vector2(g.x, g.y) * M + Vector2.UP.rotated(deg_to_rad(g.p.aim)) * wide() * 1.05

func tap(p: Vector2, reach: float) -> void:
	var g := gadget_at(p, reach)
	if g and lab.gadgets[g.kind].has("act") and (App.selected == g.id or LabArt.knob_at(box_of(g)).distance_to(p) < maxf(wide() * 0.08, reach * 0.5)):
		lab.act(g.id)
		App.felt.emit("tick", g.id, 1.0)
		return
	super(p, reach)

func grab(p: Vector2, reach: float) -> bool:
	for g: Dictionary in all():
		if aims(g) and handle(g).distance_to(p) < maxf(wide() * 0.22, minf(reach, wide() * 0.4)): _turned = g.id; return true
	for g: Dictionary in all():
		if lab.gadgets[g.kind].sends and out_of(g).distance_to(p) < maxf(wide() * 0.13, minf(reach, wide() * 0.3)):
			_pulled = { a = g.id, to = "", at = p }
			App.select("")
			return true
	var g := gadget_at(p, reach)
	if not g: return super(p, reach)
	_moved = g.id
	_offset = p / M - Vector2(g.x, g.y)
	App.select("")
	return true
func drag(p: Vector2) -> void:
	if _turned:
		var g := lab.thing(_turned)
		lab.change(g.id, "aim", posmod(roundi(rad_to_deg((p / M - Vector2(g.x, g.y)).angle()) + 90), 360))
	elif _pulled:
		var g := gadget_at(p, wide() * 0.2)
		_pulled.to = g.id if g and not lab.cannot_wire(_pulled.a, g.id) else ""
		_pulled.at = p
	elif _moved: lab.move(_moved, p / M - _offset)
	else: super(p)
func drop(p: Vector2) -> void:
	if _turned:
		_turned = ""
		game.end_group()
	elif _pulled:
		var w := _pulled
		_pulled = {}
		if not p.is_finite(): return
		if w.to: App.did(lab.wire(w.a, w.to))
		elif gadget_at(p): App.say(lab.cannot_wire(w.a, gadget_at(p).id))
		else: # let go over the floor: choose what comes there, already joined
			App.stage.set_meta("lab_joins", { a = w.a, at = p / M })
			App.open_sheet("gadgets")
	elif _moved:
		_moved = ""
		game.end_group()
	else: super(p)

# ---------- drawing ----------

func _wire(p: Pen, line: PackedVector2Array, colour: Color) -> void:
	var d := wide() * 0.034
	p.path(line, Look.shade(colour, -0.3), maxf(d, 2.4 * p.px))
	p.path(line, colour, maxf(d * 0.72, 1.6 * p.px))
	if d / p.px > 5: p.to.draw_polyline(_shift(line, Vector2(0, -d * 0.16)), Color(1, 1, 1, 0.28), d * 0.14, true)
static func _shift(line: PackedVector2Array, by: Vector2) -> PackedVector2Array: return Transform2D(0, by) * line

func _draw_wires(p: Pen) -> void:
	for w: Dictionary in lab.data.wires.values():
		if not g_here(w.a): continue
		var line := line_of(w)
		if w.id == App.selected: p.path(line, Color(Look.c.accent, 0.5), wide() * 0.034 + 9 * p.px)
		_wire(p, line, Look.c.copper)
	if _pulled: _wire(p, curve(out_of(lab.thing(_pulled.a)), into(lab.thing(_pulled.to)) if _pulled.to else _pulled.at), Look.c.accent)
	for f in lab.flying: # what travels along it, by sort
		var w: Dictionary = lab.data.wires.get(f.wire, {})
		if not w or not g_here(w.a): continue
		var line := line_of(w)
		var k: float = clampf(f.k, 0, 1) * (line.size() - 1)
		var at := line[int(k)].lerp(line[mini(int(k) + 1, line.size() - 1)], k - int(k))
		var c: Color = { picture = Look.c.warn, tune = Look.c.accent }.get(f.m.type, Look.c.live)
		var r := wide() * (0.045 + 0.012 * minf(4, log(1 + f.m.bytes.size()) / 1.6)) # longer messages are a little larger
		p.lamp(at, r, c)
		p.circle(at - Vector2.ONE * r * 0.3, r * 0.28, Color(1, 1, 1, 0.65))

## Waves run out from everything that transmits. Each ring is as clear as the signal really is there: weaker with distance,
## dimmer behind a wall, and gone where an antenna does not point.
const RAYS := 90
func _draw_waves(p: Pen) -> void:
	if not in_dock(): return
	var here: Array = lab.radio.air(room().get("id", "")).list.values()
	for e: Dictionary in here:
		if not e.on: continue
		var rays := _rays(e)
		var sender := lab.thing(e.id.trim_prefix("lab "))
		var c: Color = Look.c.live if sender and sender.kind == "tx" else Look.c.warn if sender and sender.kind == "oven" else Look.c.feed_b
		var ground := -168.0 + 10.0 * Wifi.log10(e.width * 1e6)
		var gap := clampf(300.0 / e.mhz * 1.6, 0.28, 0.75) # longer waves for lower frequencies, not to scale
		var far := maxf(room().w, room().h) * 1.25
		var r := fposmod(lab.clock * 1.6, gap) + 0.2
		while r < far:
			var line := PackedVector2Array()
			var colours := PackedColorArray()
			var any := false
			for i in RAYS + 1:
				var ray: Dictionary = rays[i % RAYS]
				var level: float = ray.start - 22.0 * Wifi.log10(maxf(0.5, r))
				for w: Vector2 in ray.walls: if w.x < r: level -= w.y
				var a := clampf((level - ground) / 90.0, 0.0, 1.0) * clampf((far - r) / far * 1.6, 0, 1)
				if a > 0.02: any = true
				line.append((Vector2(e.x, e.y) + ray.way * r) * M)
				colours.append(Color(c, a * 0.75))
			if any: p.to.draw_polyline_colors(line, colours, maxf(16, 1.6 * p.px), true)
			r += gap
func _rays(e: Dictionary) -> Array:
	var walls: Array = game.part("wireless").walls(room().get("id", ""))
	var key := [e.x, e.y, e.mhz, e.pw, e.get("aim", 0), e.get("beam", 0), walls.hash()]
	if _reach.has(e.id) and _reach[e.id].key == key: return _reach[e.id].rays
	var at := Vector2(e.x, e.y)
	var rays := []
	for i in RAYS:
		var way := Vector2.RIGHT.rotated(TAU * i / RAYS)
		var ray := { way = way, start = e.pw - Wifi.path_loss(e.mhz, 1.0), walls = [] }
		if e.get("beam", 0): ray.start += Ether.gain(e.beam, Ether.off_aim(e.aim, at, at + way))
		for w: Array in walls:
			var hit: Variant = Geometry2D.segment_intersects_segment(at, at + way * 40, Vector2(w[0], w[1]), Vector2(w[2], w[3]))
			if hit: ray.walls.append(Vector2(at.distance_to(hit), Ether.wall_loss(w[4], e.mhz)))
		rays.append(ray)
	_reach[e.id] = { key = key, rays = rays }
	return rays

func _draw_gadgets(p: Pen) -> void:
	if not in_dock(): return
	for g: Dictionary in all():
		var b := box_of(g)
		if g.kind == "wall":
			var e := LabRadio.ends(g)
			LabArt.wall(p, g.p.mat, e[0] * M, e[1] * M)
			if g.id == App.selected: p.outline(b.grow(4 * p.px), Look.c.accent, 3 * p.px, 30)
			continue
		if aims(g):
			var mid := b.get_center()
			LabArt.antenna(p, mid.lerp(handle(g), 0.45), g.p.aim, wide() * 0.24, g.kind == "sat" or g.p.beam < 30)
			var h := handle(g)
			if g.id in [App.selected, _turned] or p.px * 44 < wide() * 0.5:
				p.circle(h, wide() * 0.085, Color(Look.c.accent, 0.2))
				p.circle(h, wide() * 0.045, Look.c.accent)
		LabArt.gadget(p, lab, g, b, g.id == _moved)
		if g.id == App.selected or (_pulled and _pulled.to == g.id): p.outline(b.grow(4 * p.px), Look.c.accent, 3 * p.px, wide() * 0.09 + 4 * p.px)

## Plays the bytes as notes.
func _play(bytes: PackedByteArray) -> void:
	var loud: float = Player.get_set("sound")
	if loud <= 0: return
	const RATE := 22050
	const LONG := 3000
	var b := bytes.slice(0, 32)
	var pcm := PackedByteArray()
	pcm.resize(b.size() * LONG * 2)
	for i in b.size():
		var hz := LabArt.hertz(b[i])
		if hz <= 0: continue
		for k in LONG:
			var t := k / float(RATE)
			var v := (sin(TAU * hz * t) + 0.25 * sin(TAU * hz * 2 * t)) * minf(1, k / 120.0) * exp(-t * 16) * minf(1, (LONG - k) / 200.0)
			pcm.encode_s16((i * LONG + k) * 2, int(v * 9000 * loud))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = pcm
	_sound.stream = wav
	_sound.play()
