class_name PlugView extends View
## A port up close. Two ways of looking:
##   "try"    cut open from the side, with a plug to push in, pull out and turn over. { ref } is a real port of the player's,
##            and what happens there really happens. { known = "usb-c" } is one of the real connectors, to try out.
##   "shape", "pins", "extras"   the drawing board for an own port, seen from the front. { make = true }
## Ids: "plug/" is the whole thing, "corner/3" and "pin/5" are parts of the drawing.

const IN := PlugArt.DEPTH
const PUSH := 7.0 ## mm the hand goes on while the plug resists, just before the click

var def: Dictionary = PlugsPart.blank() ## what is being made
var step := "shape"
var ref := ""
var known := ""
var drawing := false ## the next stroke becomes the shape
var mirror := false
var _past: Array = []
var _still: Layer
var _live: Layer
var _over: Layer
# the plug in the hand
var _x := 20.0 ## its tip. 0 touches the face, -IN is all the way in
var _y := 6.0
var _turned := false
var _in := false
var _held := 0.0 ## how far the lock is turned
var _hand := Vector2.INF
var _from := Vector2.ZERO
var _rope: Rope
var _hint := ""
var _time := 0.0
var _out := {} ## the cable that was pulled out here
var _to := "" ## where a new cable would go
var _moving := -1
var _moving_pin := -1
var _edge := -1
var _stroke := PackedVector2Array()

func in_dock() -> bool: return false
func title() -> String: return "Port"
func order() -> int: return 45
func _ready() -> void:
	add_layer(_draw_back, -10)
	_still = add_layer(_draw_still, 0)
	_live = add_layer(_draw_live, 5)
	_over = add_layer(_draw_over, 9)
	game.changed.connect(func(_w: String) -> void: if visible: _look_again())

func enter(where: Dictionary) -> void:
	if where.has("ref"): ref = where.ref; known = ""; step = "try"
	elif where.has("known"): known = where.known; ref = ""; step = "try"
	elif where.get("make", false):
		ref = ""
		known = ""
		if where.has("def"): _remember(); def = PlugsPart.clean(where.def) if PlugsPart.clean(where.def) else def
		if step == "try" or where.has("def"): step = "shape"
	_reset()
	(func() -> void: if visible and not App.sheet: App.select("plug/")).call_deferred()
	redraw()
func leave() -> void:
	drawing = false
	if _out: # nobody loses a cable by looking away
		game.gear.replug(_out)
		_out = {}

## The connector on show.
func shown() -> Dictionary:
	if ref: return PlugsPart.def_of(game.gear.port(ref).get("type", "rj45"))
	return PlugsPart.KNOWN[known] if known else def
func making() -> bool: return ref == "" and known == ""
func trying() -> bool: return step == "try"

func home() -> Rect2:
	var d := shown()
	if trying():
		var tall := maxf(17.0, d.h / 2 + 11.0)
		return Rect2(-34, -tall, 96, tall * 2)
	return Rect2(-d.w / 2, -d.h / 2, d.w, d.h).grow(maxf(4.0, maxf(d.w, d.h) * 0.24))
func bounds() -> Rect2: return home().grow(30)
func zooms() -> Vector2: return Vector2(1.0, 90)
func place_of(id: String) -> Rect2:
	if id.begins_with("corner/") and id.get_slice("/", 1).to_int() < def.points.size(): return Rect2(PlugsPart.corners(def)[id.get_slice("/", 1).to_int()], Vector2.ZERO).grow(0.3)
	if id.begins_with("pin/") and id.get_slice("/", 1).to_int() < def.pins.size(): return Rect2(PlugsPart.contacts_at(def)[id.get_slice("/", 1).to_int()].at, Vector2.ZERO).grow(0.3)
	if id == "plug": return Rect2(_x + 17, _y - 4, 14, 8)
	return home()

func go_step(s: String) -> void:
	step = s
	drawing = false
	if trying(): _reset()
	App.select("plug/")
	redraw()
	App.stage.fit()
	App.selected_changed.emit()

func _reset() -> void:
	_hint = ""
	_hand = Vector2.INF
	_turned = false
	_in = false
	_x = 15.0
	_y = 5.0
	var c := game.gear.cable_at(ref) if ref else {}
	_to = game.gear.best_port(ref) if ref and not c else ""
	if c: _in = true; _x = -IN; _y = 0.0
	_held = 1.0 if _in else 0.0
	_rope = Rope.new(_tail(), _anchor(), 1.04, 10)
