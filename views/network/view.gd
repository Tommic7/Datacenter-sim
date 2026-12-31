class_name NetworkView extends View
## The network as a map: who is plugged into what, and every message on its way. Tap a box or a cable to see its card.
## Drag from one box to another to hang a cable between them.

var map := NetMap.new()
var ride := {} ## following one message: { from, to, stops, i, k, speed }
var _key := ""
var _glide := {} # id -> Spring for x and y, so boxes slide to a new place
var _still: Layer
var _small: Array = []
var _next := 0.0
var _pull := {} # { from, at, to }
var time := 0.0

func title() -> String: return "Network"
func icon() -> String: return "network"
func order() -> int: return 30
func tools() -> Array:
	return [{ id = "wifi", label = "Wi-Fi", icon = "wifi", run = func() -> void: App.go("wifi") }, { id = "nets", label = "Networks", icon = "layers", run = func() -> void: App.open_sheet("networks") }]

func _init() -> void:
	Icons.add("wifi", "M3 9.5a13 13 0 0 1 18 0M6.2 13a8.4 8.4 0 0 1 11.6 0M9.3 16.4a4 4 0 0 1 5.4 0M12 20h.01")
	Icons.add("letter", "M3 6h18v13H3zM3.5 7l8.500 6.500L20.500 7")
	Icons.add("layers", "M12 3 3 8l9 5 9-5zM3 12.5l9 5 9-5M3 17l9 5 9-5")

func _ready() -> void:
	_still = add_layer(_draw_map, 0)
	add_layer(_draw_moving, 5, true)
	game.changed.connect(func(_w: String) -> void: if visible: _sync())
	game.happened.connect(_told)
	App.selected_changed.connect(func() -> void:
		if App.selected != "message": stop_ride()
		_still.queue_redraw())

func enter(_where: Dictionary) -> void:
	_glide = {}
	_sync(true)
func leave() -> void:
	stop_ride()
	_small = []
func resized() -> void: if map.narrow != _is_narrow(): _sync(true)
func _is_narrow() -> bool: return App.stage.free.size.x < 620 and App.stage.free.size.y > App.stage.free.size.x * 0.8

const READABLE := 0.75 ## at a smaller zoom than this the words on the map cannot be read
func home() -> Rect2:
	var all := map.whole().grow_individual(24, 24, 24, 24)
	var room := App.stage.free.size
	if not map.boxes.has(App.selected) or room.x <= 0 or minf(room.x / all.size.x, room.y / all.size.y) >= READABLE * 0.85: return all
	# beside an open card a big map would be tiny, so look at what is chosen and what is around it
	var part := Rect2(Vector2.ZERO, (room / READABLE).min(all.size))
	part.position = (map.boxes[App.selected].get_center() - part.size / 2).clamp(all.position, all.end - part.size)
	return part
func bounds() -> Rect2: return map.whole().grow(224)
func zooms() -> Vector2: return Vector2(0.12, 4)

func _sync(fresh := false) -> void:
	map.build(game, _is_narrow())
	for id: String in map.boxes:
		var to: Vector2 = map.boxes[id].position
		if fresh or not _glide.has(id): _glide[id] = [Spring.new(to.x, 130, 20), Spring.new(to.y, 130, 20)]
		_glide[id][0].goal = to.x
		_glide[id][1].goal = to.y
	for id: String in _glide.keys(): if not map.boxes.has(id): _glide.erase(id)
	var key := str(map.whole())
	if key != _key and framed and App.stage and App.stage.now == self: App.stage.fit(not fresh)
	_key = key
	if ride: _tell_again()
	redraw()
func _box(id: String) -> Rect2: return Rect2(Vector2(_glide[id][0].x, _glide[id][1].x), NetMap.BOX) if _glide.has(id) else map.boxes.get(id, Rect2())

func pick(p: Vector2, reach: float) -> String:
	for id: String in map.boxes: if map.boxes[id].has_point(p): return id
	var way := map.near(p, maxf(reach, 6.0))
	if way.begins_with("wan:"): return way.substr(4)
	if way.begins_with("air:"): return way.substr(4)
	if way: return way
	for id: String in map.boxes: if map.boxes[id].grow(reach).has_point(p): return id
	return ""
