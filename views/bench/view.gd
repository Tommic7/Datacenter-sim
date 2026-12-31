class_name BenchView extends View
## The workbench: a machine opened up, with its front, rear and inside next to each other, and the shelf with parts.
## On it lies either a machine the player owns, where every change is real, or a design that is still only a plan.
## A second machine can lie next to it, to move parts between the two.
## What can be selected: "place/cpu1", "shelf/x12", and "place/" for the machine itself. "other/cpu1" is a place in the second machine:
## a tap there makes that one the machine the card is about.

const U := Catalog.U
const W := Catalog.W
const TILE := Vector2(112, 58)
const WORDS := { cpu = "Processor", mem = "Memory", disk = "Disk", fan = "Fan", psu = "Power supply", card = "Graphics card", ctl = "Disk controller", sec = "Security chip", bay = "Port bay", cool = "Cooler", cardcool = "Cooler", loop = "Pump and radiator", screen = "Small screen" }
const ON_TOP := ["cool", "cardcool"] ## these stand on another part, in the same box
const ON_FACE := ["disk", "psu", "bay", "screen"] ## these are drawn by the machine itself

var beds: Array = [""] ## one or two ids of machines. "" is a plan
var cur := 0 ## the bed the card is about
var plan: Dictionary = {} ## the build of the plan
var plan_name := ""
var machine: String: ## id of the machine the card is about, or "" for a plan
	get: return beds[cur]
var brushing := false
var punching := false ## a finger on the front makes holes in its cover

var _still: Layer
var _live: Layer
var _dirt: Layer
var _hand: Layer
var _held := {} # { sort, part, from, bed, at }: from is a place, or "" for the shelf
var _drawn: Dictionary = {} # the plan as a machine kind, worked out once
var _drawn_for := 0
var _lifts := {} # "0 cpu1" -> Spring: a cooler rises when its chip is picked
var _iron := {} # { cap, t }: a capacitor being replaced
var _puffs: Array = [] # dust in the air: { at, v, life }
var _hole := "" # what a stroke on the cover does: "1" makes holes, "0" fills them
var _time := 0.0

func title() -> String: return "Workbench"
func icon() -> String: return "bench"
func order() -> int: return 30

func _ready() -> void:
	Icons.add("bench", "M14.5 5.5a4 4 0 0 0-5 5L3.8 16.2a2 2 0 0 0 2.9 2.9l5.8-5.7a4 4 0 0 0 5-5L15 11l-2-2z")
	add_layer(_draw_back, -10)
	_still = add_layer(_draw_still, 0)
	_live = add_layer(_draw_live, 2, true)
	_dirt = add_layer(_draw_dirt, 3)
	_hand = add_layer(_draw_hand, 5)
	game.changed.connect(func(_w: String) -> void: if visible: _look_again())
	App.selected_changed.connect(func() -> void: if visible: _still.queue_redraw())
	plan = game.catalog.kind("compute").build.duplicate(true)

func enter(where: Dictionary) -> void:
	if where.has("machine"): beds = [where.machine]; cur = 0
	if where.has("beside") and game.device(where.beside) and where.beside != beds[0]: beds = [beds[0], where.beside]; cur = 0
	if where.has("plan"): beds = [""]; cur = 0; plan = where.plan.duplicate(true); plan_name = where.get("name", "")
	_gone()
	(func() -> void: if visible and not App.sheet: App.select("place/")).call_deferred()
	redraw()
func leave() -> void:
	_held = {}
	brushing = false
	punching = false
	_puffs.clear()

func _look_again() -> void:
	_gone()
	redraw()
## A machine that was sold, or put into a running rack, leaves the bench.
func _gone() -> void:
	var was := beds.duplicate()
	if beds.size() > 1 and not game.device(beds[1]).has("parts"): beds = [beds[0]]
	if beds[0] and not game.device(beds[0]).has("parts"): beds = [beds[1]] if beds.size() > 1 else [""]
	if beds != was: cur = 0; brushing = false; App.stage.fit.call_deferred()

# ---------- what lies here. Without a number: the machine the card is about ----------

func other() -> String: return beds[1 - cur] if beds.size() > 1 else "" ## id of the second machine
func build(b := cur) -> Dictionary: return game.bench.build_of(game.device(beds[b])) if beds[b] else plan
func thing(b := cur) -> Dictionary: ## as a machine, for drawing
	if beds[b]: return game.device(beds[b])
	var parts := {}
	for place: String in plan.parts: parts[place] = { id = "x0", sort = plan.parts[place], wear = 0.0, broken = false, ports = {}, tune = plan.get("tune", {}).get(place, 0) }
	return { id = "plan", kind = "plan", name = plan_name if plan_name else "New design", rack = "", slot = 0, on = false, broken = false, paint = "", light = "", spec = {}, parts = parts, front = plan.get("front", {}) }
