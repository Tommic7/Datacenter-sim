class_name RackView extends View
## One rack up close, front or rear. Machines slide into the rails or lie on the trolley; cables hang between ports.
## Zero is the top-left corner of the first rack unit.

const U := Catalog.U
const W := Catalog.W
const SIDE := 138.0 ## from the rails to the outside of the rack
const STRIP_X := { A = -114.0, B = W + 68 }
const BODY := Rect2(-SIDE, -56, W + SIDE * 2, 112) ## the frame, without the units

var rack_id := ""
var face := "rear"
var seen := "rear" ## what is drawn: the old side until the rack is halfway round
var from := "" ## the port whose partner is being chosen
var time := 0.0

var hands := RackHands.new(self)
var _swing := Spring.new(1, 40) # a rack is heavy
var _pile := Pile.new()
var _ropes: Dictionary = {} # cable id -> Rope
var _falling: Array = [] # cables just pulled out: { rope, colour, d, life }
var _slide: Dictionary = {} # machine id -> Spring, 1 = out of the rack, 0 = home
var _held := {} # what the hand holds: { machine } or { port, rope, to } or { cable, rope }
var _back: Layer
var _turning: Node2D # everything that turns with the rack
var _still: Layer
var _lights: Layer
var _wires: Layer
var _loose: Layer
var _hints: Layer

func title() -> String: return "Rack"
func icon() -> String: return "rack"
func order() -> int: return 20

func _ready() -> void:
	_back = add_layer(_draw_back, -10)
	_turning = Node2D.new()
	add_child(_turning)
	_still = add_layer(_draw_still, 0, false, _turning)
	_lights = add_layer(_draw_lights, 1, true, _turning)
	_wires = add_layer(_draw_wires, 2, false, _turning)
	_hints = add_layer(_draw_hints, 5, true, _turning)
	_loose = add_layer(_draw_loose, 4)
	_pile.thud.connect(func(id: String, speed: float) -> void: App.felt.emit("thud", id, speed / 2500.0))
	game.changed.connect(_on_changed)
	game.restored.connect(_reset)
	game.happened.connect(_on_happened)
	App.selected_changed.connect(func() -> void: from = "" if App.selected != from else from; _wires.queue_redraw(); _loose.queue_redraw(); _back.queue_redraw())

# ---------- which rack ----------

func rack() -> Dictionary:
	if not game.rack(rack_id) and game.racks(): rack_id = game.racks()[0].id
	return game.rack(rack_id)
func units() -> int: return rack().get("units", 24)
func height() -> float: return units() * U
func floor_y() -> float: return height() + 78
## On an upright phone the trolley stands in front of the rack, otherwise beside it.
func upright() -> bool: return App.stage != null and App.stage.free.size.x < App.stage.free.size.y * 0.9
func trolley() -> Vector2: return Vector2(-20, floor_y() + 330) if upright() else Vector2(700, floor_y())

func enter(where: Dictionary) -> void:
	if where.get("rack", rack_id) != rack_id: rack_id = where.rack; _reset()
	if where.has("face"): turn(where.face, true)
	_sync()
	redraw()
func leave() -> void: from = ""
func resized() -> void: _sync(); redraw()

func _reset() -> void:
	_held = {}
	_ropes.clear()
	_falling.clear()
	_slide.clear()
	_pile.boxes.clear()
	from = ""
	if visible: _sync(); redraw()

func turn(to := "", quick := false) -> void:
	if not to: to = "front" if face == "rear" else "rear"
	if to == face: return
	face = to
	from = ""
	if quick or Player.get_set("calm"): seen = face
	else:
		_swing.x = -1.0
		_swing.v = 0.0
	_swing.goal = 1.0
	redraw()
	App.view_changed.emit()

## Is there anything on the trolley?
func _loaded() -> bool: return not game.gear.loose().is_empty() or not hands.lying().is_empty()
func home() -> Rect2:
	var loose := _loaded()
	var h := height() + 172
	if upright(): return Rect2(-SIDE - 24, -76, W + SIDE * 2 + 48, h + (340 if loose else 0))
	return Rect2(-SIDE - 24, -76, W + SIDE * 2 + (720 if loose else 48), h)
func bounds() -> Rect2: return Rect2(-SIDE - 900, -100, W + SIDE * 2 + 1900, height() + 560)
func zooms() -> Vector2: return Vector2(0.25, 14)

# ---------- where things are ----------

func here() -> Array: return game.gear.in_rack(rack_id)
func strips() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return d.rack == rack_id and game.gear.is_strip(d))
func origin(d: Dictionary) -> Vector2:
	if game.gear.is_strip(d): return Vector2(STRIP_X.get(d.side, -114.0), game.gear.strip_y(d.rack))
	if d.rack: return Vector2(0, d.slot * U)
	return _pile.boxes[d.id].box.position if _pile.boxes.has(d.id) else trolley() - Vector2(0, 300)
func box_of(d: Dictionary) -> Rect2: return Rect2(origin(d), Catalog.size_of(game.kind(d)))