func place_of(id: String) -> Rect2:
	if map.boxes.has(id): return map.boxes[id]
	if ":" in id: return map.boxes.get(game.gear.owner(id).get("id", ""), Rect2())
	if not map.ways.has(id): return Rect2()
	var r := Rect2(map.ways[id].pts[0], Vector2.ONE)
	for q: Vector2 in map.ways[id].pts: r = r.expand(q)
	return r
func bring(id: String) -> bool: return id == Net.INTERNET or game.part("wireless").data.clients.has(id) if App.stage.now != self else place_of(id).size != Vector2.ZERO

func tap(p: Vector2, reach: float) -> void:
	var id := pick(p, reach)
	if ride.get("asking", false):
		if map.boxes.has(id) and id != ride.from and (id == Net.INTERNET or game.network.net().iface(id)): follow(ride.from, id)
		else: App.say("Pick a server, or somebody on Wi-Fi.")
		return
	App.select(id)

# ---------- a cable from box to box ----------

func grab(p: Vector2, _reach: float) -> bool:
	for id: String in map.boxes: if map.boxes[id].has_point(p) and game.device(id):
		_pull = { from = id, at = p, to = "" }
		App.select("")
		return true
	return false
func drag(p: Vector2) -> void:
	_pull.at = p
	_pull.to = ""
	for id: String in map.boxes: if id != _pull.from and map.boxes[id].grow(8).has_point(p): _pull.to = id
func drop(p: Vector2) -> void:
	var h := _pull
	_pull = {}
	if p.is_finite() and h.get("to", ""): join(h.from, h.to)
	redraw()

func join(a: String, b: String) -> void:
	var patching: PatchingPart = game.part("patching")
	var r := patching.between(a, b)
	if r.ok: App.did(game.gear.connect_ports(r.from, r.to), "Connected.")
	elif r.get("ap", ""): App.say(r.why, "Show me how", func() -> void: App.select(r.ap))
	else: App.say(r.why)

# ---------- following one message ----------

## It waits at every stop, until the player goes on.
func follow(from: String, to := Net.INTERNET) -> void:
	var speed: float = ride.get("speed", game.state.speed)
	if App.stage.now != self: App.go("network")
	ride = { from = from, to = to, stops = game.network.tell(from, to), i = 0, k = 1.0, speed = speed, asking = false }
	game.state.speed = 0.0
	_small = []
	App.select("message")
	App.selected_changed.emit()
	_aim()
func ask_where() -> void:
	ride.asking = true
	App.selected_changed.emit()
	App.stage.fit()
func step(by: int) -> void:
	if not ride: return
	if ride.k < 1.0: ride.k = 1.0
	else:
		var i := clampi(ride.i + by, 0, ride.stops.size() - 1)
		ride.k = 0.0 if i > ride.i and not Player.get_set("calm") else 1.0
		ride.i = i
	_aim()
	App.selected_changed.emit()
func stop_ride() -> void:
	if not ride: return
	if game.state.speed == 0.0: game.state.speed = ride.speed
	ride = {}
	App.selected_changed.emit()
func _tell_again() -> void: # something changed under way
	ride.stops = game.network.tell(ride.from, ride.to)
	ride.i = clampi(ride.i, 0, maxi(0, ride.stops.size() - 1))
	if not ride.stops: stop_ride()
func _where() -> Vector2:
	if not ride or not ride.stops: return Vector2.INF
	var stop: Dictionary = ride.stops[ride.i]
	if ride.k < 1.0 and ride.i > 0:
		var at := map.along(stop.link, ride.stops[ride.i - 1].node, ride.k)
		if at.is_finite(): return at
	return Vector2(map.boxes[stop.node].get_center().x, map.boxes[stop.node].position.y) if map.boxes.has(stop.node) else Vector2.INF
func _aim() -> void:
	var stop: Dictionary = ride.stops[ride.i]
	var r: Rect2 = map.boxes.get(stop.node, Rect2())
	if not r.size: return
	if ride.i > 0 and map.boxes.has(ride.stops[ride.i - 1].node): r = r.merge(map.boxes[ride.stops[ride.i - 1].node])
	App.stage.look_at_box(r.grow(90), true, 1.7)