func kind(b := cur) -> Dictionary:
	if beds[b]: return game.kind(game.device(beds[b]))
	var key := hash([plan, plan_name, game.revision])
	if key != _drawn_for: _drawn = game.bench._shape(plan_name, plan); _drawn.kind = "plan"; _drawn_for = key
	return _drawn
func case(b := cur) -> Dictionary: return BenchPart.CASES[game.catalog.kind(game.device(beds[b]).kind).build.case if beds[b] else plan.case]
func places(b := cur) -> Dictionary: return case(b).places
func front(b := cur) -> Dictionary: return game.front.now(game.device(beds[b])) if beds[b] else plan.get("front", {})
func old(b := cur) -> Dictionary: return thing(b).get("old", {}) ## what only a machine from the pile has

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
	if BenchPart.goes(place) in ["cpu", "card"]: plan.parts.erase(InsidePart.cooler_of(place))
	_plan_changed()
	return Game.yes()
func set_case(to: String) -> void:
	var was: Dictionary = plan.parts
	var face: Dictionary = plan.get("front", {})
	plan = { case = to, guard = plan.guard, parts = {}, tune = {} }
	if face and BenchPart.CASES[to].places.has("cpu"): plan.front = FrontPart.changed(face, "", "", BenchPart.CASES[to].u)
	for place: String in was: if not game.bench.misfit(to, place, was[place], plan.parts): plan.parts[place] = was[place]
	_plan_changed()
	App.stage.fit()
func tune(place: String, level: int) -> Dictionary:
	if machine: return game.bench.tune(machine, place, level)
	var why := game.lock_reason("tool:tune")
	if why: return Game.no(why)
	plan.get_or_add("tune", {})[place] = level
	_plan_changed()
	return Game.yes()
func set_front(field: String, value: String) -> Dictionary:
	if machine: return game.front.set_front(machine, field, value)
	var next := FrontPart.changed(plan.get("front", {}), field, value, case().u)
	var why := FrontPart.wrong(next)
	if why: return Game.no(why)
	plan.front = next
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
func _h(b := cur) -> float: return case(b).u * U
func has_inside(b := cur) -> bool: return places(b).get("cpu", 0) > 0
func front_at(b := cur) -> Vector2: return _origin(b)
func rear_at(b := cur) -> Vector2: return _origin(b) + (Vector2(0, _h(b) + 40) if has_inside(b) else Vector2.ZERO)
func inside_at(b := cur) -> Vector2: return _origin(b) + (Vector2(0, _h(b) * 2 + 80) if upright() else Vector2(W + 50, 0))
func _origin(b: int) -> Vector2:
	if b == 0: return Vector2.ZERO
	return Vector2(0, _h(0) * 2 + 80 + inside_size(0).y + 64) if upright() else Vector2(0, maxf(_h(0) * 2 + 40, inside_size(0).y) + 64)
func _cpu_y(b: int) -> float: return 80 + ceilf(places(b).get("mem", 0) / 4.0) * 29 + 6
func _caps_y(b: int) -> float: return _cpu_y(b) + 126
func inside_size(b := cur) -> Vector2:
	if not has_inside(b): return Vector2.ZERO
	var n: int = places(b).get("card", 0)
	return Vector2(W, _caps_y(b) + 26 + (0.0 if n == 0 else 76.0 if n < 5 else 116.0))
func shelf_at() -> Vector2:
	var b := beds.size() - 1
	return Vector2(0, (inside_at(b).y + inside_size(b).y if upright() and has_inside(b) else rear_at(b).y + _h(b)) + 40)
func shelf_box() -> Rect2: return Rect2(shelf_at(), Vector2(W, maxf(TILE.y + 20, ceilf(shelf().size() / 4.0) * (TILE.y + 8) + 12)))
func shelf() -> Array: return game.bench.data.shelf.values()

func home() -> Rect2:
	var r := Rect2(0, 0, W, 10).merge(shelf_box())
	for b in beds.size(): if has_inside(b): r = r.merge(Rect2(inside_at(b), inside_size(b)))
	return r.grow_individual(16, 34, 16, 14)
func bounds() -> Rect2: return home().grow(200)
func zooms() -> Vector2: return Vector2(0.3, 12)
func resized() -> void: redraw()