## The middle of a port, or null when it is not on the rear of this rack.
func port_at(ref: String) -> Variant:
	var d := game.gear.owner(ref)
	var q := game.gear.port(ref)
	if not d or not q or d.rack != rack_id: return null
	return origin(d) + Vector2(q.x, q.y) + Catalog.PORT[q.type].size / 2
## Where a cable leaves for another rack.
func exit_at() -> Vector2: return Vector2(W + 32, -40)

func place_of(id: String) -> Rect2:
	if ":" in id:
		var at: Variant = port_at(id)
		return Rect2(at - Vector2(16, 14), Vector2(32, 28)) if at != null else Rect2()
	if game.device(id): return box_of(game.device(id))
	if game.cable(id):
		var a: Variant = port_at(game.cable(id).a)
		var b: Variant = port_at(game.cable(id).b)
		if a == null and b == null: return Rect2()
		return Rect2(a if a != null else exit_at(), Vector2.ZERO).expand(b if b != null else exit_at()).grow(30)
	return Rect2(BODY.position, BODY.size + Vector2(0, height())) if id == rack_id else Rect2()

func bring(id: String) -> bool:
	var d := game.gear.owner(id) if ":" in id else game.device(id)
	if game.cable(id): d = game.gear.owner(game.cable(id).a)
	if not d or d.has("floor"): return false
	if d.rack and d.rack != rack_id: rack_id = d.rack; _reset()
	if ":" in id or game.cable(id): turn("rear", true)
	_sync()
	return true

func pick(p: Vector2, reach: float) -> String:
	if face == "rear":
		if reach > 30: # ports are smaller than the finger: first the machine, then its ports
			for d: Dictionary in here() + strips():
				if box_of(d).has_point(p) and App.selected != d.id and not (":" in App.selected and game.gear.owner(App.selected).get("id") == d.id): return d.id
		var port := _port_near(p, reach, func(_r: String) -> bool: return true)
		if port and place_of(port).grow(-6).has_point(p): return port
		var best := ""
		var near := reach + 4
		for c: Dictionary in _cables():
			var line := _line_of(c)
			for i in line.size() - 1:
				var gap := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1]).distance_to(p)
				if gap < near: near = gap; best = c.id
		if best: return best
		if port: return port
	for d: Dictionary in here() + game.gear.loose() + (strips() if face == "rear" else []):
		if box_of(d).has_point(p): return d.id
	for o: Dictionary in _beside(): if o.box.has_point(p): return o.rack
	if _cooler() and _cooler().box.has_point(p): return _cooler().id
	return ""

func _port_near(p: Vector2, reach: float, fine: Callable) -> String:
	var best := ""
	var near := reach
	for d: Dictionary in here() + strips():
		if not box_of(d).grow(reach).has_point(p): continue
		for q: Dictionary in game.kind(d).ports:
			var ref := GearPart.ref_of(d, q)
			if not fine.call(ref): continue
			var at: Vector2 = port_at(ref)
			var out: Vector2 = ((p - at).abs() - Catalog.PORT[q.type].size / 2).max(Vector2.ZERO)
			var gap := out.length() + p.distance_to(at) * 0.05
			if gap < near: near = gap; best = ref
	return best

# ---------- hands ----------

func tap(p: Vector2, reach: float) -> void:
	if not from:
		var h := hands.at(p, reach)
		if h.has("press"): h.press.call(); return
		if h.has("part") and not game.device(h.device).parts.has(h.part): _offer(h); return
	var id := pick(p, reach)
	if from: # choosing where the other end goes
		var to := _port_near(p, reach + 6, func(r: String) -> bool: return game.gear.cannot_join(from, r) == "")
		if to: join(from, to); return
	if id and game.rack(id) and id != rack_id: go_to(id); return
	from = id if ":" in id and not game.gear.cable_at(id) else ""
	App.select(game.gear.cable_at(id).id if ":" in id and game.gear.cable_at(id) else id)

## An empty bay was tapped: put in a disk that lies ready.
func _offer(h: Dictionary) -> void:
	for d: Dictionary in hands.lying():
		var name: String = game.bench.sort(d.sort).name
		var have := game.bench.build_of(game.device(h.device))
		if game.bench.misfit(have.case, h.part, d.sort, have.parts): continue
		App.say("This bay is empty.", "Put in the %s" % name.to_lower(), func() -> void: App.did(game.bench.put(d.id, h.device, h.part)))
		return
	App.say("This bay is empty.")

## Walk along to the rack beside this one.
func go_to(id: String) -> void:
	App.select("")
	rack_id = id
	_reset()
	App.stage.fit(false)
	App.view_changed.emit()

func join(a: String, b: String) -> void:
	from = ""
	App.did(game.gear.connect_ports(a, b))
	App.select("")

