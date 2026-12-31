class_name BenchView extends View
## The workbench: a machine opened up, with its front, rear and inside next to each other, and the shelf with parts.
## On it lies either a machine the player owns, where every change is real, or a design that is still only a plan.
## What can be selected: "place/cpu1", "shelf/x12", and "place/" for the machine itself.

const U := Catalog.U
const W := Catalog.W
const TILE := Vector2(112, 46)
const WORDS := { cpu = "Processor", mem = "Memory", disk = "Disk", fan = "Fan", psu = "Power supply", card = "Graphics card", ctl = "Disk controller", sec = "Security chip", bay = "Port bay" }

var machine := "" ## id of the machine on the bench, or "" for a plan
var plan: Dictionary = {} ## the build of the plan
var plan_name := ""

var _still: Layer
var _hand: Layer
var _held := {} # { sort, part, from, at }: from is a place, or "" for the shelf
var _drawn: Dictionary = {} # the plan as a machine kind, worked out once
var _drawn_for := 0

func title() -> String: return "Workbench"
func icon() -> String: return "bench"
func order() -> int: return 30

func _ready() -> void:
	Icons.add("bench", "M14.5 5.5a4 4 0 0 0-5 5L3.8 16.2a2 2 0 0 0 2.9 2.9l5.8-5.7a4 4 0 0 0 5-5L15 11l-2-2z")
	add_layer(_draw_back, -10)
	_still = add_layer(_draw_still, 0)
	_hand = add_layer(_draw_hand, 5)
	game.changed.connect(func(_w: String) -> void: if visible: redraw())
	App.selected_changed.connect(func() -> void: if visible: _still.queue_redraw())
	plan = game.catalog.kind("compute").build.duplicate(true)

func enter(where: Dictionary) -> void:
	if where.has("machine"): machine = where.machine
	if where.has("plan"): machine = ""; plan = where.plan.duplicate(true); plan_name = where.get("name", "")
	if not game.device(machine) or not game.device(machine).has("parts"): machine = ""
	(func() -> void: if visible and not App.sheet: App.select("place/")).call_deferred()
	redraw()
func leave() -> void: _held = {}

# ---------- what lies here ----------

func build() -> Dictionary: return game.bench.build_of(game.device(machine)) if game.device(machine) else plan
func thing() -> Dictionary: ## as a machine, for drawing
	if game.device(machine): return game.device(machine)
	var parts := {}
	for place: String in plan.parts: parts[place] = { id = "x0", sort = plan.parts[place], wear = 0.0, broken = false, ports = {}, tune = plan.get("tune", {}).get(place, 0) }
	return { id = "plan", kind = "plan", name = plan_name if plan_name else "New design", rack = "", slot = 0, on = false, broken = false, paint = "", light = "", spec = {}, parts = parts }
func kind() -> Dictionary:
	if game.device(machine): return game.kind(game.device(machine))
	var key := hash([plan, plan_name, game.revision])
	if key != _drawn_for: _drawn = game.bench._shape(plan_name, plan); _drawn.kind = "plan"; _drawn_for = key
	return _drawn
func places() -> Dictionary: return BenchPart.CASES[build().case].places

## A change to the plan. Nothing is paid until it is ordered.
func set_place(place: String, s: String) -> Dictionary:
	if machine: return game.bench.fit(machine, place, s)
	var rest: Dictionary = plan.parts.duplicate()
	rest.erase(place)
	var why := game.bench.misfit(plan.case, place, s, rest)
	if why: return Game.no(why)
	plan.parts[place] = s
	_plan_changed()
	return Game.yes()
func clear_place(place: String) -> Dictionary:
	if machine: return game.bench.take(machine, place)
	plan.parts.erase(place)
	_plan_changed()
	return Game.yes()
func set_case(case: String) -> void:
	var was: Dictionary = plan.parts
	plan = { case = case, guard = plan.guard, parts = {}, tune = {} }
	for place: String in was: if not game.bench.misfit(case, place, was[place], plan.parts): plan.parts[place] = was[place]
	_plan_changed()
	App.stage.fit()