## The box of one place, wherever it is on the bench.
func place_box(place: String, b := cur) -> Rect2:
	var goes := BenchPart.goes(place)
	var i := BenchPart.number(place) - 1
	var n: int = places(b).get(goes, 0)
	if i < 0 or i >= n: return Rect2()
	var o := inside_at(b)
	match goes:
		"disk":
			var c := case(b)
			var r: Rect2 = load("res://drawing/machines/server.gd").slot({ u = c.u, drives = n, build = { case = BenchPart.CASES.find_key(c) } }, i)
			return Rect2(r.position + front_at(b), r.size)
		"screen": return Rect2(FrontArt.screen_at(case(b).u).position + front_at(b), FrontArt.screen_at(case(b).u).size)
		"psu":
			if not has_inside(b): return Rect2(rear_at(b) + Vector2(21 + i * 34, 6), Vector2(33, U - 12))
			return Rect2(rear_at(b) + Vector2(22 + i * 78, _h(b) - U + 3.5), Vector2(74, U - 7))
		"bay": return Rect2(rear_at(b) + BenchPart.bay_at(BenchPart.CASES.find_key(case(b)), i + 1) + Vector2(-3 if has_inside(b) else -1.2, 3.5), Vector2(46 if has_inside(b) else 42.5, U - 7))
		"fan": return Rect2(o + Vector2(14 + i * (W - 28) / n, 12), Vector2((W - 28) / n - 6, 62))
		"mem": return Rect2(o + Vector2(14 + (i % 4) * (W - 28) / 4, 80 + (i / 4) * 29), Vector2((W - 28) / 4 - 6, 25))
		"cpu", "cool": return Rect2(o + Vector2(14 + i * 121, _cpu_y(b)), Vector2(113, 94))
		"loop": return Rect2(o + Vector2(257, _cpu_y(b) + 2), Vector2(100, 88))
		"ctl": return Rect2(o + Vector2(365, _cpu_y(b) + 2), Vector2(W - 379, 50))
		"sec": return Rect2(o + Vector2(365, _cpu_y(b) + 58), Vector2(30, 36))
		"card", "cardcool":
			var cols := mini(n, 4)
			var size := Vector2((W - 28) / cols - 6, 66 if cols < 4 else 48)
			return Rect2(o + Vector2(14 + (i % cols) * (size.x + 6), _caps_y(b) + 18 + (i / cols) * (size.y + 6)), size)
	return Rect2()
func every_place(b := cur) -> Array:
	var out := []
	for goes: String in places(b): for i in places(b)[goes]: out.append("%s%d" % [goes, i + 1])
	return out
func tile_box(i: int) -> Rect2: return Rect2(shelf_at() + Vector2(10 + (i % 4) * (TILE.x + 5), 10 + (i / 4) * (TILE.y + 8)), TILE)
func cap_at(i: int, b := cur) -> Vector2: return inside_at(b) + Vector2(32 + i * (W - 64) / (SalvagePart.CAPS - 1), _caps_y(b))
func dust_box(b := cur) -> Rect2: return Rect2(inside_at(b), inside_size(b)).grow(-9)

## A graphics card or a radiator covers disks, so those places are gone while it is there.
func covered(place: String, b := cur) -> bool:
	if BenchPart.goes(place) not in ["disk", "card", "loop"] or build(b).parts.has(place): return false
	return game.bench.misfit(BenchPart.CASES.find_key(case(b)), place, { disk = case(b).disks[0] if case(b).disks else "", card = "card-s", loop = "loop-s" }[BenchPart.goes(place)], build(b).parts) != ""

func _on_front(p: Vector2, b: int) -> bool: return has_inside(b) and Rect2(front_at(b), Vector2(W, _h(b))).has_point(p)
func _is_shut(b: int) -> bool: return has_inside(b) and FrontArt.shut(thing(b), front(b))

func pick(p: Vector2, reach: float) -> String:
	var best := "place/"
	var near := minf(reach, 14.0) + 0.01
	for b in beds.size():
		var from := "place/" if b == cur else "other/"
		if b != cur and Rect2(_origin(b) - Vector2(0, 30), (inside_at(b) + inside_size(b) - _origin(b)).max(Vector2(W, _h(b) * 2 + 40)) + Vector2(0, 30)).has_point(p): best = from
		if _is_shut(b) and _on_front(p, b): return from
		for place: String in every_place(b):
			var g := BenchPart.goes(place)
			if g in ON_TOP or (g == "screen" and not build(b).parts.has(place)): continue
			var gap := _gap(place_box(place, b), p)
			if gap < near: near = gap; best = from + place
	var all := shelf()
	for i in all.size(): if _gap(tile_box(i), p) < near: near = _gap(tile_box(i), p); best = "shelf/" + all[i].id
	return best
static func _gap(r: Rect2, p: Vector2) -> float: return ((p - r.get_center()).abs() - r.size / 2).max(Vector2.ZERO).length()

