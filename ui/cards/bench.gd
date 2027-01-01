extends CardPart
## The card on the workbench: the machine as a whole, one place in it, or a part on the shelf.
static var filling := false # put the next choice in every place of that sort

func order() -> int: return 5
func bench() -> BenchView: return App.stage.views.bench

func title(id: String) -> String:
	if id == "place/": return bench().thing().name
	if id.begins_with("place/"):
		var place := id.trim_prefix("place/")
		var g := BenchPart.goes(place)
		return BenchView.WORDS.get(g, "") + (" %d" % BenchPart.number(place) if bench().places().get(g, 0) > 1 else "")
	if id.begins_with("shelf/"): return game.bench.sort(game.bench.get_part(id.trim_prefix("shelf/")).get("sort", "")).get("name", "Gone")
	return ""

func fill(into: VBoxContainer, id: String) -> void:
	if id.begins_with("shelf/"): _shelf(into, id.trim_prefix("shelf/"))
	elif id == "place/": _whole(into)
	elif id.begins_with("place/"): _place(into, id.trim_prefix("place/"))
	elif game.device(id).has("parts") and App.view != "bench": into.add_child(Kit.button("Open on the workbench", func() -> void: App.stage.go("bench", { machine = id, fit = true }), "", "bench"))

func _whole(into: VBoxContainer) -> void:
	var v := bench()
	var k := v.kind()
	var b := v.build()
	if k.sort == "network": into.add_child(Kit.fact("Ports", str(k.ports.filter(func(p: Dictionary) -> bool: return p.role == "net").size())))
	else:
		into.add_child(Kit.fact("Cores", str(k.gives.compute)))
		if k.gives.has("speed"): into.add_child(Kit.fact("Speed of one core", "%d%%" % roundi(k.gives.speed * 100)))
		into.add_child(Kit.fact("Storage", "%d TB" % k.gives.storage))
		if k.gives.has("graphics"): into.add_child(Kit.fact("Graphics", str(k.gives.graphics)))
		if k.gives.has("encryption"): into.add_child(Kit.fact("Encryption", "Yes"))
	into.add_child(Kit.fact("Uses", "%s to %s" % [PowerPart.text(k.idle), PowerPart.text(k.max)]))
	into.add_child(Kit.fact("New", MoneyPart.euro(k.price)))
	for w: String in game.bench.worries(k): into.add_child(Kit.words(w, false))
	if k.sort != "network":
		var disks: int = k.drives
		into.add_child(_named("Disks that may die without losing data", Kit.choice(range(clampi(disks, 1, 3)).map(func(n: int) -> Array: return [n, ["None", "One", "Two"][n]]), b.guard, func(n: int) -> void: _guard(n))))
	if v.machine:
		into.add_child(Kit.flow([Kit.button("Done", func() -> void: App.show_thing(v.machine), "Main"), Kit.button("Use as a design", func() -> void: App.stage.go("bench", { plan = b, fit = true }))]))
		return
	var cases := BenchPart.CASES.keys().filter(func(c: String) -> bool: return BenchPart.CASES[c].lock == "" or game.unlocked(BenchPart.CASES[c].lock))
	into.add_child(_named("Case", Kit.choice(cases.map(func(c: String) -> Array: return [c, c.to_upper() if c != "switch" else "Switch"]), b.case, func(c: String) -> void: v.set_case(c))))
	into.add_child(_named("Start from", Kit.flow(game.catalog.for_sale().filter(func(o: Dictionary) -> bool: return not o.build.is_empty() and o.build.case in cases).map(func(o: Dictionary) -> Button: return Kit.button(o.name, func() -> void: App.stage.go("bench", { plan = o.build, fit = true }))), 6)))
	var name := Kit.field(v.plan_name, "Name of your design", func(t: String) -> void: v.plan_name = t.strip_edges(); v._plan_changed())
	name.text_changed.connect(func(t: String) -> void: v.plan_name = t.strip_edges())
	into.add_child(name)
	into.add_child(Kit.flow([Kit.button("Save design", func() -> void: _save(false)), Kit.button("Save and order one", func() -> void: _save(true), "Main")]))

func _guard(n: int) -> void:
	var v := bench()
	var b := v.build().duplicate(true)
	b.guard = n
	if v.machine: App.did(game.bench.refit(v.machine, b))
	else: v.plan.guard = n; v._plan_changed()

