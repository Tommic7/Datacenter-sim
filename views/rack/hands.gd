class_name RackHands extends RefCounted
## What a hand can work on the machines themselves, without the card: { id, box (mm in the rack), press = Callable }
## for something to press, or { id, box, part = "disk3" } for something to pull out.
## Another part adds its own with App.stage.views.rack.hands.add(func(d, k, face) -> Array): there the box is in mm from the machine's corner.

var view: RackView
var _more: Array[Callable] = []

func _init(of: RackView) -> void: view = of
func add(list: Callable) -> void: _more.append(list)

func on(d: Dictionary) -> Array:
	var g := view.game
	var k := g.kind(d)
	var out := []
	if view.face == "front" and not g.gear.is_strip(d):
		var art: Script = load("res://drawing/machines/server.gd")
		var lamp: Vector2 = art.light_at(k) if k.sort == "server" else Vector2(Catalog.W - 8, k.u * Catalog.U / 2)
		if g.power.inlets(d): out.append({ id = "power", box = Rect2(lamp - Vector2(9, 9), Vector2(18, 18)), press = func() -> void: _power(d.id) })
		if d.get("parts"):
			var front := g.front.now(d)
			var latch := FrontArt.latch_at(k.u)
			if FrontArt.has_cover(front): out.append({ id = "cover", box = Rect2(latch - Vector2(11, 15), Vector2(22, 30)) if FrontArt.shut(d, front) else Rect2(-34, 2, 46, k.u * Catalog.U - 4), press = func() -> void: FrontArt.toggle(d.id) })
			if k.sort == "server" and not FrontArt.shut(d, front): for i: int in art.places(k) - _cards(d) * 3: out.append({ id = "disk%d" % (i + 1), box = art.slot(k, i), part = "disk%d" % (i + 1) })
	elif view.face == "rear" and g.power.tripped(d.id): out.append({ id = "breaker", box = Rect2(8, 48, 30, 30), press = func() -> void: App.did(g.power.reset(d.id), "The breaker is on again.") })
	for more in _more: out.append_array(more.call(d, k, view.face))
	var at := view.origin(d)
	for h: Dictionary in out: h.box.position += at; h.device = d.id
	return out

## The one under a finger. Parts can be worked when they are large enough on the screen, or when their machine was picked first.
func at(p: Vector2, reach: float) -> Dictionary:
	for d: Dictionary in view.here() + view.strips():
		if not view.box_of(d).grow(8).has_point(p) or (view.zoom < 1.1 and App.selected != d.id): continue
		var best := {}
		var near := minf(reach, 12.0) + 0.01
		for h: Dictionary in on(d):
			var out: float = ((p - h.box.get_center()).abs() - h.box.size / 2).max(Vector2.ZERO).length()
			if out < near: near = out; best = h
		if best: return best
	return {}

func _power(id: String) -> void:
	var g := view.game
	var d := g.device(id)
	var on: bool = not d.on
	App.felt.emit("press", id, 1.0)
	if App.did(g.power.switch_on(id, on)) and not on: App.say("%s is off." % d.name, "Switch it on again", func() -> void: App.did(g.power.switch_on(id, true)))

# ---------- disks ----------

static func size_of(sort: String) -> Vector2: return Vector2(40, 33) if sort == "flash" else Vector2(91, 26)
func draw_disk(p: Pen, b: Rect2, sort: String) -> void: load("res://drawing/machines/server.gd").disk(p, b, Look.c.latch_storage if sort == "big" else Look.c.latch_compute)
## A graphics card in front takes the room of three disks, and so does a radiator.
func _cards(d: Dictionary) -> int: return (1 if d.parts.has("loop1") else 0) + d.parts.keys().reduce(func(n: int, at: String) -> int: return maxi(n, BenchPart.number(at)) if BenchPart.goes(at) == "card" else n, 0)
## Disks on the shelf lie on the trolley, where a hand can take them.
func lying() -> Array: return view.game.bench.data.shelf.values().filter(func(p: Dictionary) -> bool: return view.game.bench.sort(p.sort).get("goes") == "disk").slice(0, 16)

## An empty bay under this point that this disk fits: { device, part, box } or {}.
func bay_for(p: Vector2, sort: String) -> Dictionary:
	if view.face != "front": return {}
	for d: Dictionary in view.here():
		if not view.box_of(d).has_point(p) or not d.get("parts"): continue
		if FrontArt.shut(d, view.game.front.now(d)): FrontArt.set_open(d.id, true) # it makes way for a hand with a disk
		var have := view.game.bench.build_of(d)
		var best := {}
		var near := INF
		for h: Dictionary in on(d):
			if not h.has("part") or d.parts.has(h.part): continue
			var far: float = h.box.get_center().distance_to(p)
			if far < near and view.game.bench.misfit(have.case, h.part, sort, have.parts) == "": near = far; best = h
		return best
	return {}