func grab(p: Vector2, reach: float) -> bool:
	if face == "rear":
		var port := _port_near(p, minf(reach, 14), func(_r: String) -> bool: return true)
		if port:
			var c := game.gear.cable_at(port)
			var start := port
			var rope: Rope
			if c: # take this end out, and keep the other one plugged in
				start = game.gear.other(c, port)
				if port_at(start) == null: return false
				rope = _ropes.get(c.id)
				_ropes.erase(c.id)
				if rope and rope.a != port_at(start): rope = null
				if not App.did(game.gear.unplug(c.id)): return false
			if rope == null: rope = Rope.new(port_at(start), p, 1.05, 60)
			_held = { port = start, rope = rope, to = "" }
			App.select("")
			return true
		var id := pick(p, reach)
		if game.cable(id):
			if not _ropes.has(id): return false
			_held = { cable = id, rope = _ropes[id], i = _ropes[id].nearest(p) }
			return true
	var disk := ""
	var h := hands.at(p, 0.0)
	if h.has("part") and game.device(h.device).parts.has(h.part): disk = game.device(h.device).parts[h.part].id
	for l: Dictionary in hands.lying(): if _pile.boxes.has(l.id) and _pile.boxes[l.id].box.grow(minf(reach, 12)).has_point(p): disk = l.id
	if disk:
		var sort: String = game.bench.get_part(disk).sort
		var box: Rect2 = h.box if h.has("part") else _pile.boxes[disk].box
		App.felt.emit("grab", disk, 0.4)
		_pile.add(disk, box)
		_pile.boxes[disk].held = true
		_held = { disk = disk, sort = sort, offset = p - box.position, last = p, v = Vector2.ZERO, to = {}, from = h if h.has("part") else {} }
		_still.queue_redraw()
		return true
	var d := game.device(pick(p, reach))
	if not d or game.kind(d).fixed or (face == "rear" and d.rack and reach > 12): return false # a finger behind the rack pans
	if d.rack and game.gear.cables_of(d.id):
		App.say("Unplug its cables before you take it out.")
		App.select(d.id)
		return false
	App.select("")
	if not _pile.boxes.has(d.id): _pile.add(d.id, box_of(d))
	_pile.boxes[d.id].held = true
	App.felt.emit("grab", d.id, 1.0)
	_held = { machine = d.id, offset = p - box_of(d).position, last = p, v = Vector2.ZERO }
	_still.queue_redraw()
	return true

func hover(p: Vector2, reach: float) -> void:
	var h := hands.at(p, reach)
	var shape := Input.CURSOR_ARROW
	if h.has("press"): shape = Input.CURSOR_POINTING_HAND
	elif h.has("part"): shape = Input.CURSOR_DRAG if game.device(h.device).parts.has(h.part) else Input.CURSOR_POINTING_HAND
	elif pick(p, reach): shape = Input.CURSOR_POINTING_HAND
	Input.set_default_cursor_shape(shape)

func drag(p: Vector2) -> void:
	if _held.has("rope") and _held.has("port"):
		_held.to = _port_near(p, 26, func(r: String) -> bool: return game.gear.cannot_join(_held.port, r) == "")
		_held.rope.ends(port_at(_held.port), port_at(_held.to) if _held.to else p)
	elif _held.has("cable"):
		_held.rope.grab(_held.i, p)
		var pull: Dictionary = _held.rope.stretch()
		var tears: float = game.cords.tear_of(game.cable(_held.cable)) if game.rules.tug_tears else INF
		if pull.by > 60 * tears and tears < _grip(_held.cable, pull.first): # the plug holds and the cable does not
			var torn: String = _held.cable
			_held.rope.let_go()
			_held = {}
			game.cords.break_cable(torn, "hand")
			App.say("The cable tore. The plug held on.", "Undo", func() -> void: App.game.undo())
		elif pull.by > 60 * _grip(_held.cable, pull.first) and game.rules.tug_out: # it gives, and that end comes out
			var id: String = _held.cable
			_held.rope.let_go()
			_held = {}
			App.did(game.gear.unplug(id), "You pulled it out.")
	elif _held.has("disk"):
		_held.to = hands.bay_for(p, _held.sort)
		if _held.from and _held.from.box.has_point(p): _held.to = _held.from
		_held.v = _held.v.lerp((p - _held.last) * 60, 0.3)
		_held.last = p
		_pile.boxes[_held.disk].box.position = _held.to.box.position if _held.to else p - _held.offset
	elif _held.has("machine"):
		var b: Dictionary = _pile.boxes[_held.machine]
		_held.v = _held.v.lerp((p - _held.last) * 60, 0.3)
		_held.last = p
		_held.goal = p - _held.offset
		if Player.get_set("calm"): b.box.position = _held.goal
	_loose.queue_redraw()

## How firmly the plug at one end sits, next to an ordinary one.
func _grip(id: String, first: bool) -> float:
	var c := game.cable(id)
	return PlugsPart.hold_of(game.gear.port(c.a if first else c.b).type)