func _look_again() -> void:
	if ref and not game.gear.port(ref): ref = ""; App.go("rack"); return
	if ref and not _out and _hand == Vector2.INF and _in != not game.gear.cable_at(ref).is_empty(): _reset()
	redraw()
func _tail() -> Vector2: return Vector2(_x + PlugArt.TAIL, _y)
func _anchor() -> Vector2: return Vector2(130, 18)
func has_plug() -> bool: return ref == "" or _in or not _out.is_empty() or _to != "" ## an empty port with nowhere to go has nothing to plug in
func cable_colour() -> Color:
	var c: Dictionary = _out if _out else game.gear.cable_at(ref) if ref else {}
	if c: return Look.cable(game, c)
	if ref and _to: return Look.cable(game, { type = Catalog.cable_for(game.gear.port(ref).type, game.gear.port(_to).type), a = ref, b = _to })
	return Look.c.copper if shown().pins.any(func(p: Dictionary) -> bool: return p.job == "data") else Look.c.fibre if shown().pins.any(func(p: Dictionary) -> bool: return p.job == "glass") else Look.c.feed_a
func works() -> bool: ## does the light burn
	if not _in or _held < 0.9 and shown().lock in ["screw", "twist", "lever"]: return false
	if not ref: return PlugsPart.report(def).why == "" if making() else true
	var d := game.gear.owner(ref)
	var c := game.gear.cable_at(ref)
	if not c: return false
	if c.type == "power": return game.power.live(game.gear.far_end(ref)) if not game.gear.is_strip(d) else game.power.live(ref)
	return MachineArt.link(game, d, game.kind(d), game.gear.port(ref)) == "up"

# ---------- hands ----------

func pick(p: Vector2, reach: float) -> String:
	if trying(): return "plug/"
	if step == "pins":
		var c := PlugsPart.contacts_at(def)
		var best := -1
		var near: float = maxf(reach, def.thick)
		for i in c.size(): if c[i].at.distance_to(p) < near: near = c[i].at.distance_to(p); best = i
		if best >= 0: return "pin/%d" % best
	if step == "shape":
		var i := _corner_near(p, maxf(reach, 8 / zoom))
		if i >= 0: return "corner/%d" % i
	return "plug/"
func _corner_near(p: Vector2, reach: float) -> int:
	var c := PlugsPart.corners(def)
	var best := -1
	for i in c.size(): if c[i].distance_to(p) < reach and (best < 0 or c[i].distance_to(p) < c[best].distance_to(p)): best = i
	return best
func _edge_near(p: Vector2, reach: float) -> int:
	var c := PlugsPart.corners(def)
	var best := -1
	for i in c.size():
		var gap := Geometry2D.get_closest_point_to_segment(p, c[i], c[(i + 1) % c.size()]).distance_to(p)
		if gap < reach: reach = gap; best = i
	return best

func tap(p: Vector2, reach: float) -> void:
	if not trying():
		App.select(pick(p, reach))
		_over.queue_redraw()
		return
	App.select("plug/")
	if not has_plug() or not Rect2(_x - 2, _y - shown().h / 2 - 6, PlugArt.TAIL + 6, shown().h + 12).has_point(p): return
	if _in: use_lock()
	else: turn_over()

func turn_over() -> void:
	if _in: return
	_turned = not _turned
	_x = maxf(_x, 6.0)
	_hint = ""
	App.felt.emit("tick", "", 0.4)
	App.selected_changed.emit()
## Turn the ring, fold the lever, press the clip.
func use_lock() -> void:
	if not _in: return
	_held = 0.0 if _held > 0.5 else 1.0
	App.felt.emit("tick", "", 0.7)
	_hint = "Tight." if _held > 0.5 and shown().lock in ["screw", "twist", "lever", "key"] else "Now it can come out." if _held < 0.5 else ""
	App.selected_changed.emit()

func grab(p: Vector2, reach: float) -> bool:
	if trying():
		if not has_plug() or not Rect2(_x - 2, _y - shown().h / 2 - 7, PlugArt.TAIL + 14, shown().h + 14).grow(reach).has_point(p): return false
		_from = p - Vector2(_x, _y)
		_hand = p
		return true
	if drawing:
		_stroke = PackedVector2Array([p])
		return true
	if step == "pins":
		var id := pick(p, reach)
		if not id.begins_with("pin/"): return false
		_remember()
		_moving_pin = id.get_slice("/", 1).to_int()
		App.select(id)
		return true
	if step != "shape": return false
	_moving = _corner_near(p, maxf(reach, 9 / zoom))
	_edge = -1 if _moving >= 0 else _edge_near(p, maxf(reach, 9 / zoom))
	if _moving < 0 and _edge < 0: return false
	_remember()
	_from = p
	App.select("corner/%d" % _moving if _moving >= 0 else "plug/")
	return true