func tune(place: String, level: int) -> Dictionary:
	if machine: return game.bench.tune(machine, place, level)
	var why := game.lock_reason("tool:tune")
	if why: return Game.no(why)
	plan.get_or_add("tune", {})[place] = level
	_plan_changed()
	return Game.yes()
func _plan_changed() -> void:
	var tuned: Dictionary = plan.get_or_add("tune", {})
	for place: String in tuned.keys(): if not plan.parts.has(place) or not game.bench.can_tune(plan.parts[place]) or tuned[place] == 0: tuned.erase(place)
	var disks: int = plan.parts.keys().filter(func(p: String) -> bool: return p.begins_with("disk")).size()
	plan.guard = clampi(plan.guard, 0, maxi(0, disks - 1))
	redraw()
	App.selected_changed.emit() # the card shows the plan too

# ---------- where things are ----------

func upright() -> bool: return App.stage != null and App.stage.free.size.x < App.stage.free.size.y * 1.15
func _h() -> float: return BenchPart.CASES[build().case].u * U
func has_inside() -> bool: return places().get("cpu", 0) > 0
func front_at() -> Vector2: return Vector2.ZERO
func rear_at() -> Vector2: return Vector2(0, _h() + 40) if has_inside() else Vector2.ZERO
func inside_at() -> Vector2: return Vector2(0, _h() * 2 + 80) if upright() else Vector2(W + 50, 0)
func inside_size() -> Vector2: return Vector2(W, 342 if places().get("card", 0) else 240) if has_inside() else Vector2.ZERO
func shelf_at() -> Vector2: return Vector2(0, inside_at().y + inside_size().y + 40 if upright() and has_inside() else rear_at().y + _h() + 40)
func shelf_box() -> Rect2: return Rect2(shelf_at(), Vector2(W, maxf(TILE.y + 20, ceilf(shelf().size() / 4.0) * (TILE.y + 8) + 12)))
func shelf() -> Array: return game.bench.data.shelf.values()

func home() -> Rect2:
	var r := Rect2(0, 0, W, 10).merge(shelf_box())
	if has_inside(): r = r.merge(Rect2(inside_at(), inside_size()))
	return r.grow_individual(16, 34, 16, 14)
func bounds() -> Rect2: return home().grow(200)
func zooms() -> Vector2: return Vector2(0.3, 8)
func resized() -> void: redraw()

## The box of one place, wherever it is on the bench.
func place_box(place: String) -> Rect2:
	var goes := BenchPart.goes(place)
	var i := BenchPart.number(place) - 1
	var n: int = places().get(goes, 0)
	if i < 0 or i >= n: return Rect2()
	var o := inside_at()
	match goes:
		"disk":
			var r: Rect2 = load("res://drawing/machines/server.gd").slot({ u = BenchPart.CASES[build().case].u, drives = n, build = { case = build().case } }, i)
			return Rect2(r.position + front_at(), r.size)
		"psu":
			if not has_inside(): return Rect2(rear_at() + Vector2(21 + i * 34, 6), Vector2(33, U - 12))
			return Rect2(rear_at() + Vector2(22 + i * 78, _h() - U + 3.5), Vector2(74, U - 7))
		"bay": return Rect2(rear_at() + BenchPart.bay_at(build().case, i + 1) + Vector2(-3 if has_inside() else -1.2, 3.5), Vector2(46 if has_inside() else 42.5, U - 7))
		"fan": return Rect2(o + Vector2(14 + i * (W - 28) / n, 12), Vector2((W - 28) / n - 6, 46))
		"mem": return Rect2(o + Vector2(14 + (i % 8) * (W - 28) / 8, 70 + (i / 8) * 30), Vector2((W - 28) / 8 - 6, 24))
		"cpu": return Rect2(o + Vector2(14 + i * 140, 136), Vector2(130, 86))
		"ctl": return Rect2(o + Vector2(300, 136), Vector2(82, 86))
		"sec": return Rect2(o + Vector2(392, 136), Vector2(W - 406, 86))
		"card": return Rect2(o + Vector2(14 + i * (W - 28) / n, 236), Vector2((W - 28) / n - 6, 92))
	return Rect2()