func place_of(id: String) -> Rect2:
	if id.begins_with("place/") and id != "place/": return place_box(id.trim_prefix("place/"))
	if id.begins_with("other/") and beds.size() > 1: return place_box(id.trim_prefix("other/"), 1 - cur)
	if id.begins_with("cap/"): return Rect2(cap_at(id.to_int()) - Vector2(9, 9), Vector2(18, 18))
	if id == "front": return Rect2(front_at(), Vector2(W, _h()))
	var all := shelf()
	for i in all.size(): if "shelf/" + all[i].id == id: return tile_box(i)
	return Rect2()

# ---------- hands ----------

## Make this bed the one the card is about.
func turn_to(b: int) -> void:
	if b == cur or b >= beds.size(): return
	cur = b
	punching = false
	redraw()
	App.view_changed.emit()
	App.selected_changed.emit()

func tap(p: Vector2, reach: float) -> void:
	for b in beds.size():
		for i: int in old(b).get("caps", []): if cap_at(i, b).distance_to(p) < maxf(9, minf(reach, 18)) and not _iron:
			turn_to(b)
			if thing().on: App.say("Switch it off first."); return
			_iron = { cap = i, t = 0.0 }
			App.felt.emit("press", machine, 0.6)
			return
		if punching and b == cur and _on_front(p, b): _punch(p, true); _punched(); return
		if _is_shut(b) and _on_front(p, b): turn_to(b); FrontArt.toggle(thing(b).id); App.select("place/"); return
		if FrontArt.has_cover(front(b)) and has_inside(b) and Rect2(front_at(b) - Vector2(40, 0), Vector2(60, _h(b))).grow(4).has_point(p): FrontArt.toggle(thing(b).id); return
	if brushing: _brush(p); game.end_group(); return
	var id := pick(p, reach)
	if id.begins_with("other/"):
		turn_to(1 - cur)
		id = "place/" + id.trim_prefix("other/")
	App.select(id)

func grab(p: Vector2, reach: float) -> bool:
	if punching and _on_front(p, cur): _punch(p, true); return true
	if brushing:
		for b in beds.size(): if dust_box(b).grow(20).has_point(p): turn_to(b); _brush(p); return true
		return false
	var id := pick(p, minf(reach, 6))
	if id.begins_with("shelf/"):
		var part: Dictionary = game.bench.data.shelf[id.trim_prefix("shelf/")]
		_held = { sort = part.sort, part = part, from = "", bed = -1, at = p }
	else:
		var b := cur if id.begins_with("place/") else 1 - cur
		var place := id.get_slice("/", 1)
		var have: Dictionary = build(b).parts
		if BenchPart.goes(place) in ["cpu", "card"] and have.has(InsidePart.cooler_of(place)): place = InsidePart.cooler_of(place) # what is on top comes first
		if not have.has(place): return false
		_held = { sort = have[place], part = thing(b).parts[place], from = place, bed = b, at = p }
	App.felt.emit("grab", id, 0.5)
	App.select("place/")
	redraw()
	return true
func drag(p: Vector2) -> void:
	if punching: _punch(p, false); return
	if brushing: _brush(p); return
	_held.at = p
	_hand.queue_redraw()
func drop(p: Vector2) -> void:
	if punching: _punched(); return
	if brushing: game.end_group(); return
	var h := _held
	_held = {}
	if h and p.is_finite():
		var to := _target(p, h)
		if to and (to.bed != h.bed or to.place != h.from):
			if to.bed != cur: turn_to(to.bed)
			if machine: App.did(game.bench.swap(h.part.id, machine, to.place))
			else:
				var was: String = plan.parts.get(to.place, "")
				if h.from: plan.parts.erase(h.from)
				var level: int = plan.get("tune", {}).get(h.from, 0)
				if level: plan.tune[to.place] = level
				if App.did(set_place(to.place, h.sort)) and was and h.from: set_place(h.from, was)
			App.felt.emit("thud", to.place, 0.4)
			App.select("place/" + (InsidePart.chip_under(to.place) if BenchPart.goes(to.place) in ON_TOP else to.place))
		elif not to and h.from and _gap(place_box(h.from, h.bed), p) > 40: # laid beside the machine
			turn_to(h.bed)
			App.did(clear_place(h.from))
	redraw()

func _can(place: String, h: Dictionary, b: int) -> bool:
	var rest: Dictionary = build(b).parts.duplicate()
	if h.from and h.bed == b: rest.erase(h.from)
	if h.bed >= 0 and beds[b] == "" and h.bed != b: return false
	if BenchPart.goes(place) in ON_TOP and not rest.has(InsidePart.chip_under(place)): return false # nothing to stand on
	if rest.has(place): # it changes places with what is there, when that makes sense
		var there: Dictionary = thing(b).parts[place]
		if there.sort == h.sort and not there.get("unsure") and not h.part.get("unsure") and not there.broken and there.wear <= h.part.wear + 0.05: return false
		rest.erase(place)
	return game.bench.misfit(BenchPart.CASES.find_key(case(b)), place, h.sort, rest) == ""