func drop(p: Vector2) -> void:
	var h := _held
	_held = {}
	if h.has("port"):
		if h.to and p.is_finite():
			var r := game.gear.connect_ports(h.port, h.to)
			if App.did(r): _ropes[r.cable] = _facing_right_way(h.rope, r.cable)
		else: _let_fall(h.rope, "copper", Look.c.accent)
	elif h.has("cable"): h.rope.let_go()
	elif h.has("disk"):
		var fine := p.is_finite()
		if h.from and (not fine or h.to == h.from): pass # back where it was
		elif fine and h.to:
			if App.did(game.bench.put(h.disk, h.to.device, h.to.part)): App.felt.emit("click", h.disk, 0.6)
		elif h.from: App.did(game.bench.take(h.from.device, h.from.part))
		if game.bench.data.shelf.has(h.disk):
			var box: Rect2 = _pile.boxes[h.disk].box
			if h.from: # carry it over to the trolley and let it drop there
				var t := trolley()
				box.position = Vector2(clampf(box.position.x, t.x - 20, t.x + W - 80), minf(box.position.y, t.y - 300))
			box.size = RackHands.size_of(h.sort)
			_pile.boxes[h.disk].merge({ box = box, held = false, v = (h.v as Vector2).limit_length(1500) }, true)
		else: _pile.boxes.erase(h.disk)
		_sync()
	elif h.has("machine"):
		var d := game.device(h.machine)
		var b: Dictionary = _pile.boxes[h.machine]
		b.held = false
		if h.has("goal") and p.is_finite(): b.box.position = h.goal
		b.v = (h.v as Vector2).limit_length(2500)
		var slot := _slot_for(b.box, d)
		if slot >= 0 and p.is_finite():
			if App.did(game.gear.mount(d.id, rack_id, slot)):
				_slide[d.id] = Spring.new(1, game.kind(d).kg)
				_slide[d.id].goal = 0.0
		elif d.rack and p.is_finite() and not Rect2(BODY.position, BODY.size + Vector2(0, height())).has_point(b.box.get_center()): App.did(game.gear.unmount(d.id, b.box.position - trolley()))
		if d.rack: _pile.boxes.erase(d.id)
		_sync()
	redraw()

## A rope from the hand, turned so that it starts at the cable's first end.
func _facing_right_way(rope: Rope, id: String) -> Rope:
	var c := game.cable(id)
	if rope.a != port_at(c.a):
		rope.p.reverse()
		rope.was.reverse()
	rope.ends(port_at(c.a), port_at(c.b))
	return rope

func _slot_for(b: Rect2, d: Dictionary) -> int:
	if absf(b.position.x) > 200: return -1
	var slot := roundi(b.position.y / U)
	return slot if game.gear.fits(rack_id, slot, game.kind(d).u, d.id) else -1

# ---------- keeping up with the game ----------

func _on_changed(_why: String) -> void:
	if visible: _sync(); redraw()

func _on_happened(what: String, info: Dictionary) -> void:
	if not visible: return
	if what == "unplugged" and _ropes.has(info.cable):
		var rope: Rope = _ropes[info.cable]
		_ropes.erase(info.cable)
		_let_fall(rope, info.type, Look.c.copper if info.type == "copper" else Look.c.fibre if info.type == "fibre" else Look.c.feed_a)

func _let_fall(rope: Rope, type: String, colour: Color) -> void:
	rope.ends(rope.a, null)
	_falling.append({ rope = rope, colour = colour, d = Catalog.CABLE[type].d, life = 1.0 })

func _sync() -> void:
	if not rack(): return
	var t := trolley()
	if t.x - 40 != _pile.left or t.y - 92 != _pile.floor_y: # it stands somewhere else now: take the load along
		var by := Vector2(t.x - 40 - _pile.left, t.y - 92 - _pile.floor_y)
		for b: Dictionary in _pile.boxes.values(): if not b.held: b.box.position += by
	_pile.floor_y = t.y - 92
	_pile.left = t.x - 40
	_pile.right = t.x + W + 78
	var loose := {}
	for d: Dictionary in game.gear.loose():
		loose[d.id] = true
		if _pile.boxes.has(d.id): continue
		var size := Catalog.size_of(game.kind(d))
		var top := _pile.floor_y
		for b: Dictionary in _pile.boxes.values(): top = minf(top, b.box.position.y)
		var at: Vector2 = t + d.at if d.get("at") is Vector2 else Vector2(t.x + MachineArt.dice(int(d.id)) * 40, top - size.y - 200)
		_pile.add(d.id, Rect2(at, size))
	for l: Dictionary in hands.lying():
		loose[l.id] = true
		if not _pile.boxes.has(l.id): _pile.add(l.id, Rect2(Vector2(t.x + MachineArt.dice(int(l.id)) * 380, _pile.floor_y - 260), RackHands.size_of(l.sort)))
	for id: String in _pile.boxes.keys(): if not loose.has(id) and id not in [_held.get("machine"), _held.get("disk")]: _pile.boxes.erase(id)
	for id: String in _ropes.keys(): if not game.cable(id): _ropes.erase(id)
	for id: String in _slide.keys(): if not game.device(id): _slide.erase(id)