func every_place() -> Array:
	var out := []
	for goes: String in places(): for i in places()[goes]: out.append("%s%d" % [goes, i + 1])
	return out
func tile_box(i: int) -> Rect2: return Rect2(shelf_at() + Vector2(10 + (i % 4) * (TILE.x + 5), 10 + (i / 4) * (TILE.y + 8)), TILE)

## A graphics card covers disks, so those places are gone while it is there.
func covered(place: String) -> bool:
	if BenchPart.goes(place) not in ["disk", "card"] or build().parts.has(place): return false
	var disks := BenchPart.number(place) if place.begins_with("disk") else 0
	var cards := BenchPart.number(place) if place.begins_with("card") else 0
	for p: String in build().parts:
		if p.begins_with("disk"): disks = maxi(disks, BenchPart.number(p))
		elif p.begins_with("card"): cards = maxi(cards, BenchPart.number(p))
	return disks + cards * 3 > places().disk

func pick(p: Vector2, reach: float) -> String:
	var best := "place/"
	var near := minf(reach, 14.0) + 0.01
	for place: String in every_place():
		var gap := _gap(place_box(place), p)
		if gap < near: near = gap; best = "place/" + place
	var all := shelf()
	for i in all.size(): if _gap(tile_box(i), p) < near: near = _gap(tile_box(i), p); best = "shelf/" + all[i].id
	return best
static func _gap(r: Rect2, p: Vector2) -> float: return ((p - r.get_center()).abs() - r.size / 2).max(Vector2.ZERO).length()

func place_of(id: String) -> Rect2:
	if id.begins_with("place/") and id != "place/": return place_box(id.trim_prefix("place/"))
	var all := shelf()
	for i in all.size(): if "shelf/" + all[i].id == id: return tile_box(i)
	return Rect2()

# ---------- hands ----------

func grab(p: Vector2, reach: float) -> bool:
	var id := pick(p, minf(reach, 6))
	if id.begins_with("shelf/"):
		var part: Dictionary = game.bench.data.shelf[id.trim_prefix("shelf/")]
		_held = { sort = part.sort, part = part, from = "", at = p }
	else:
		var place := id.trim_prefix("place/")
		if not build().parts.has(place): return false
		_held = { sort = build().parts[place], part = thing().parts[place], from = place, at = p }
	App.felt.emit("grab", id, 0.5)
	App.select("place/")
	redraw()
	return true
func drag(p: Vector2) -> void:
	_held.at = p
	_hand.queue_redraw()
func drop(p: Vector2) -> void:
	var h := _held
	_held = {}
	if h and p.is_finite():
		var to := _target(p, h)
		if to and to != h.from:
			if machine: App.did(game.bench.put(h.part.id, machine, to))
			else:
				if h.from: plan.parts.erase(h.from)
				var level: int = plan.get("tune", {}).get(h.from, 0)
				if level: plan.tune[to] = level
				App.did(set_place(to, h.sort))
			App.felt.emit("thud", to, 0.4)
			App.select("place/" + to)
		elif not to and h.from and _gap(place_box(h.from), p) > 40: App.did(clear_place(h.from)) # laid beside the machine
	redraw()

func _can(place: String, h: Dictionary) -> bool:
	var rest: Dictionary = build().parts.duplicate()
	if h.from: rest.erase(h.from)
	return not rest.has(place) and game.bench.misfit(build().case, place, h.sort, rest) == ""
func _target(p: Vector2, h: Dictionary) -> String:
	var best := ""
	var near := 24.0
	for place: String in every_place(): if _can(place, h) and _gap(place_box(place), p) < near: near = _gap(place_box(place), p); best = place
	return best

func tools() -> Array:
	if not machine: return []
	return [{ id = "plan", label = "New design", icon = "plus", run = func() -> void: App.stage.go("bench", { plan = game.catalog.kind("compute").build, fit = true }) }]

# ---------- drawing ----------