# ---------- everyday traffic ----------

func _process(dt: float) -> void:
	time += dt
	var moved := false
	for s: Array in _glide.values(): for q: Spring in s: moved = q.step(dt) or moved
	if moved: _still.queue_redraw()
	if ride and ride.k < 1.0:
		ride.k = minf(1.0, ride.k + dt / 0.8)
		if ride.k == 1.0: App.selected_changed.emit()
	_everyday(dt)
func _everyday(dt: float) -> void:
	var speed: float = game.state.speed
	if Player.get_set("calm") or ride or speed == 0: _small = []; return
	_next -= dt
	if _next < 0 and _small.size() < 24:
		var all: Array = game.network.net().ifaces.keys().filter(func(id: String) -> bool: return not id.ends_with(".m"))
		_next = clampf(6.0 / maxf(1, all.size()), 0.12, 0.8)
		if all:
			var r := game.network.ping(all.pick_random())
			if r.ok and r.path.size() > 1:
				var path: Array = r.path.duplicate()
				if randf() < 0.5: # an answer, coming back
					path = []
					for i in range(r.path.size() - 1, -1, -1): path.append({ node = r.path[i].node, link = r.path[i + 1].link if i < r.path.size() - 1 else "" })
				_small.append({ path = path, leg = 0, k = 0.0 })
	for s: Dictionary in _small:
		s.k += dt / 0.45
		if s.k >= 1: s.k = 0.0; s.leg += 1
	_small = _small.filter(func(s: Dictionary) -> bool: return s.leg < s.path.size() - 1)

func _told(what: String, info: Dictionary) -> void:
	match what:
		"hackers_warn", "hackers_in": App.say("%s %s" % [info.text, info.fix], "Show it", func() -> void: App.go("network"); App.show_thing(info.gap.get("cable", info.line)))
		"firewall_worn": App.say("%s is wearing out in the warm air." % game.device(info.device).name, "Show it", func() -> void: App.show_thing(info.device))
		"firewall_dead": App.say("%s has worn out. Nothing gets through it." % game.device(info.device).name, "Show it", func() -> void: App.show_thing(info.device))

# ---------- drawing ----------

func _draw_map(p: Pen) -> void:
	var n := game.network.net()
	if not is_nan(map.apart):
		var w := map.whole()
		p.line(Vector2(w.position.x, map.apart), Vector2(w.end.x, map.apart), Look.c.line, 1.5)
		p.text("Not connected", Vector2(map.apart_from, map.apart + 17), 16, Look.c.soft, -1, 600)
	var lit := {}
	for s: Dictionary in ride.get("stops", []).slice(1, ride.get("i", 0) + 1): lit[s.link] = true
	for pass_ in 2: for id: String in map.ways:
		if (App.selected == id or lit.has(id)) == (pass_ == 1): _draw_way(p, id, n, lit.has(id) or App.selected == id)
	for id: String in map.boxes: _draw_box(p, id, n)

func _way_state(id: String, n: Net) -> String: ## "up", "waits" or "down"
	if id.begins_with("air:"): return "up"
	if id.begins_with("wan:"):
		if n.node.get(id.substr(4), {}).get("cut", false): return "down"
		return "up" if n.wan().get("out", "") == id or not n.wan() else "waits"
	if not n.live(n.link(id)): return "down"
	return "waits" if n.standby(id) or _spare_line(id, n) else "up"
func _spare_line(id: String, n: Net) -> bool: # a cable that belongs to an outside line nobody uses now
	var way := n.wan()
	var l := n.link(id)
	if not way or not l or l.id == way.link: return false
	return [l.a, l.b].any(func(r: String) -> bool: return n.node.get(n.node_id(r), {}).get("kind", "") == "patch")