func _save(order_one: bool) -> void:
	var v := bench()
	var r := game.bench.design(v.plan_name, v.plan)
	if not App.did(r, "%s is in the shop now." % v.plan_name): return
	if order_one and App.did(game.gear.buy(r.kind), "%s is on the trolley." % v.plan_name): App.go("rack")

func _named(name: String, c: Control) -> Control: return Kit.column([Kit.label(name, 15, 600, true), c], 6)

func _place(into: VBoxContainer, place: String) -> void:
	var v := bench()
	var whole := Kit.button("Whole machine", func() -> void: App.select("place/"), "", "M14 6l-6 6 6 6")
	whole.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	into.add_child(whole)
	var g := BenchPart.goes(place)
	var now: String = v.build().parts.get(place, "")
	if v.covered(place):
		into.add_child(Kit.words("A graphics card takes the place of three disks, so this place is not free."))
		return
	if now:
		var part: Dictionary = v.thing().parts[place]
		var s := game.bench.sort(now)
		into.add_child(Kit.label(s.name, 17, 600))
		if part.broken: into.add_child(Kit.words("It is broken.", false))
		elif part.wear > 0.02: into.add_child(Kit.fact("Worn", "%d%%" % roundi(part.wear * 100)))
		if game.bench.can_tune(now) and game.unlocked("tool:tune"):
			var fast: float = 1.0 + part.tune * BenchPart.STEP
			into.add_child(_named("Speed", Kit.choice([[-3, "Frugal"], [-1, "Calm"], [0, "Normal"], [1, "Quick"], [3, "Fast"]], part.tune, func(n: int) -> void: App.did(v.tune(place, n)))))
			into.add_child(Kit.fact("Speed and power", "%d%% for %s" % [roundi(fast * 100), PowerPart.text(s.max * pow(fast, 3))]))
		into.add_child(Kit.button("Take it out", func() -> void: App.did(v.clear_place(place))))
	var many: int = v.places()[g]
	if many > 2 and g != "bay": into.add_child(Kit.toggle("Fill every place with my choice", filling, func(on: bool) -> void: filling = on; App.selected_changed.emit()))
	var rest: Dictionary = v.build().parts.duplicate()
	rest.erase(place)
	for s: String in game.bench.for_sale(g):
		if game.bench.misfit(v.build().case, place, s, rest) or (s == now and not (filling and many > 2)): continue
		var k := game.bench.sort(s)
		var why := game.lock_reason(k.lock) if k.lock else ""
		var spare: int = v.shelf().filter(func(p: Dictionary) -> bool: return p.sort == s and not p.broken).size() if v.machine else 0
		var b := Kit.button("From shelf" if spare else MoneyPart.euro(k.price), func() -> void: _choose(place, s), "Tint")
		b.name = "Fit " + k.name
		b.disabled = why != "" and not spare
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var watts := " %s at full work." % PowerPart.text(k.max) if k.max >= 10 else ""
		into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(k.name, 16, 600), Kit.words(why if why else k.about + watts)], 0)), b], 12))
	if g == "bay" and game.unlocked("tool:port"): into.add_child(Kit.button("Design your own port", func() -> void: App.stage.go("plug", { make = true, fit = true })))
	if g == "cpu" and game.unlocked("tool:chip"): into.add_child(Kit.button("Design your own chip", func() -> void: App.go("chip", { fit = true })))

func _choose(place: String, s: String) -> void:
	var v := bench()
	var g := BenchPart.goes(place)
	if not filling or v.places()[g] <= 2 or g == "bay": App.did(v.set_place(place, s)); return
	var b := v.build().duplicate(true)
	for i: int in v.places()[g]:
		var at := "%s%d" % [g, i + 1]
		var rest: Dictionary = b.parts.duplicate()
		rest.erase(at)
		if not game.bench.misfit(b.case, at, s, rest): b.parts[at] = s
	if v.machine: App.did(game.bench.refit(v.machine, b))
	else: v.plan = b; v._plan_changed()

func _shelf(into: VBoxContainer, id: String) -> void:
	var p: Dictionary = game.bench.data.shelf.get(id, {})
	if not p: return
	into.add_child(Kit.words(game.bench.sort(p.sort).about))
	into.add_child(Kit.fact("State", "Broken" if p.broken else "As good as new" if p.wear < 0.02 else "%d%% worn" % roundi(p.wear * 100)))
	into.add_child(Kit.words("Drag it to a ringed place in the machine."))
	into.add_child(Kit.button("Sell for %s" % MoneyPart.euro(game.bench.worth(p)) if game.rules.money else "Throw away", func() -> void: App.did(game.bench.sell_part(id)); App.select("place/")))