func _process(dt: float) -> void:
	time += dt
	if _swing.step(dt) or _turning.scale.x != 1:
		var s := clampf(absf(_swing.x), 0.02, 1.04)
		if seen != face and _swing.x >= 0: seen = face; redraw()
		_turning.scale = Vector2(s, 1)
		_turning.position = Vector2(W / 2 * (1 - s), 0)
	if _held.has("goal"): # a heavy machine trails a little behind the hand
		var b: Dictionary = _pile.boxes[_held.machine]
		b.box.position = b.box.position.lerp(_held.goal, 1 - exp(-dt * clampf(160.0 / game.kind(game.device(_held.machine)).kg, 7, 40)))
	if _pile.step(dt) or _held.has("machine") or _held.has("disk"): _loose.queue_redraw()
	for id: String in _slide.keys():
		_still.queue_redraw()
		if not _slide[id].step(dt): _slide.erase(id); App.felt.emit("click", id, game.kind(game.device(id)).get("kg", 10.0) / 30.0) # home on the rails
	var moved := false
	for id: String in _ropes:
		var c := game.cable(id)
		if not c or c.tidy: continue
		var a: Variant = port_at(c.a)
		var b: Variant = port_at(c.b)
		_ropes[id].ends(a if a != null else exit_at(), b if b != null else exit_at())
		moved = _ropes[id].step(dt) or moved
	for f: Dictionary in _falling:
		f.rope.step(dt)
		f.life -= dt
	if _falling: moved = true
	_falling = _falling.filter(func(f: Dictionary) -> bool: return f.life > 0)
	if _held.has("port"): _held.rope.step(dt); moved = true
	if moved: _wires.queue_redraw()

# ---------- drawing ----------

func _draw_back(p: Pen) -> void:
	var f := floor_y()
	var place := game.room.room_of(rack_id)
	var paint: Dictionary = place.get("paint", {})
	var wall := Color.from_string(paint.get("wall", ""), Look.c.wall)
	p.rect(&"wall", Rect2(-9000, -9000, 20000, 9000 + f), wall)
	p.rect(&"floor", Rect2(-9000, f, 20000, 6000), Color.from_string(paint.get("floor", ""), Look.c.floor))
	p.rect(&"enamel", Rect2(-9000, f - 46, 20000, 46), Look.shade(wall, 0.1 if Look.night else -0.16) if paint.get("wall") else Look.c.skirting) # skirting board
	p.rect(&"enamel", Rect2(-9000, f - 3, 20000, 3), Look.shade(wall, -0.3) if Look.k.outline == 0 else Look.c.outline)
	for x in range(-3000, 4200, 600): p.line(Vector2(x + 58, f), Vector2(W / 2 + (x + 58 - W / 2) * 1.55, f + 330), Look.c.line, 2.5)
	for y: float in [150.0, 330.0]: p.line(Vector2(-9000, f + y), Vector2(11000, f + y), Look.c.line, 2.5)
	if Look.c.grid.a > 0: # drawing paper, one square for every rack unit
		for i in range(-60, 90): p.line(Vector2(i * U, -3000), Vector2(i * U, f), Color(Look.c.grid, 0.9 if i % 4 == 0 else 0.4), 1.2)
		for i in range(-60, units() + 2): p.line(Vector2(-2700, i * U), Vector2(4000, i * U), Color(Look.c.grid, 0.9 if i % 4 == 0 else 0.4), 1.2)
	if Look.k.pool > 0 and p.shading: p.light(Vector2(W / 2, height() * 0.35), 1500, Color(Look.c.lamp, 0.4 * Look.k.pool)) # the one lamp left on
	_draw_cooler(p)
	for o: Dictionary in _beside(): _draw_other(p, o)

## The air handler of this room stands left of the first rack: the temperature, and louvres where the cold air comes out.
func _cooler() -> Dictionary:
	var all: Dictionary = game.room.room_of(rack_id).get("coolers", {})
	if all.is_empty() or _beside().any(func(o: Dictionary) -> bool: return o.box.position.x < 0): return {}
	return { id = all.values()[0].id, box = Rect2(-SIDE - 560, floor_y() - 1080, 470, 1080) }
func _draw_cooler(p: Pen) -> void:
	var o := _cooler()
	if not o: return
	var r: Rect2 = o.box
	var colour := Look.paint(game.room.cooler(o.id), Look.c.face)
	p.rect(&"enamel", r, colour, 12, 2, 20)
	p.rect(&"enamel", Rect2(r.position.x, r.end.y - 30, r.size.x, 30), Look.shade(colour, -0.4), 2)
	p.rect(&"glass", Rect2(r.position + Vector2(40, 60), Vector2(r.size.x - 80, 150)), Look.c.screen, 8, -1)
	p.text("%d°C" % roundi(game.air.room(rack().get("room", ""))), r.position + Vector2(r.size.x / 2, 135), 84, Look.c.screen_ink, 0, 600)
	p.text(game.room.cooler(o.id).name, r.position + Vector2(40, 260), 30, Look.ink_on(colour), -1, 600, r.size.x - 80)
	for i in 14: p.rect(&"steel", Rect2(r.position + Vector2(40, 330 + i * 48), Vector2(r.size.x - 80, 32)), Look.shade(colour, -0.12), 4, -1)
	if App.selected == o.id: _ring(p, r)

## The racks that stand left and right of this one in the same room.
func _beside() -> Array:
	var row := game.room.racks_in(rack().get("room", ""))
	row.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.y < b.y - 0.01 or (absf(a.y - b.y) <= 0.01 and a.x < b.x))
	var i := row.find(rack())
	var out := []
	for side: int in [-1, 1]:
		if i + side < 0 or i + side >= row.size() or (side == 1 and not upright() and _loaded()): continue
		var h: float = row[i + side].units * U
		out.append({ rack = row[i + side].id, box = Rect2(-SIDE + side * (BODY.size.x + 64), floor_y() - 78 - h - 56, BODY.size.x, h + 112) })
	return out