func _draw_way(p: Pen, id: String, n: Net, chosen: bool) -> void:
	var w: Dictionary = map.ways[id]
	var pts := _moved(w)
	var state := _way_state(id, n)
	var c := game.cable(id)
	var colour: Color = Look.cable(game, c) if c else Look.c.carrier if id.begins_with("wan:") else Look.c.soft
	var wide := 5.5 if id.begins_with("wan:") or (c and c.type == "fibre") else 3.6
	if chosen: p.path(pts, Look.c.wall.lerp(Look.c.accent, 0.35), wide + 9)
	if state == "up" and not id.begins_with("air:"):
		p.path(pts, Look.shade(colour, -0.25), wide)
		p.path(_shifted(pts, Vector2(0, -0.5)), colour, wide - 1.2)
	else: _dashes(p, pts, Look.c.warn if state == "down" else Color(colour, 0.75), 2.6, 1.0 if id.begins_with("air:") else 8.0)
	if state == "down":
		var at := map.along(id, w.a, 0.5)
		p.circle(at, 8.5, Look.c.warn)
		for s: float in [-1.0, 1.0]: p.line(at + Vector2(-3.2, -3.2 * s), at + Vector2(3.2, 3.2 * s), Color.WHITE, 2.2)
func _shifted(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array: return Transform2D(0, by) * pts
func _moved(w: Dictionary) -> PackedVector2Array: # while boxes slide, their cables stretch along
	var a: Vector2 = _box(w.a).position - map.boxes[w.a].position
	var b: Vector2 = _box(w.b).position - map.boxes[w.b].position
	if a.length() + b.length() < 0.5: return w.pts
	var flip: bool = not map.boxes[w.a].grow(1).has_point(w.pts[0])
	var out := PackedVector2Array()
	for i in w.pts.size():
		var t: float = i / float(w.pts.size() - 1)
		out.append(w.pts[i] + (b.lerp(a, t) if flip else a.lerp(b, t)))
	return out
func _dashes(p: Pen, pts: PackedVector2Array, colour: Color, wide: float, long: float) -> void:
	var left := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var d := a.distance_to(pts[i])
		var to := (pts[i] - a).normalized()
		while left < d:
			var e := minf(d, left + long)
			if long < 2: p.circle(a + to * left, wide * 0.7, colour)
			else: p.path(PackedVector2Array([a + to * left, a + to * e]), colour, wide)
			left += long + 7
		left -= d

const FACE := 0.345 ## how large a machine's front is on its box

func _draw_box(p: Pen, id: String, n: Net) -> void:
	var r := _box(id)
	var d := game.device(id)
	var node: Dictionary = n.node.get(id, {})
	var chosen: bool = App.selected == id or (ride and ride.k == 1.0 and ride.stops and ride.stops[ride.i].node == id)
	p.rect(&"enamel", r, Look.c.panel, 14, 0, 9)
	if chosen: p.outline(r.grow(1.5), Look.c.accent, 3, 15)
	p.push(r.position)
	var left := 14.0
	var y := 48.0
	if id == Net.INTERNET: _draw_globe(p, Vector2(32, 40), 17); left = 62; y = 31
	elif not d: draw_person(p, game.part("wireless").data.clients[id].kind, Vector2(32, 40), 34); left = 62; y = 31
	elif game.kind(d).get("radio", false): draw_puck(p, Vector2(32, 40), 19, game.power.running(d)); left = 62; y = 31
	else:
		var k := game.kind(d)
		var s := FACE if k.u < 2 else FACE * 0.66
		p.push(Vector2((NetMap.BOX.x - Catalog.W * s) / 2, 20 - k.u * Catalog.U * s / 2), Vector2.ONE * s)
		var px := p.px
		p.px = px / s # small print on the front is left out when it cannot be read
		MachineArt.of(k).front(p, game, d, k)
		MachineArt.of(k).lights(p, game, d, k, "front", 0.0)
		p.px = px
		p.pop()
	var state := _health(id, n, d)
	p.lamp(Vector2(left + 4, y), 3.6, { good = Look.c.live, bad = Look.c.warn, off = Look.c.off }[state])
	p.text(_name(id, node, d), Vector2(left + 15, y), 17, Look.c.ink, -1, 600, NetMap.BOX.x - left - 24)
	p.text(_line(id, n, d), Vector2(left, y + 19), 14.5, Look.c.soft, -1, 500, NetMap.BOX.x - left - 10)
	p.pop()

func _name(id: String, node: Dictionary, d: Dictionary) -> String:
	return "Internet" if id == Net.INTERNET else d.name if d else game.part("wireless").data.clients[id].name if game.part("wireless").data.clients.has(id) else node.get("name", id)
func _health(id: String, n: Net, d: Dictionary) -> String:
	if id == Net.INTERNET: return "good" if game.network.exposure().all(func(l: Dictionary) -> bool: return "breakin" in l.stops) else "bad"
	if not d: return "good" if game.network.ping(id).ok else "off" if not n.iface(id).get("air") else "bad"
	if game.part("hackers").borrowed(id) or game.part("hackers").flooded(id): return "bad"
	if game.network.is_line(d): return "good" if game.network.online(d) else "bad"
	if not d.on and not game.network.fed(d) and not d.broken: return "off"
	return "good" if game.network.online(d) else "bad"
func _line(id: String, n: Net, d: Dictionary) -> String:
	if id == Net.INTERNET:
		var open := game.network.exposure().filter(func(l: Dictionary) -> bool: return "breakin" not in l.stops).size()
		return ("No line yet" if not game.network.exposure() else "Checked") if not open else "Nobody checks it" if game.network.exposure().size() == 1 else "%d lines unchecked" % open
	var a: Dictionary = game.network.address(id)
	if not d: return (a.get("ip", "") if a.get("ip", "") else "No address") if n.iface(id).get("air") else "No signal"
	if game.part("hackers").borrowed(id): return "Works for somebody else"
	if game.part("hackers").flooded(id): return "Full of rubbish"
	var needs: String = game.network.needs(d)
	if needs and not game.network.online(d): return needs
	if game.kind(d).get("radio", false): var s: Dictionary = game.part("wireless").settings(id); return "%s, channel %d" % [Wifi.BAND[s.band].name, s.ch]
	if game.network.is_line(d): return "Used now" if n.wan().get("node", "") == id else "Ready to take over"
	if game.network.is_wall(d): return "Checks what comes in"
	if a.get("ip", ""): return "%s  %s" % [a.ip, "" if game.network.managed() or not game.network.network(game.network.lan(id)) else game.network.network(game.network.lan(id)).name]
	return "Joins your networks" if game.network.routes(d) else "%d of %d ports in use" % [game.network.ports(d).filter(func(r: String) -> bool: return game.gear.far_end(r) != "").size(), game.network.ports(d).size()]

static func _draw_globe(p: Pen, at: Vector2, r: float) -> void:
	p.circle(at, r, Look.c.carrier)
	p.circle(at, r - 1.8, Look.shade(Look.c.carrier, 0.78 if not Look.night else -0.6))
	for x: float in [0.0, 0.5, 1.0]: # meridians
		var pts := PackedVector2Array()
		for i in 41: pts.append(at + Vector2(cos(i * TAU / 40) * r * 0.92 * x, sin(i * TAU / 40) * r * 0.92))
		if x < 1: p.path(pts, Look.c.carrier, 1.5)
	for y: float in [-0.42, 0.0, 0.42]: p.line(at + Vector2(-sqrt(1 - y * y) * r * 0.92, y * r), at + Vector2(sqrt(1 - y * y) * r * 0.92, y * r), Look.c.carrier, 1.5)
## An access point as it hangs on the ceiling.
static func draw_puck(p: Pen, at: Vector2, r: float, on: bool) -> void:
	p.rect(&"plastic", Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2), Color("#f7f8fa"), r, 0, r * 0.35)
	p.circle(at, r, Color("#c5cad3"))
	p.circle(at - Vector2(0, r * 0.03), r * 0.955, Color("#f7f8fa"))
	p.circle(at, r * 0.6, Color("#e4e7ec"))
	p.circle(at, r * 0.57, Color("#fbfbfc"))
	p.lamp(at + Vector2(0, r * 0.3), r * 0.075, Look.c.live if on else Look.c.off)