func _target(p: Vector2, h: Dictionary) -> Dictionary:
	var best := {}
	var near := 24.0
	for b in beds.size(): for place: String in every_place(b): if _gap(place_box(place, b), p) < near and _can(place, h, b): near = _gap(place_box(place, b), p); best = { place = place, bed = b }
	return best

func _punch(p: Vector2, first: bool) -> void:
	var f := front()
	var u: int = case().u
	if f.get("cover") != "own": return
	for i in FrontPart.ACROSS * FrontPart.DOWN * u: if FrontArt.square(u, i).has_point(p - front_at()):
		var holes: String = _draft if _draft else f.holes
		if first: _hole = "0" if holes[i] == "1" else "1"
		if holes[i] == _hole: return
		holes[i] = _hole
		_draft = holes
		App.felt.emit("tick", "", 0.3)
		_hand.queue_redraw()
		return
var _draft := "" # the holes as they will be when the finger lifts
func _punched() -> void:
	if _draft: App.did(set_front("holes", _draft))
	_draft = ""
	redraw()

func _brush(p: Vector2) -> void:
	var map: String = old().get("dirt", "")
	if not map: return
	var box := dust_box()
	var step := box.size / Vector2(SalvagePart.DIRT)
	var hit := []
	for i in map.length(): if map[i] == "1":
		var mid := box.position + step * Vector2(i % SalvagePart.DIRT.x + 0.5, i / SalvagePart.DIRT.x + 0.5)
		if mid.distance_to(p) < 30: hit.append(i); if _puffs.size() < 80: _puffs.append({ at = mid, v = (mid - p) * 1.4 + Vector2(0, -26), life = 1.0 })
	if hit:
		game.part("salvage").brush(machine, hit)
		App.felt.emit("tick", machine, 0.3)
	if not old().get("dirt", ""): brushing = false; App.say("Clean again. Its fans have an easier job now."); App.selected_changed.emit()

func tools() -> Array:
	var out := []
	if machine: out.append({ id = "plan", label = "New design", icon = "plus", run = func() -> void: App.stage.go("bench", { plan = game.catalog.kind("compute").build, fit = true }) })
	return out

func _process(dt: float) -> void:
	_time += dt
	for b in beds.size(): for place: String in every_place(b): if BenchPart.goes(place) in ["cpu", "card"]:
		var key := "%d %s" % [b, place]
		var up: bool = b == cur and App.selected == "place/" + place
		if not up and not _lifts.has(key): continue
		var s: Spring = _lifts.get_or_add(key, Spring.new(0, 12))
		s.goal = 1.0 if up else 0.0
		if not s.step(dt) and not up: _lifts.erase(key)
	if _iron:
		_iron.t += dt / (0.05 if Player.get_set("calm") else 1.1)
		if _iron.t >= 1.0:
			var cap: int = _iron.cap
			_iron = {}
			if App.did(game.part("salvage").solder(machine, cap)): App.felt.emit("click", machine, 0.6)
	for q: Dictionary in _puffs: q.at += q.v * dt; q.v *= exp(-dt * 2.5); q.life -= dt * 1.4
	if _puffs: _puffs = _puffs.filter(func(q: Dictionary) -> bool: return q.life > 0)

# ---------- drawing ----------

func _draw_back(p: Pen) -> void:
	var r := bounds().grow(6000)
	p.rect(&"floor", r, Look.shade(Look.c.floor, 0.02 if Look.night else -0.03))
	p.rect(&"rubber", home().grow(24), Look.shade(Look.c.floor, 0.07 if Look.night else 0.4), 22, 0, 14) # the mat

func _title(p: Pen, at: Vector2, text: String, on := false) -> void: p.text(text, at + Vector2(2, -13), 13, Look.c.accent if on else Look.c.soft, -1, 600)

## A part as far as the player knows it: nobody can see whether an untested one works.
func _known(part: Dictionary) -> Dictionary: return part.merged({ broken = false, wear = 0.0 }, true) if part.get("unsure") else part
func _question(p: Pen, r: Rect2) -> void:
	var at := Vector2(r.end.x - 4, r.position.y + 4)
	var size := maxf(6.0, 8 * p.px)
	p.circle(at, size, Look.c.tape)
	p.text("?", at, size * 1.5, Look.c.tape_ink, 0, 700)

func _draw_still(p: Pen) -> void:
	for b in beds.size(): _draw_bed(p, b)
	_title(p, shelf_at(), "Shelf")
	p.rect(&"enamel", shelf_box(), Look.c.sunken, 6, -0.25)
	var all := shelf()
	if not all: p.text("Parts you take out land here", shelf_box().get_center(), 13, Look.c.soft, 0)
	for i in all.size():
		if _held.get("part", {}).get("id") == all[i].id: continue
		PartArt.draw(p, game.bench.sort(all[i].sort), tile_box(i), _known(all[i]))
		if all[i].get("unsure"): _question(p, tile_box(i))
		if App.selected == "shelf/" + all[i].id: _ring(p, tile_box(i))