func _draw_other(p: Pen, o: Dictionary) -> void:
	var was := rack_id
	rack_id = o.rack
	p.push(o.box.position - BODY.position)
	_draw_frame(p)
	for d: Dictionary in here() + (strips() if seen == "rear" else []): _draw_machine(p, d, origin(d))
	p.pop()
	rack_id = was
	p.rect(&"wall", o.box, Color(Look.c.wall, 0.45), 12)

func _draw_frame(p: Pen) -> void: frame(p, units(), Look.paint(rack(), Look.c.frame), rack().name, seen, game.looks.data.logo)

## An empty rack. The shop shows it too.
static func frame(p: Pen, n: int, colour: Color, label: String, side: String, logo := "") -> void:
	var h := n * U
	var x0 := -SIDE
	var w := BODY.size.x
	for x: float in [x0 + 59, x0 + w - 59]:
		p.circle(Vector2(x, h + 65), 13, Look.c.castor)
		p.circle(Vector2(x, h + 65), 4.5, Look.c.hub)
	p.rect(&"enamel", Rect2(x0, -56, w, h + 112), colour, 12, 2, 20)
	p.rect(&"hole", Rect2(x0 + 16, -14, w - 32, h + 28), Look.c.deep, 5, -2)
	for i in range(0, n, 2): p.rect(&"hole", Rect2(0, i * U, W, U), Color(0.82, 0.86, 0.96, 0.05)) # every other unit lighter, to count by
	for x: float in [-22.0, W + 2]:
		p.rect(&"steel", Rect2(x, -10, 20, h + 20), Look.c.rail, 2, 0.7)
		if p.px < 1.6: for i in n * 3: p.rect(&"hole", Rect2(x + 6.5, i * U / 3 + 4, 7, 6.6), Look.c.deep, 1)
	if side == "front": for x: float in [x0 + 16, W + 24]: p.rect(&"enamel", Rect2(x, -14, SIDE - 40, h + 28), Look.shade(colour, -0.12 if Look.bright(colour) else 0.07), 3, 0.8)
	var ink := Look.ink_on(colour)
	if logo: LogoArt.draw(p, logo, Rect2(x0 + 20, -50, 32, 32))
	p.text(label, Vector2(x0 + (62 if logo else 24), -34), 22, ink, -1, 600, 360)
	p.text(side, Vector2(x0 + w - 24, -34), 17, Color(ink, 0.7), 1)
	for i in range(0, n, 1 if p.px < 1 else 2): p.text(str(n - i), Vector2(-29, i * U + U / 2), 9, Color(0.88, 0.9, 0.95, 0.6), 1)

func _draw_machine(p: Pen, d: Dictionary, at: Vector2, side := "") -> void:
	var k := game.kind(d)
	var art := MachineArt.of(k)
	p.push(at)
	if (side if side else seen) == "front": art.front(p, game, d, k)
	else: art.rear(p, game, d, k)
	p.pop()

func _draw_still(p: Pen) -> void:
	if not rack(): return
	_draw_frame(p)
	for d: Dictionary in here() + (strips() if seen == "rear" else []):
		if _held.get("machine") == d.id: continue
		var out: float = _slide[d.id].x if _slide.has(d.id) else 0.0
		if out: # on its way in: a little larger and lower, with its shadow
			var size := Catalog.size_of(game.kind(d))
			p.push(origin(d) + size / 2 + Vector2(0, -out * 10), Vector2.ONE * (1 + out * 0.05))
			p.rect(&"hole", Rect2(-size / 2, size), Look.c.deep, 2, 0, maxf(0.1, out * 24))
			_draw_machine(p, d, -size / 2)
			p.pop()
		else: _draw_machine(p, d, origin(d))
	if seen == "rear":
		for c: Dictionary in _cables(): for ref: String in [c.a, c.b]:
			var at: Variant = port_at(ref)
			if at == null: continue
			var type: String = game.gear.port(ref).type
			MachineArt.plug(p, type, at - Catalog.PORT[type].size / 2, Color(Look.paint({ paint = c.spec.get("plug_a" if ref == c.a else "plug_b", "") }, Look.cable(game, c)), _dim(c)))

func _draw_lights(p: Pen) -> void:
	if not rack(): return
	for d: Dictionary in here() + (strips() if seen == "rear" else []):
		if _held.get("machine") == d.id or _slide.has(d.id): continue
		var k := game.kind(d)
		p.push(origin(d))
		MachineArt.of(k).lights(p, game, d, k, seen, time)
		p.pop()
		if d.id == App.selected: _ring(p, box_of(d))

func _ring(p: Pen, r: Rect2) -> void: p.outline(r.grow(3 * p.px), Look.c.accent, 3 * p.px, 5 * p.px)

# ---------- cables ----------

func _cables() -> Array: ## those with at least one end in this rack
	return game.cables().filter(func(c: Dictionary) -> bool: return port_at(c.a) != null or port_at(c.b) != null)