func _draw_back(p: Pen) -> void:
	var r := bounds().grow(6000)
	p.rect(&"floor", r, Look.shade(Look.c.floor, 0.02 if Look.night else -0.03))
	p.rect(&"rubber", home().grow(24), Look.shade(Look.c.floor, 0.07 if Look.night else 0.4), 22, 0, 14) # the mat

func _title(p: Pen, at: Vector2, text: String) -> void: p.text(text, at + Vector2(2, -13), 13, Look.c.soft, -1, 600)

func _draw_still(p: Pen) -> void:
	var d := thing()
	var k := kind()
	var art := MachineArt.of(k)
	if has_inside():
		_title(p, front_at(), "Front")
		p.push(front_at())
		art.front(p, game, d, k)
		p.pop()
	_title(p, rear_at(), "Rear")
	p.push(rear_at())
	art.rear(p, game, d, k)
	p.pop()
	if has_inside():
		_title(p, inside_at(), "Inside")
		p.rect(&"steel", Rect2(inside_at(), inside_size()), Look.c.metal, 6, 1.5, 6)
		p.rect(&"plastic", Rect2(inside_at() + Vector2(8, 64), inside_size() - Vector2(16, 72)), Color("#23443a"), 4)
	for place: String in every_place():
		var r := place_box(place)
		var part: Dictionary = d.parts.get(place, {})
		if _held.get("from") == place: part = {}
		var on_face := BenchPart.goes(place) in ["disk", "psu", "bay"] # these are drawn by the machine itself
		if part and not on_face: PartArt.draw(p, game.bench.sort(part.sort), r, part)
		elif part and part.broken: PartArt.draw(p, game.bench.sort(part.sort), r, part)
		elif not part: _empty(p, r, covered(place), BenchPart.goes(place))
		if App.selected == "place/" + place: _ring(p, r)
	_title(p, shelf_at(), "Shelf")
	p.rect(&"enamel", shelf_box(), Look.c.sunken, 6, -1)
	var all := shelf()
	if not all: p.text("Parts you take out land here", shelf_box().get_center(), 13, Look.c.soft, 0)
	for i in all.size():
		if _held.get("part", {}).get("id") == all[i].id: continue
		PartArt.draw(p, game.bench.sort(all[i].sort), tile_box(i), all[i])
		if App.selected == "shelf/" + all[i].id: _ring(p, tile_box(i))

func _empty(p: Pen, r: Rect2, shut: bool, goes: String) -> void:
	p.rect(&"hole", r, Look.c.hole, 3, -0.8)
	if shut: p.line(r.position + Vector2(4, r.size.y / 2), r.end - Vector2(4, r.size.y / 2), Color(1, 1, 1, 0.15), 2); return
	p.outline(r.grow(-1), Color(1, 1, 1, 0.28), maxf(0.8, p.px), 3)
	if r.size.x > 60 and r.size.y > 40: p.text(WORDS[goes], r.get_center(), 9.5, Color(1, 1, 1, 0.7), 0, 500, r.size.x - 6)
	else:
		var s := minf(r.size.x, r.size.y) * 0.16
		p.line(r.get_center() - Vector2(s, 0), r.get_center() + Vector2(s, 0), Color(1, 1, 1, 0.55), 1.2)
		p.line(r.get_center() - Vector2(0, s), r.get_center() + Vector2(0, s), Color(1, 1, 1, 0.55), 1.2)
func _ring(p: Pen, r: Rect2) -> void: p.outline(r.grow(2.5 * p.px), Look.c.accent, 3 * p.px, 4 * p.px)

func _draw_hand(p: Pen) -> void:
	if not _held: return
	for place: String in every_place(): if _can(place, _held): p.outline(place_box(place), Look.c.accent, maxf(1.4, 2 * p.px), 3)
	var to := _target(_held.at, _held)
	if to: p.rect(&"glass", place_box(to), Color(Look.c.accent, 0.35), 3)
	var size: Vector2 = place_box(_held.from).size if _held.from else TILE
	var r := Rect2(_held.at - size / 2, size)
	p.rect(&"hole", r, Color.TRANSPARENT, 3, 0, 12)
	PartArt.draw(p, game.bench.sort(_held.sort), r, _held.part)
