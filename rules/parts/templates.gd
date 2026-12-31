class_name TemplatesPart extends Part
## Keep a finished rack as a pattern, and build it again with machines, parts, cables, names and colours, at shop price.
##   a template  { id, name, units, paint, machines = [{ kind, build, slot, name, paint, light, on, ports }], cables = [{ a, b, choice, tidy }] }
## A cable end is "1/bay2.3": the number of the machine in the list and the port, or "A/o4" for a power strip.
## Cables that leave the rack are not part of it, so a copy still needs its own way out.

func fresh() -> Dictionary: return { list = {} }

func _shape(d: Dictionary) -> Dictionary: ## the port settings of every block, place -> { "1": {…} }
	var out := {}
	for place: String in d.get("parts", {}): if d.parts[place].ports: out[place] = d.parts[place].ports.duplicate(true)
	return out

func save(rack: String, name: String) -> Dictionary:
	var r := game.rack(rack)
	name = name.strip_edges().left(28)
	if not r: return Game.no("That rack is gone.")
	if not name: return Game.no("Give the template a name first.")
	if data.list.values().any(func(t: Dictionary) -> bool: return t.name.to_lower() == name.to_lower()): return Game.no("You already have a template with that name.")
	var all := game.gear.in_rack(rack).filter(func(d: Dictionary) -> bool: return not game.kind(d).fixed)
	if not all: return Game.no("This rack is still empty.")
	var at := {}
	for i in all.size(): at[all[i].id] = str(i)
	for side: String in game.room.room_of(rack).feeds: if game.gear.strip(rack, side): at[game.gear.strip(rack, side).id] = side
	var t := { id = game.new_id("t"), name = name, units = r.units, paint = r.paint, machines = [], cables = [] }
	for d: Dictionary in all: t.machines.append({ kind = d.kind, build = game.bench.build_of(d), slot = d.slot, name = d.name, paint = d.paint, light = d.light, on = d.on, ports = _shape(d) })
	for c: Dictionary in game.cables():
		var ends := [c.a, c.b].map(func(ref: String) -> String: return "%s/%s" % [at.get(game.gear.owner(ref).id, ""), game.gear.port(ref).id])
		if ends[0].begins_with("/") or ends[1].begins_with("/"): continue
		var choice := { paint = c.paint, label = c.label }
		for f: String in ["sort", "length", "stripe", "plug_a", "plug_b"]: if c.spec.has(f): choice[f] = c.spec[f]
		t.cables.append({ a = ends[0], b = ends[1], choice = choice, tidy = c.tidy })
	game.mark()
	data.list[t.id] = t
	game.touch("template")
	return Game.yes({ template = t.id })

func drop(id: String) -> Dictionary:
	if not data.list.has(id): return Game.no("That template is already gone.")
	game.mark()
	data.list.erase(id)
	game.touch("template")
	return Game.yes()

## Is this design still needed for a template? Asked before it is thrown away.
func uses(kind: String) -> bool: return data.list.values().any(func(t: Dictionary) -> bool: return t.machines.any(func(m: Dictionary) -> bool: return m.kind == kind))

## Without the cables: they are measured when they are hung.
func price(t: Dictionary) -> int: return t.machines.reduce(func(n: int, m: Dictionary) -> int: return n + _price(m), game.room.rack_price(t.units))
func _price(m: Dictionary) -> int:
	if not m.build: return game.catalog.kind(m.kind).price
	return m.build.parts.values().reduce(func(n: int, s: String) -> int: return n + game.bench.sort(s).price, BenchPart.CASES[m.build.case].price)

## Why it cannot be built yet, or "".
func locked(t: Dictionary) -> String:
	for m: Dictionary in t.machines:
		var k := game.catalog.kind(m.kind)
		var why := game.lock_reason(k.lock) if k.lock else ""
		if not why and m.build: why = game.bench.locked(m.build)
		if why: return why
	return ""