## Cables that have nothing to do with the selected machine step back.
func _dim(c: Dictionary) -> float:
	var d := game.device(App.selected)
	if not d or d.rack != rack_id or game.gear.is_strip(d): return 1.0
	return 1.0 if game.gear.owner(c.a).get("id") == d.id or game.gear.owner(c.b).get("id") == d.id else 0.25

func _line_of(c: Dictionary) -> PackedVector2Array:
	var pa: Variant = port_at(c.a)
	var pb: Variant = port_at(c.b)
	var a: Vector2 = pa if pa != null else exit_at()
	var b: Vector2 = pb if pb != null else exit_at()
	if c.tidy: return _tidy_line(c, a, b)
	if not _ropes.has(c.id): _ropes[c.id] = Rope.new(a, b, 1.08, 60 if c.type == "power" else 44)
	return _ropes[c.id].curve()

## Out along the machine's lower edge, down the side of the rack, and in again.
func _tidy_line(c: Dictionary, a: Vector2, b: Vector2) -> PackedVector2Array:
	var n := MachineArt.dice(int(c.id))
	var right: bool = a.x + b.x > W or c.type != "power"
	var x := W + 14 + n * 38 if right else -14 - n * 38
	var level := func(p: Vector2) -> float: return p.y if p.x < -50 or p.x > W + 50 else (floorf(p.y / U) + 1) * U - 3 + n * 2
	var pts := [a, Vector2(a.x, level.call(a)), Vector2(x, level.call(a)), Vector2(x, level.call(b)), Vector2(b.x, level.call(b)), b]
	var out := PackedVector2Array([a])
	for i in range(1, pts.size() - 1): # round every corner
		var r := minf(9, minf(pts[i].distance_to(pts[i - 1]), pts[i].distance_to(pts[i + 1])) / 2)
		var u: Vector2 = pts[i] + (pts[i - 1] - pts[i]).normalized() * r
		var v: Vector2 = pts[i] + (pts[i + 1] - pts[i]).normalized() * r
		for s in 5: out.append(u.lerp(pts[i], s / 4.0).lerp((pts[i] as Vector2).lerp(v, s / 4.0), s / 4.0))
	out.append(b)
	return out

func _draw_wires(p: Pen) -> void:
	if not rack() or seen != "rear": return
	for c: Dictionary in _cables():
		var line := _line_of(c)
		var colour := Look.cable(game, c)
		var own: Dictionary = game.wiring.rating(c).get("recipe", {})
		var d: float = CordsPart.report(own).d if own else Catalog.CABLE[c.type].d
		if c.id == App.selected: p.path(line, Color.WHITE, d + 7)
		if CordsPart.has(own, "light") and p.shading and _works(c): p.path(line, Color(Look.c.live, 0.35 * _dim(c)), d + 5)
		if own and _dim(c) >= 1: PlugArt.cable(p, line, d * Look.k.cable, colour, own.merged({ paint = "", stripe = "" }, true))
		else: p.cable(line, d, Color(colour, _dim(c)))
		if c.spec.get("stripe"): _stripe(p, line, d, Color(Look.paint({ paint = c.spec.stripe }, colour), _dim(c)))
		if CordsPart.has(own, "screen") and p.px < 0.6:
			for ref: String in [c.a, c.b]:
				var there: Variant = port_at(ref)
				if there != null: _reading(p, there + Vector2(0, -15), "%.1f A" % game.cords.amps_in(c) if c.type == "power" else PlugsPart.speed_text(game.wiring.rating(c).speed) if _works(c) else "No link", _works(c))
		if c.label:
			for ref: String in [c.a, c.b]:
				var at: Variant = port_at(ref)
				if at != null: _flag(p, at + Vector2(0, 16), c.label)
	for f: Dictionary in _falling: p.cable(f.rope.curve(), f.d, Color(f.colour, minf(1, f.life * 2)))
	if _held.has("port"):
		var type := Catalog.cable_for(game.gear.port(_held.port).type, game.gear.port(_held.to).type) if _held.to else ""
		var d: float = Catalog.CABLE[type].d if type else (8.0 if Catalog.is_power(game.gear.port(_held.port).type) else 5.6 if Catalog.is_copper(game.gear.port(_held.port).type) else 3.2)
		p.cable(_held.rope.curve(), d, Look.cable(game, { type = type, a = _held.port, b = _held.to }) if type else Look.c.accent)

## Rings of a second colour, all along the cable.
func _stripe(p: Pen, line: PackedVector2Array, d: float, colour: Color) -> void:
	var left := 6.0
	for i in line.size() - 1:
		var gap := line[i].distance_to(line[i + 1])
		var on := left
		while on < gap:
			var way := (line[i + 1] - line[i]) / gap
			p.to.draw_line(line[i] + way * on, line[i] + way * minf(on + 5, gap), colour, d)
			on += 14
		left = on - gap

func _works(c: Dictionary) -> bool:
	if c.type == "power": return game.cords.amps_in(c) > 0
	return [c.a, c.b].all(func(ref: String) -> bool: return MachineArt.link(game, game.gear.owner(ref), game.kind(game.gear.owner(ref)), game.gear.port(ref)) == "up")