func drag(p: Vector2) -> void:
	if trying(): _hand = p; return
	if drawing:
		if _stroke[-1].distance_to(p) > 0.15: _stroke.append(p)
	elif _moving_pin >= 0:
		var pin: Dictionary = def.pins[_moving_pin]
		pin.x = clampf(p.x / def.w + 0.5, 0, 1)
		pin.y = clampf(p.y / def.h + 0.5, 0, 1)
		_still.queue_redraw()
	else:
		var by := (p - _from) / Vector2(def.w, def.h)
		_from = p
		var pts: Array = def.points.duplicate()
		var room := Rect2(Vector2(0.5, 0.5) - PlugsPart.LARGEST / Vector2(def.w, def.h) / 2, PlugsPart.LARGEST / Vector2(def.w, def.h))
		for i: int in ([_moving] if _moving >= 0 else [_edge, (_edge + 1) % pts.size()]):
			var twin := -1
			if mirror: for j in pts.size(): if j != i and (pts[j] as Vector2).distance_to(Vector2(1 - pts[i].x, pts[i].y)) < 0.03: twin = j
			pts[i] = (pts[i] + by).clamp(room.position, room.end)
			if twin >= 0 and not (_edge >= 0 and twin in [_edge, (_edge + 1) % pts.size()]): pts[twin] = Vector2(1 - pts[i].x, pts[i].y)
		if PlugsPart.simple(_to_unit(pts)): def.points = pts
		_still.queue_redraw()
	_over.queue_redraw()
static func _to_unit(pts: Array) -> Array:
	var box := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts: box = box.expand(p)
	return pts.map(func(p: Vector2) -> Vector2: return (p - box.position) / box.size)

func drop(_p: Vector2) -> void:
	if trying():
		_hand = Vector2.INF
		if not _in and _x < 0.5 and _x > -IN * 0.95 and not _hint: _hint = "Not all the way in. Push until it clicks."
		elif _out and _x > 12.0: _hint = "The cable is out. Push it back in, or leave it out."
		App.selected_changed.emit()
		return
	if drawing:
		var made := PlugsPart.from_stroke(_stroke)
		_stroke = PackedVector2Array()
		if not made: App.say("Draw one closed loop that does not cross itself."); redraw(); return
		drawing = false
		_remember()
		def.points = made.points
		def.w = made.w
		def.h = made.h
		def.round = 0.5
		PlugsPart.arrange(def, def.pins.map(func(q: Dictionary) -> String: return q.job))
	elif _moving_pin < 0: PlugsPart.refit(def)
	_moving = -1
	_moving_pin = -1
	_edge = -1
	changed()

# ---------- changing the design ----------

func _remember() -> void:
	_past.append(def.duplicate(true))
	if _past.size() > 80: _past.pop_front()
func back() -> void:
	if not _past: return
	def = _past.pop_back()
	if App.selected.begins_with("corner/") or App.selected.begins_with("pin/"): App.select("plug/")
	changed()
## Change something in the design: edit(func(): …).
func edit(work: Callable) -> void:
	_remember()
	work.call()
	changed()
func changed() -> void:
	if trying(): _reset()
	redraw()
	App.stage.fit()
	App.selected_changed.emit()
func tools() -> Array: return [{ id = "back", label = "Undo a change", icon = "undo", run = back }] if making() else []

# ---------- pushing it in ----------