## Cables are measured as they are hung, so build it, count, and take it all away again when the money is short.
func build(id: String, at: Vector2, facing := "down", room := "") -> Dictionary:
	var t: Dictionary = data.list.get(id, {})
	if not t: return Game.no("That template is gone.")
	var why := locked(t)
	if not why and not game.room.is_free(Rect2(at, RoomPart.RACK), "", room): why = "A rack does not fit there."
	var cost := price(t)
	if not why: why = game.money.cannot(cost)
	if why: return Game.no(why)
	game.mark()
	var made := { racks = [], devices = [], cables = [] }
	var hang := func() -> Array:
		var r := game.room.add_rack(at, facing, t.units, room)
		r.paint = t.paint
		made.racks.append(r.id)
		var there := {}
		for side: String in game.room.room_of(r.id).feeds: there[side] = game.gear.strip(r.id, side).id
		for i in t.machines.size():
			var m: Dictionary = t.machines[i]
			var where := { rack = r.id, slot = m.slot, name = _free_name(m.name), paint = m.paint, light = m.light, on = m.on }
			if m.build:
				where.parts = game.bench.parts_for({ build = m.build })
				where.guard = m.build.guard
				if m.build.has("front"): where.front = m.build.front.duplicate()
				for place: String in m.ports: if where.parts.has(place): where.parts[place].ports = m.ports[place].duplicate(true)
			there[str(i)] = game.gear.add(m.kind, where).id
			made.devices.append(there[str(i)])
		var sum := 0
		for c: Dictionary in t.cables:
			var ends := [c.a, c.b].map(func(e: String) -> String: return _ref(there.get(e.get_slice("/", 0), ""), e.get_slice("/", 1)))
			if not ends[0] or not ends[1] or game.gear.cannot_join(ends[0], ends[1]): continue
			var p := game.wiring.plan(ends[0], ends[1], c.choice)
			if not p.ok: continue
			sum += p.price
			made.cables.append(game.gear.join(ends[0], ends[1], p.more.merged({ tidy = c.tidy })).id)
		return [sum]
	cost += game.together("template", hang)[0]
	why = game.money.cannot(cost)
	if why:
		for c: String in made.cables: game.state.cables.erase(c)
		var strips := game.devices().filter(func(d: Dictionary) -> bool: return d.rack == made.racks[0]).map(func(d: Dictionary) -> String: return d.id)
		for d: String in strips: game.state.devices.erase(d)
		game.state.racks.erase(made.racks[0])
		game.unmark()
		game.touch("template")
		return Game.no(why)
	game.money.pay(cost, t.name)
	return Game.yes({ rack = made.racks[0], devices = made.devices, cost = cost })

func _ref(device: String, port: String) -> String:
	var p: Dictionary = game.gear.ports_of(game.device(device)).get(port, {}) if game.device(device) else {}
	return GearPart.ref_of(game.device(device), p) if p else ""

## "Web 1" becomes "Web 2", or whatever number is free.
func _free_name(name: String) -> String:
	var taken := {}
	for d: Dictionary in game.devices(): taken[d.name] = true
	if not taken.has(name): return name
	var last := name.get_slice(" ", name.get_slice_count(" ") - 1)
	var base := name.trim_suffix(" " + last) if last.is_valid_int() and last != name else name
	var n := 2
	while taken.has("%s %d" % [base, n]): n += 1
	return "%s %d" % [base, n]

func loaded() -> void:
	for id in data.list.keys(): if not id is String or not _good(data.list[id]): data.list.erase(id)

func _good(t: Variant) -> bool:
	if not (t is Dictionary and t.get("name") is String and t.get("paint") is String and RoomPart.RACK_PRICE.has(t.get("units")) and t.get("machines") is Array and t.get("cables") is Array): return false
	var taken := {}
	for m: Variant in t.machines:
		if not (m is Dictionary and m.get("kind") is String and game.catalog.has(m.kind) and m.get("build") is Dictionary and m.get("slot") is int and m.get("ports") is Dictionary): return false
		if not (m.get("name") is String and m.get("paint") is String and m.get("light") is String and m.get("on") is bool): return false
		var k := game.catalog.kind(m.kind)
		if k.fixed or k.build.is_empty() != m.build.is_empty() or (m.build and (game.bench.wrong(m.build) or m.build.case != k.build.case)): return false
		if m.slot < 0 or m.slot + k.u > t.units: return false
		for i in k.u:
			if taken.has(m.slot + i): return false
			taken[m.slot + i] = true
		for place: Variant in m.ports: if not (place is String and m.ports[place] is Dictionary and m.build.get("parts", {}).has(place)) or not game.bench.good_settings(m.build.parts[place], m.ports[place]): return false
	return t.cables.all(func(c: Variant) -> bool: return c is Dictionary and c.get("a") is String and c.get("b") is String and c.get("tidy") is bool and c.get("choice") is Dictionary and game.wiring.wrong(c.choice) == "")