func _reading(p: Pen, at: Vector2, text: String, good: bool) -> void:
	var w := Pen.width(text, 5, 600) + 5
	p.rect(&"plastic", Rect2(at - Vector2(w / 2, 4), Vector2(w, 8)), Look.c.hole, 1.2)
	p.text(text, at, 5, Look.c.live if good else Look.c.warn, 0, 600)

func _flag(p: Pen, at: Vector2, text: String) -> void:
	var w := Pen.width(text, 7, 600) + 6
	p.rect(&"plastic", Rect2(at - Vector2(w / 2, 5), Vector2(w, 10)), Look.c.tape, 1.5)
	p.text(text, at, 7, Look.c.tape_ink, 0, 600)

## Rings around the ports that fit the cable in the player's hand.
func _draw_hints(p: Pen) -> void:
	var start: String = _held.port if _held.has("port") else from
	if start and seen == "rear" and game.gear.port(start):
		var pulse := 1.0 if Player.get_set("calm") else 0.7 + 0.3 * sin(time * 5)
		for d: Dictionary in here() + strips(): for q: Dictionary in game.kind(d).ports:
			var ref := GearPart.ref_of(d, q)
			var mine: bool = ref == start or _held.get("to") == ref
			if not mine and game.gear.cannot_join(start, ref): continue
			var r := Rect2(port_at(ref) - Catalog.PORT[q.type].size / 2, Catalog.PORT[q.type].size).grow(3 * p.px)
			if mine: p.rect(&"glass", r, Color(Look.c.accent, 0.35), 3 * p.px)
			p.outline(r, Color(Look.c.accent, 1.0 if mine else 0.7 * pulse), maxf(1.4, 2 * p.px), 3 * p.px)
		if _held.get("to"):
			var name := game.gear.port_name(_held.to)
			var size := 14 * p.px
			var w := Pen.width(name, size, 600) + size * 1.4
			var at: Vector2 = port_at(_held.to) - Vector2(w / 2, size * 4.5)
			var seen := Rect2(App.stage.to_mm(App.stage.free.position), App.stage.free.size * p.px)
			at.x = clampf(at.x, seen.position.x, maxf(seen.position.x, seen.end.x - w))
			p.rect(&"plastic", Rect2(at, Vector2(w, size * 2)), Look.c.ink, size * 0.5)
			p.text(name, at + Vector2(size * 0.7, size), size, Look.c.panel, -1, 600)

func _draw_loose(p: Pen) -> void:
	if not rack(): return
	if _held.has("machine"):
		var d := game.device(_held.machine)
		var slot := _slot_for(_pile.boxes[_held.machine].box, d)
		if slot >= 0:
			var r := Rect2(0, slot * U, W, game.kind(d).u * U)
			p.rect(&"glass", r, Color(Look.c.accent, 0.25), 3)
			p.outline(r, Look.c.accent, 2.5 * p.px, 3)
	if _loaded(): _draw_trolley(p)
	if _held.has("disk"):
		if _held.from: p.rect(&"hole", _held.from.box, Look.c.deep, 2.2, -1)
		if _held.to: p.outline(_held.to.box.grow(2 * p.px), Look.c.accent, 2.5 * p.px, 3)
	for b: Dictionary in _pile.boxes.values():
		var d := game.device(b.id)
		if not d:
			var part := game.bench.get_part(b.id)
			if not part: continue
			p.rect(&"hole", b.box, Color.TRANSPARENT, 2, 0, 12.0 if b.held else 3.0)
			hands.draw_disk(p, b.box, part.sort)
			continue
		p.rect(&"hole", b.box, Color.TRANSPARENT, 2, 0, 22.0 if b.held else 5.0)
		_draw_machine(p, d, b.box.position, "front")
		p.push(b.box.position)
		MachineArt.of(game.kind(d)).lights(p, game, d, game.kind(d), "front", 0.0)
		p.pop()
		if b.id == App.selected: _ring(p, b.box)

func _draw_trolley(p: Pen) -> void:
	var x := trolley().x - 46
	var w := 612.0
	var f := trolley().y
	var y := f - 92
	for q: float in [x + 52, x + w - 52]:
		p.circle(Vector2(q, f - 27), 27, Look.c.castor)
		p.circle(Vector2(q, f - 27), 10, Look.c.hub)
	p.path(PackedVector2Array([Vector2(x + w - 14, y - 4), Vector2(x + w + 26, y - 330), Vector2(x + w + 2, y - 352)]), Look.c.trolley, 13)
	p.rect(&"enamel", Rect2(x + 24, y + 12, w - 48, 26), Look.c.trolley, 4, 1, 10)
	p.rect(&"rubber", Rect2(x, y, w, 15), Look.c.deck, 5, 1)

func tools() -> Array:
	var out := [{ id = "turn", label = "See rear" if face == "front" else "See front", icon = "turn", run = turn }]
	if face == "rear" and _cables():
		var loose := _cables().any(func(c: Dictionary) -> bool: return not c.tidy)
		out.append({ id = "tidy", label = "Tidy cables" if loose else "Let cables hang", icon = "tidy", run = func() -> void: App.did(game.gear.tidy(rack_id, loose)); App.view_changed.emit() })
	return out