func _process(dt: float) -> void:
	_time += dt
	if not trying(): return
	var d := shown()
	var was := Vector2(_x, _y)
	var lock: String = d.lock
	if _hand != Vector2.INF:
		var want := _hand - _from
		if _in: # held until the pull is strong enough
			var grip: float = [6.0, PlugsPart.LOCKS[lock].hold * 7.0][int(_held > 0.5)]
			if lock == "clip" and _held > 0.5: grip = 9.0
			var pull := want.x + IN
			if pull > grip and not (_held > 0.5 and lock in ["screw", "twist", "lever", "key"]): _come_out(want)
			elif pull > 3.0 and _held > 0.5 and lock in ["screw", "twist", "lever", "key"]: _hint = { screw = "The ring is tight. Tap the plug to undo it.", twist = "It is locked. Tap the plug to twist it back.", lever = "The lever holds it. Tap the plug to lift it.", key = "It needs the key. Tap the plug to use it." }[lock]
			else: _x = -IN + clampf(pull, 0, grip) * 0.12
		else:
			var opening := absf(want.y) < maxf(2.5, d.h * 0.3)
			if want.x < 0.5 and not opening and _x >= 0: want.x = 0.5 # against the wall
			if _x < 0.5 and want.x < 0.5: want.y = 0.0
			if want.x < 1.0 and _wrong_way() and opening:
				want.x = maxf(want.x, -1.2)
				if want.x < 0: _hint = "Wrong way up. Tap it to turn it over."
			var deep := -IN * 0.7
			if want.x < deep: # the springs and the lock resist, then it clicks
				if -want.x > -deep + PUSH: _click()
				else: want.x = deep + (want.x - deep) * 0.35
			elif lock == "magnet" and want.x < -IN * 0.4 and not _wrong_way(): _click()
			if not _in: _x = lerpf(_x, want.x, minf(1, dt * 30)); _y = lerpf(_y, want.y if want.x > 0.5 else 0.0, minf(1, dt * 30))
			if _x > 1: _hint = "" if _hint.begins_with("Not") or _hint.begins_with("Wrong") else _hint
	elif _in: _x = lerpf(_x, -IN, minf(1, dt * 25))
	elif _x > 0.5: _y = lerpf(_y, 5.0, minf(1, dt * 6))
	if _rope:
		_rope.ends(_tail(), _anchor())
		_rope.step(dt)
	if was != Vector2(_x, _y) or _in or _rope: _live.queue_redraw()
	_over.queue_redraw()

func _wrong_way() -> bool: return _turned and not PlugsPart.either_way(shown())

func _click() -> void:
	_in = true
	_x = -IN
	_y = 0.0
	_hand = Vector2.INF
	_held = 0.0 if shown().lock in ["screw", "twist", "lever", "key"] else 1.0
	_hint = { screw = "Tap the plug to tighten the ring.", twist = "Tap the plug to twist it tight.", lever = "Tap the plug to fold the lever down.", key = "Tap the plug to lock it." }.get(shown().lock, "")
	App.felt.emit("thud", "", 0.6)
	if OS.has_feature("mobile"): Input.vibrate_handheld(25)
	if ref:
		if _out:
			var c := _out
			_out = {}
			App.did(game.gear.replug(c))
		elif _to and not App.did(game.gear.connect_ports(ref, _to)): _in = false; _x = 8.0
	App.selected_changed.emit()

func _come_out(want: Vector2) -> void:
	if ref:
		var c := game.gear.cable_at(ref)
		if c:
			_out = c.duplicate(true)
			if not App.did(game.gear.unplug(c.id)): _out = {}; return
	_in = false
	_hint = ""
	_x = -IN * 0.5
	_from = _hand - Vector2(want.x, 0)
	App.felt.emit("tick", "", 0.8)
	App.selected_changed.emit()

## Really take the cable away.
func leave_out() -> void:
	_out = {}
	_reset()
	redraw()
	App.selected_changed.emit()

# ---------- drawing ----------

func _draw_back(p: Pen) -> void:
	var all := bounds().grow(400)
	p.rect(&"wall", all, Look.shade(Look.c.wall, -0.04))
	if not trying(): # squared paper, one square a millimetre
		var r := home()
		p.rect(&"plastic", r, Look.c.panel, 8 * p.px, 0, 1.0)
		var big := 5.0
		if 1.0 / p.px > 7: for x in range(ceili(r.position.x), ceili(r.end.x)): p.line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(Look.c.line, 0.45), p.px)
		if 1.0 / p.px > 7: for y in range(ceili(r.position.y), ceili(r.end.y)): p.line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(Look.c.line, 0.45), p.px)
		for x in range(ceili(r.position.x / big), ceili(r.end.x / big)): p.line(Vector2(x * big, r.position.y), Vector2(x * big, r.end.y), Look.c.line, p.px)
		for y in range(ceili(r.position.y / big), ceili(r.end.y / big)): p.line(Vector2(r.position.x, y * big), Vector2(r.end.x, y * big), Look.c.line, p.px)

func _draw_still(p: Pen) -> void:
	if not trying(): PlugArt.front(p, def, Vector2.ZERO)