## The things people carry: laptop, phone, tablet, sensor.
static func draw_person(p: Pen, kind: String, at: Vector2, size: float) -> void:
	p.push(at, Vector2.ONE * size / 100)
	var body := Color("#4a505e")
	var glass := Color("#bcd6ea")
	match kind:
		"laptop":
			p.rect(&"plastic", Rect2(-44, -42, 88, 62), body, 7, 0, 5)
			p.rect(&"glass", Rect2(-38, -36, 76, 49), glass, 3)
			p.rect(&"glass", Rect2(-30, -27, 34, 5), Color(Color.WHITE, 0.75), 2.5)
			p.rect(&"glass", Rect2(-30, -16, 50, 5), Color(Color.WHITE, 0.5), 2.5)
			p.rect(&"steel", Rect2(-55, 20, 110, 10), Color("#c9cdd5"), 5)
			p.rect(&"steel", Rect2(-13, 20, 26, 4), Color("#a3a9b5"), 2)
		"sensor":
			p.rect(&"plastic", Rect2(-26, -38, 40, 76), Color("#f4f5f7"), 10, 0, 6)
			p.rect(&"plastic", Rect2(18, -30, 14, 60), Color("#dfe2e8"), 5, 0, 4)
			p.circle(Vector2(-6, -18), 5, Look.c.live)
			p.rect(&"plastic", Rect2(-16, 14, 20, 4), Color("#cfd3db"), 2)
		_:
			var w := 54.0 if kind == "phone" else 76.0
			p.rect(&"plastic", Rect2(-w / 2, -50, w, 100), body, 12, 0, 5)
			p.rect(&"glass", Rect2(-w / 2 + 5, -45, w - 10, 90), glass, 8)
			p.rect(&"plastic", Rect2(-9, -41, 18, 5), body, 2.5)
			for i in 3: p.rect(&"glass", Rect2(-w / 2 + 12, -24 + i * 15, (w - 24) * [0.9, 0.6, 0.75][i], 6), Color(Color.WHITE, 0.65), 3)
			p.rect(&"glass", Rect2(-10, 38, 20, 3), Color(body, 0.6), 1.5)
	p.pop()