func _draw_bed(p: Pen, b: int) -> void:
	var d := thing(b)
	var k := kind(b)
	var art := MachineArt.of(k)
	var two := beds.size() > 1
	if has_inside(b):
		_title(p, front_at(b), d.name if two else "Front", two and b == cur)
		p.push(front_at(b))
		art.front(p, game, d, k)
		p.pop()
	_title(p, rear_at(b), "Rear")
	p.push(rear_at(b))
	art.rear(p, game, d, k)
	p.pop()
	if has_inside(b):
		_title(p, inside_at(b), "Inside")
		var box := Rect2(inside_at(b), inside_size(b))
		p.rect(&"steel", box, Look.c.metal, 6, 1.5, 6)
		p.rect(&"steel", box.grow(-5), Look.shade(Look.c.metal, -0.32), 4, -0.8)
		var main := Rect2(box.position + Vector2(9, 77), box.size - Vector2(18, 86))
		p.rect(&"plastic", main, Look.c.board, 3, 0.6, 3)
		if p.px < 1.0: _traces(p, main, b)
		for at: Vector2 in [Vector2(5, 5), Vector2(main.size.x - 5, 5), Vector2(5, main.size.y - 5), main.size - Vector2(5, 5)]: MachineArt.screw(p, main.position + at, Look.c.solder)
		for i in SalvagePart.CAPS: if not (b == cur and _iron.get("cap") == i): InsideArt.capacitor(p, cap_at(i, b), 6.2, i in old(b).get("caps", []))
	var shut := _is_shut(b)
	for place: String in every_place(b):
		var g := BenchPart.goes(place)
		if g in ON_TOP: continue
		var r := place_box(place, b)
		var part: Dictionary = d.parts.get(place, {})
		if _held.get("from") == place and _held.bed == b: part = {}
		if part and g not in ON_FACE + ["fan", "loop"]:
			if g == "cpu": _socket(p, r)
			if g == "mem": _slot(p, r)
			PartArt.draw(p, game.bench.sort(part.sort), r.grow_individual(-14, -10, -14, -10) if g == "cpu" else r.grow(-1), _known(part))
		elif part and _known(part).broken and g in ON_FACE and not (shut and g == "disk"): _dead(p, r)
		elif not part and g != "screen" and not (g == "disk" and (shut or covered(place, b))): _empty(p, r, covered(place, b), g)
		if g == "disk" and shut: continue
		if part and part.get("unsure"): _question(p, r)
		if b == cur and App.selected == "place/" + place: _ring(p, r)

func _traces(p: Pen, r: Rect2, b: int) -> void:
	for i in 46:
		var a := r.position + r.size * Vector2(0.02 + 0.9 * MachineArt.dice(i + b * 50), 0.03 + 0.92 * MachineArt.dice(i + 0.5))
		var long := 24 + 90 * MachineArt.dice(i + 4.4)
		var step := 7.0 if i % 2 else -7.0
		if absf(a.y - r.position.y + 77 - _cpu_y(b) - 103) < 18: continue # the temperatures stand here
		var line := PackedVector2Array([a, a + Vector2(long * 0.5, 0), a + Vector2(long * 0.5 + absf(step), step), a + Vector2(long, step)])
		for q in line.size(): line[q] = line[q].clamp(r.position + Vector2(4, 4), r.end - Vector2(4, 4))
		p.to.draw_polyline(line, Look.c.trace, 1.1, true)
		p.circle(line[3], 1.5, Look.c.brass)
func _socket(p: Pen, r: Rect2) -> void:
	p.rect(&"plastic", r.grow(-3), Look.c.chip, 4, 0.8, 2)
	p.rect(&"steel", r.grow(-7), Look.shade(Look.c.solder, -0.3), 4, 0.8)
	p.rect(&"hole", r.grow(-11), Look.c.deep, 2)
func _slot(p: Pen, r: Rect2) -> void:
	p.rect(&"plastic", Rect2(r.position.x, r.end.y - 6, r.size.x, 7), Look.c.chip, 1.2, 0.6)
	for x: float in [r.position.x - 1, r.end.x - 3]: p.rect(&"plastic", Rect2(x, r.position.y + 7, 4, r.size.y - 7), Look.c.clear, 1.4, 0.7)
func _dead(p: Pen, r: Rect2) -> void:
	p.rect(&"glass", r, Color(0.08, 0.05, 0.04, 0.35), 2)
	p.outline(r.grow(-0.8), Look.c.warn, 1.6, 2)