func _draw_live(p: Pen) -> void:
	if not trying(): return
	var d := shown()
	var inn := clampf(-_x / IN, 0, 1)
	var lit := works()
	p.rect(&"hole", Rect2(-400, -300, 400, 600), Look.shade(Look.c.deep, 0.05))
	PlugArt.cut_port(p, d, inn, 1.0 if lit else 0.0)
	if has_plug():
		var colour := cable_colour()
		if _rope: p.cable(_rope.curve(), _thick(), colour)
		p.push(Vector2(_x, _y))
		PlugArt.cut_plug(p, d, _turned, colour, inn, _held)
		p.pop()
		if lit: _signals(p, d)

func _thick() -> float: return clampf(2.4 + shown().pins.size() * 0.12, 3.0, 7.0)

## Light and current on their way, in both directions.
func _signals(p: Pen, d: Dictionary) -> void:
	if Player.get_set("calm"): return
	var i := 0
	for r: Dictionary in PlugArt.rows(d):
		for n in 4:
			i += 1
			var t := fposmod(_time * (0.55 if r.job == "power" else 0.8) + n / 4.0 + i * 0.13, 1.0)
			var x := lerpf(-24.0, 14.0, t if i % 2 else 1 - t)
			var colour: Color = { glass = Color("#7fd6ff"), power = Color("#ffb04a"), data = Look.c.live }[r.job]
			p.light(Vector2(x, r.y), 1.5, Color(colour, 0.9 * sin(PI * t)))
			p.circle(Vector2(x, r.y), 0.34, Color(Color.WHITE, sin(PI * t)))

func _draw_over(p: Pen) -> void:
	if trying():
		if _hint:
			var size := 15 * p.px
			var at := home().position + Vector2(home().size.x / 2, size * 1.6)
			var w := Pen.width(_hint, size, 600) + size * 1.6
			p.rect(&"plastic", Rect2(at - Vector2(w / 2, size), Vector2(w, size * 2)), Look.c.ink, size * 0.6)
			p.text(_hint, at, size, Look.c.panel, 0, 600)
		return
	if drawing:
		if _stroke.size() > 1: p.path(_stroke, Look.c.accent, 3 * p.px)
		return
	if mirror and step == "shape": p.line(Vector2(0, home().position.y), Vector2(0, home().end.y), Look.c.accent, 1.2 * p.px)
	var c := PlugsPart.corners(def)
	if step == "shape":
		for i in c.size():
			p.line(c[i], c[(i + 1) % c.size()], Color(Look.c.accent, 0.55), 1.5 * p.px)
			p.circle((c[i] + c[(i + 1) % c.size()]) / 2, 3.2 * p.px, Color(Look.c.accent, 0.7))
		for i in c.size():
			var on := App.selected == "corner/%d" % i
			p.circle(c[i], (10 if on else 7.5) * p.px, Look.c.accent)
			p.circle(c[i], (6.5 if on else 5.0) * p.px, Look.c.panel)
		var box := Rect2(c[0], Vector2.ZERO)
		for q in c: box = box.expand(q)
		p.text("%.1f mm" % box.size.x, Vector2(box.get_center().x, box.end.y + _wall() + 14 * p.px), 13 * p.px, Look.c.soft, 0, 600)
		p.text("%.1f mm" % box.size.y, Vector2(box.end.x + _wall() + 8 * p.px, box.get_center().y), 13 * p.px, Look.c.soft, -1, 600)
	elif step == "pins":
		var bad := {}
		for n: Dictionary in PlugsPart.report(def).notes: if n.bad: for i: int in n.pins: bad[i] = true
		var at := PlugsPart.contacts_at(def)
		var pair := -1
		for i in at.size():
			if at[i].job == "data" and not bad.has(i): # which two belong together
				if pair >= 0: p.line(at[pair].at, at[i].at, Color(Look.c.accent, 0.5), 1.4 * p.px); pair = -1
				else: pair = i
			if bad.has(i): _circle(p, at[i].at, def.thick / 2 + 3 * p.px, Look.c.warn, 2.2 * p.px)
			if App.selected == "pin/%d" % i: _circle(p, at[i].at, def.thick / 2 + 6 * p.px, Look.c.accent, 3 * p.px)
func _wall() -> float: return clampf(minf(def.w, def.h) * 0.12, 0.5, 1.6)
func _circle(p: Pen, at: Vector2, r: float, colour: Color, width: float) -> void: 
	var ring := PackedVector2Array()
	for i in 42: ring.append(at + Vector2.from_angle(TAU * i / 41) * r)
	p.stroke(ring, colour, width)