func _draw_moving(p: Pen) -> void:
	var n := game.network.net()
	for s: Dictionary in _small:
		var at := map.along(s.path[s.leg + 1].link, s.path[s.leg].node, s.k)
		if at.is_finite(): p.circle(at, 3.4, Look.c.panel); p.circle(at, 2.5, Look.c.ink)
	for j: Dictionary in game.part("traffic").mail.jobs: for q: Dictionary in j.air:
		var at := map.along(q.path[q.leg + 1].link, q.path[q.leg].node, q.k)
		if at.is_finite(): draw_letter(p, at, 0.6, Look.c.accent)
	if n.storm.on: # the same messages race round and round. Drawn from the clock, never one by one
		for id: String in n.storm.links: if map.ways.has(id): for i in 9:
			var at := map.along(id, map.ways[id].a, fposmod(i / 9.0 + time * (0.9 if i % 2 else -0.7), 1.0))
			p.circle(at, 3.4, Look.c.warn)
	var at := _where()
	if at.is_finite():
		var stop: Dictionary = ride.stops[ride.i]
		draw_letter(p, at, 1.0, Look.c.warn if ride.k == 1.0 and stop.why else Look.c.accent, stop.why and ride.k == 1.0)
	if _pull:
		var from := _box(_pull.from).get_center()
		var to: Vector2 = _pull.at
		if _pull.to: p.outline(_box(_pull.to).grow(4), Look.c.accent, 3, 17); to = _box(_pull.to).get_center()
		var sag := from.lerp(to, 0.5) + Vector2(0, 30 + from.distance_to(to) * 0.12)
		var pts := PackedVector2Array()
		for i in 25: pts.append(from.lerp(sag, i / 24.0).lerp(sag.lerp(to, i / 24.0), i / 24.0))
		p.path(pts, Look.c.accent, 4)

static func draw_letter(p: Pen, at: Vector2, size: float, colour: Color, stuck := false) -> void:
	p.push(at, Vector2.ONE * size)
	p.rect(&"plastic", Rect2(-16, -11, 32, 22), colour, 5, 0, 5)
	if stuck: for s: float in [-1.0, 1.0]: p.line(Vector2(-5, -5 * s), Vector2(5, 5 * s), Color.WHITE, 2.4)
	else: p.to.draw_polyline(PackedVector2Array([Vector2(-10, -5), Vector2(0, 2.5), Vector2(10, -5)]), Color.WHITE, 2.0, true)
	p.pop()