func _empty(p: Pen, r: Rect2, shut: bool, goes: String) -> void:
	if goes == "loop": # only an idea of a place, because most machines never have one
		if shut or r.size.x / p.px < 40: return
		p.outline(r.grow(-3), Color(Look.c.silk, 0.35), maxf(0.7, p.px), 5)
		p.text("Room for", r.get_center() - Vector2(0, 6), 9.5, Color(Look.c.silk, 0.6), 0, 500)
		p.text("water cooling", r.get_center() + Vector2(0, 6), 9.5, Color(Look.c.silk, 0.6), 0, 500)
		return
	if goes == "cpu": _socket(p, r)
	else: p.rect(&"hole", r, Look.c.hole, 3, -0.8)
	if shut: p.line(r.position + Vector2(4, r.size.y / 2), r.end - Vector2(4, r.size.y / 2), Color(1, 1, 1, 0.15), 2); return
	var ink := Color(1, 1, 1, 0.7)
	if goes != "cpu": p.outline(r.grow(-1), Color(1, 1, 1, 0.28), maxf(0.8, p.px), 3)
	if r.size.x > 60 and r.size.y > 20: p.text(WORDS[goes], r.get_center(), 9.5, ink, 0, 500, r.size.x - 6)
	else:
		var s := minf(r.size.x, r.size.y) * 0.16
		p.line(r.get_center() - Vector2(s, 0), r.get_center() + Vector2(s, 0), Color(1, 1, 1, 0.55), 1.2)
		p.line(r.get_center() - Vector2(0, s), r.get_center() + Vector2(0, s), Color(1, 1, 1, 0.55), 1.2)
func _ring(p: Pen, r: Rect2) -> void: p.outline(r.grow(2.5 * p.px), Look.c.accent, 3 * p.px, 4 * p.px)

## Everything that moves: lights, fans, coolers that rise, and water.
func _draw_live(p: Pen) -> void:
	for b in beds.size():
		var d := thing(b)
		var k := kind(b)
		var art := MachineArt.of(k)
		if has_inside(b):
			p.push(front_at(b))
			art.lights(p, game, d, k, "front", _time)
			p.pop()
			_draw_cooling(p, b, d)
		p.push(rear_at(b))
		if d.id != "plan": art.lights(p, game, d, k, "rear", _time)
		p.pop()
	if _iron: _draw_iron(p)

func _draw_cooling(p: Pen, b: int, d: Dictionary) -> void:
	var on: bool = d.id != "plan" and game.power.running(d)
	var turn := MachineArt.spin(game, d, _time) if d.id != "plan" else 0.0
	var part_at := func(place: String) -> Dictionary: return {} if _held.get("from") == place and _held.bed == b else d.parts.get(place, {})
	for i: int in places(b).get("fan", 0):
		var f: Dictionary = part_at.call("fan%d" % (i + 1))
		if f: PartArt.draw(p, game.bench.sort(f.sort), place_box("fan%d" % (i + 1), b), _known(f), "top", (turn if not f.broken else 0.0) + i)
	var loop: Dictionary = part_at.call("loop1")
	var heat := look(b)
	var pump_box := place_box("loop1", b)
	var fits := func(r: Rect2, z: Vector2, at: Vector2) -> Vector2: # a point on a part, where it is on the bench
		var s := minf(r.size.x / z.x, r.size.y / z.y)
		return r.get_center() + (at - z / 2) * s
	var wet := []
	for place: String in d.parts: if BenchPart.goes(place) in ["cpu", "card"] and part_at.call(place):
		var on_it: Dictionary = part_at.call(InsidePart.cooler_of(place))
		var r := place_box(place, b)
		var up: float = _lifts["%d %s" % [b, place]].x if _lifts.has("%d %s" % [b, place]) else 0.0
		r.position += Vector2(16, -52) * up * r.size.y / 94
		var s: Dictionary = game.bench.sort(on_it.sort).merged({ id = on_it.sort }) if on_it else { goes = "cool", id = "", name = "" }
		if place.begins_with("card") and not on_it: continue
		if up > 0.01: p.rect(&"hole", r.grow(-6), Color.TRANSPARENT, 8, 0, 6 + 14 * up)
		PartArt.draw(p, s, r, {}, "top", turn * 1.3 if on else 0.4)
		if s.has("wet"): wet.append([place, r, InsideArt.size(s)])
	if loop:
		var warm := clampf((heat.water - 24.0) / 30.0, 0, 1)
		var z := InsideArt.size({ goes = "loop" })
		PartArt.draw(p, game.bench.sort(loop.sort), pump_box, _known(loop), "top", _time * 5 if on and not loop.broken else 0.4)
		if wet: # one ring: out of the pump, through every block, and back
			var out: Vector2 = fits.call(pump_box, z, InsideArt.ports(z)[0])
			var from := out
			var way := Vector2.RIGHT
			for i in wet.size():
				var q: Array = InsideArt.fittings(wet[i][2]).map(func(at: Vector2) -> Vector2: return fits.call(wet[i][1], wet[i][2], at))
				var gets := warm * i / wet.size()
				InsideArt.hose(p, InsideArt.bend(from, way, q[1], Vector2(0.35, -1)), gets, _time, on and not loop.broken, 7)
				from = q[0]
				way = Vector2(-0.35, 1)
			InsideArt.hose(p, InsideArt.bend(from, way, fits.call(pump_box, z, InsideArt.ports(z)[1]), Vector2.RIGHT), warm, _time, on and not loop.broken, 7)
	for place: String in heat.chips: # how warm each chip is, or would be
		var r := place_box(place, b)
		var c: Dictionary = heat.chips[place]
		var t: float = game.inside.chip(d, place) if on else c.degrees
		var hot: bool = c.pace < 0.99 and game.rules.chip_heat
		if place.begins_with("cpu"): p.text(("%d °C" if on else "%d °C at full work") % roundi(t), Vector2(r.get_center().x, r.end.y + 9), 10.5, Look.c.warn if hot else Color(Look.c.silk, 0.95), 0, 600)

