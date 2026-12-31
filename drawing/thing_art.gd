class_name ThingArt extends RefCounted
## Anything you can buy or own, by a short name, so that shops, cards and the close-up view show the same picture:
##   "kind/compute"  a machine from the shop     "part/cpu-8"  a part     "rack/24"  an empty rack     "d3"  a machine you own
##   "old/0"  a machine on the pile of old ones     "kept/d3"  one in the collection

static func _of(look: String) -> String: return look.get_slice("/", 0)
static func _id(look: String) -> String: return look.get_slice("/", 1)

static func device(look: String) -> Dictionary:
	match _of(look):
		"old": return App.game.part("salvage").picture(_id(look).to_int())
		"kept": return App.game.part("salvage").data.kept.get(_id(look), {})
	return {} if "/" in look else App.game.device(look)
static func kind(look: String) -> Dictionary:
	if device(look): return App.game.kind(device(look))
	return App.game.catalog.kind(_id(look)) if _of(look) == "kind" and App.game.catalog.has(_id(look)) else {}
static func sort(look: String) -> Dictionary: return App.game.bench.sort(_id(look)) if _of(look) == "part" else {}
static func units(look: String) -> int: return _id(look).to_int() if _of(look) == "rack" else 0

static func title(look: String) -> String:
	if device(look): return device(look).name
	if units(look): return "Rack, %d units" % units(look)
	return kind(look).get("name", sort(look).get("name", ""))

## The ways to look at it: [["front", "Front"], …]
static func sides(look: String) -> Array:
	if sort(look): return PartArt.sides(sort(look).merged({ id = _id(look) }))
	if units(look): return [["front", "Front"]]
	var out := [["front", "Front"], ["rear", "Rear"]]
	if parts(look): out.append(["parts", "Its parts"])
	return out

## Every sort of part in a machine: [{ sort, count, part }]. A broken one is shown before a good one.
static func parts(look: String) -> Array:
	var all: Array = device(look).get("parts", {}).values() if device(look) else kind(look).get("build", {}).get("parts", {}).values().map(func(s: String) -> Dictionary: return { sort = s })
	var seen := {}
	for q: Dictionary in all:
		var one: Dictionary = seen.get_or_add(q.sort, { sort = q.sort, count = 0, part = q })
		one.count += 1
		if q.get("broken", false) or q.get("wear", 0.0) > one.part.get("wear", 0.0): one.part = q
	return seen.values()

## Its parts laid out on a table, each at its real size: [{ sort, count, part, box, room }]. `table` is the size of the table in pixels.
## The largest scale at which everything fits, with names that stay large enough to read. A small table has no room for names.
static func laid_out(look: String, table: Vector2) -> Array:
	for named: bool in [true, false]:
		var zoom := 3.0
		while zoom > (0.9 if named else 0.15):
			var out := _try(look, table.x / zoom, zoom, named)
			if out.all(func(o: Dictionary) -> bool: return o.room.end.x * zoom <= table.x and o.room.end.y * zoom <= table.y): return out
			zoom *= 0.96
	return _try(look, 620, 1, false)
static func _try(look: String, wide: float, zoom: float, named: bool) -> Array:
	var out := parts(look)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return PartArt.size(_whole(a.sort)).y > PartArt.size(_whole(b.sort)).y)
	var at := Vector2.ZERO
	var tall := 0.0
	var foot := 42 / zoom if named else 0.0
	for o: Dictionary in out:
		var z := PartArt.size(_whole(o.sort))
		var room := maxf(z.x, 96 / zoom if named else 0.0) # its name needs some width too
		if at.x > 0 and at.x + room > wide: at = Vector2(0, at.y + tall + foot + 18 / zoom); tall = 0
		o.box = Rect2(at, z)
		o.named = named
		o.room = Rect2(at, Vector2(room, z.y + foot))
		at.x += room + 22 / zoom
		tall = maxf(tall, z.y)
	return out
static func _whole(id: String) -> Dictionary: return App.game.bench.sort(id).merged({ id = id })

static func size(look: String, side := "", table := Vector2(900, 600)) -> Vector2:
	if sort(look): return PartArt.size(_whole(_id(look)))
	if units(look): return Vector2(RackView.BODY.size.x, units(look) * Catalog.U + 134)
	if side == "parts":
		var end := Vector2.ONE
		for o: Dictionary in laid_out(look, table): end = end.max(o.room.end)
		return end
	return Catalog.size_of(kind(look)) if kind(look) else Vector2.ONE

## From its top-left corner, in millimetres.
static func draw(p: Pen, look: String, side := "front", turn := 0.0, table := Vector2(900, 600)) -> void:
	var z := size(look, side, table)
	if sort(look): PartArt.draw(p, sort(look), Rect2(Vector2.ZERO, z), { sort = _id(look) }, "top" if side == "front" else side, turn)
	elif units(look):
		p.push(-RackView.BODY.position)
		RackView.frame(p, units(look), Look.c.frame, "Rack", "front")
		p.pop()
	elif side == "parts":
		for o: Dictionary in laid_out(look, table):
			PartArt.draw(p, App.game.bench.sort(o.sort), o.box, o.part)
			if not o.named: continue
			p.text(App.game.bench.sort(o.sort).name, Vector2(o.box.position.x, o.box.end.y + 15 * p.px), 13 * p.px, Look.c.ink, -1, 600, o.room.size.x + 14 * p.px)
			var more: String = "broken" if o.part.get("broken", false) else ""
			if o.count > 1: more = "%d of them%s" % [o.count, ", one broken" if more else ""]
			p.text(more, Vector2(o.box.position.x, o.box.end.y + 32 * p.px), 12 * p.px, Look.c.warn_ink if "broken" in more else Look.c.soft, -1, 500)
	elif kind(look):
		var art := MachineArt.of(kind(look))
		if side == "rear": art.rear(p, App.game, device(look), kind(look))
		else: art.front(p, App.game, device(look), kind(look))