## What the heat inside looks like: now when it runs, at full work when it does not.
func look(b := cur) -> Dictionary:
	var d := thing(b)
	if not has_inside(b): return { chips = {}, water = 24.0, wet = false, dry = false }
	if d.id != "plan" and game.power.running(d): return game.inside.look(d.parts, case(b).u, game.air.temp(d), game.power.busy(d), game.inside._more(d))
	var known := {}
	for place: String in d.parts: known[place] = _known(d.parts[place])
	return game.inside.look(known, case(b).u, 24.0, 1.0, { flow = FrontPart.lets_through(front(b)), dust = SalvagePart.dust(d) })

func _draw_iron(p: Pen) -> void:
	var at := cap_at(_iron.cap)
	var t: float = _iron.t
	InsideArt.capacitor(p, at - Vector2(0, 26 * smoothstep(0.3, 0.55, t)), 6.2 * (1 - 0.5 * smoothstep(0.35, 0.6, t)), true) if t < 0.55 else InsideArt.capacitor(p, at - Vector2(0, 22 * (1 - smoothstep(0.55, 0.85, t))), 6.2, false)
	var tip := at + Vector2(5, 5) + Vector2(60, 40) * (1 - smoothstep(0.0, 0.15, t) + smoothstep(0.88, 1.0, t))
	p.path(PackedVector2Array([tip, tip + Vector2(22, 15)]), Look.c.solder, 2.6)
	p.path(PackedVector2Array([tip + Vector2(22, 15), tip + Vector2(27, 18.4)]), Look.c.chip, 8)
	p.path(PackedVector2Array([tip + Vector2(29, 19.7), tip + Vector2(62, 42)]), Look.c.latch_storage, 10)
	if t > 0.15 and t < 0.88:
		p.light(at, 16, Color(Look.c.warn, 0.7))
		for i in 3: p.light(at + Vector2(sin(t * 9 + i * 2) * 5, -14 - fposmod(t * 50 + i * 16, 46)), 9, Color(1, 1, 1, 0.3))

func _draw_dirt(p: Pen) -> void:
	for b in beds.size(): if old(b).get("dirt"): InsideArt.dust(p, dust_box(b), old(b).dirt, SalvagePart.DIRT.x)

func _draw_hand(p: Pen) -> void:
	if _draft: # the holes under the finger, before they are really made
		var u: int = case().u
		for i in _draft.length(): if _draft[i] != front().holes[i]:
			var r := FrontArt.square(u, i)
			p.circle(front_at() + r.get_center(), r.size.x * 0.4, Look.c.deep if _draft[i] == "1" else FrontArt.paint_of(front(), MachineArt.face_of(thing())))
	if not _held: return
	for b in beds.size(): for place: String in every_place(b): if not (_is_shut(b) and BenchPart.goes(place) == "disk") and _can(place, _held, b): p.outline(place_box(place, b), Look.c.accent, maxf(1.4, 2 * p.px), 3)
	var to := _target(_held.at, _held)
	if to: p.rect(&"glass", place_box(to.place, to.bed), Color(Look.c.accent, 0.35), 3)
	var size: Vector2 = place_box(_held.from, _held.bed).size if _held.from else TILE
	var r := Rect2(_held.at - size / 2, size)
	p.rect(&"hole", r, Color.TRANSPARENT, 3, 0, 12)
	PartArt.draw(p, game.bench.sort(_held.sort), r, _known(_held.part))
