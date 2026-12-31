extends CardPart
## The card on the workbench: the machine as a whole, one place in it, or a part on the shelf.
static var filling := false # put the next choice in every place of that sort
static var on_top := false # of a processor or graphics card: its cooler instead of the chip
static var beside := false # choosing a second machine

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
	var old: Dictionary = v.old()
	if old and not old.done: _old(into, v); return
	if k.sort == "network": into.add_child(Kit.fact("Ports", str(k.ports.filter(func(p: Dictionary) -> bool: return p.role == "net").size())))
	else:
		into.add_child(Kit.fact("Cores", str(k.gives.compute)))
		if k.gives.has("speed"): into.add_child(Kit.fact("Speed of one core", "%d%%" % roundi(k.gives.speed * 100)))
		into.add_child(Kit.fact("Storage", "%d TB" % k.gives.storage))
		if k.gives.has("graphics"): into.add_child(Kit.fact("Graphics", str(k.gives.graphics)))
		if k.gives.has("encryption"): into.add_child(Kit.fact("Encryption", "Yes"))
	into.add_child(Kit.fact("Uses", "%s to %s" % [PowerPart.text(k.idle), PowerPart.text(k.max)]))
	into.add_child(Kit.fact("New", MoneyPart.euro(k.price)))
	for w: String in game.bench.worries(k) + (game.inside.worries(b, v.thing().parts) if v.has_inside() else ([] as Array[String])): into.add_child(Kit.words(w, false))
	if k.sort != "network":
		var disks: int = k.drives
		into.add_child(_named("Disks that may die without losing data", Kit.choice(range(clampi(disks, 1, 3)).map(func(n: int) -> Array: return [n, ["None", "One", "Two"][n]]), b.guard, func(n: int) -> void: _guard(n))))
	if v.machine:
		if old: into.add_child(Kit.flow([_sell(v), Kit.button("Keep it in your collection", func() -> void: if App.did(game.part("salvage").keep(v.machine), "It stands in your collection now."): App.open_sheet("salvage"))]))
		_dusty(into, v)
		_second(into, v)
		into.add_child(Kit.flow([Kit.button("Done", func() -> void: App.show_thing(v.machine), "Main"), Kit.button("Use as a design", func() -> void: App.stage.go("bench", { plan = b, fit = true }))]))
		return
	var cases := BenchPart.CASES.keys().filter(func(c: String) -> bool: return BenchPart.CASES[c].lock == "" or game.unlocked(BenchPart.CASES[c].lock))
	into.add_child(_named("Case", Kit.choice(cases.map(func(c: String) -> Array: return [c, c.to_upper() if c != "switch" else "Switch"]), b.case, func(c: String) -> void: v.set_case(c))))
	into.add_child(_named("Start from", Kit.flow(game.catalog.for_sale().filter(func(o: Dictionary) -> bool: return not o.build.is_empty() and o.build.case in cases).map(func(o: Dictionary) -> Button: return Kit.button(o.name, func() -> void: App.stage.go("bench", { plan = o.build, fit = true }))), 6)))
	var name := Kit.field(v.plan_name, "Name of your design", func(t: String) -> void: v.plan_name = t.strip_edges(); v._plan_changed())
	name.text_changed.connect(func(t: String) -> void: v.plan_name = t.strip_edges())
	into.add_child(name)
	into.add_child(Kit.flow([Kit.button("Save design", func() -> void: _save(false)), Kit.button("Save and order one", func() -> void: _save(true), "Main")]))

# ---------- old machines, and two machines at once ----------

static var tried := {} # machine -> what it did when its button was pressed last

## A machine from the pile that does not work yet. What it can do is not known, so the card says what the player can find out.
func _old(into: VBoxContainer, v: BenchView) -> void:
	var s: SalvagePart = game.part("salvage")
	var id := v.machine
	var parts: Array = v.thing().parts.values()
	into.add_child(Kit.words("Bought for %s because it does not work. Press its button to see how far it gets, or test its parts." % MoneyPart.euro(v.old().paid)))
	into.add_child(Kit.flow([Kit.button("Try it", func() -> void: _try(v), "Main", "power"), Kit.button("Test every part", func() -> void: App.did(s.test_all(id)); tried.erase(id))]))
	if tried.get(id, {}).get("at") == game.state.next and tried[id].parts == _print(v): for step: Dictionary in tried[id].steps: into.add_child(_step(step))
	var dead: Array = v.thing().parts.keys().filter(func(p: String) -> bool: return v.thing().parts[p].broken and not v.thing().parts[p].get("unsure", false))
	if dead: into.add_child(Kit.words("Broken: %s." % ", ".join(dead.map(func(p: String) -> String: return game.bench.sort(v.thing().parts[p].sort).name.to_lower())), false))
	elif parts.all(func(p: Dictionary) -> bool: return not p.get("unsure", false)): into.add_child(Kit.words("All its parts work." + (" Look at its board." if v.old().caps else ""), false))
	if v.old().caps and tried.has(id): into.add_child(Kit.words("Some round capacitors on the board have burst. Tap one to solder in a new one for %s." % MoneyPart.euro(game.rules.cap_price), false))
	_dusty(into, v)
	_second(into, v)
	into.add_child(Kit.flow([_sell(v), Kit.button("Done", func() -> void: App.show_thing(id))]))

func _dusty(into: VBoxContainer, v: BenchView) -> void:
	if v.old().get("dirt"): into.add_child(Kit.toggle("Brush the dust out", v.brushing, func(on: bool) -> void: v.brushing = on; again()))

func _sell(v: BenchView) -> Button:
	var s: SalvagePart = game.part("salvage")
	return Kit.button("Sell for %s" % MoneyPart.euro(s.worth(v.thing())) if game.rules.money else "Throw away", func() -> void:
		var r := s.sell(v.machine)
		if App.did(r, "Sold. You made %s on it." % MoneyPart.euro(r.get("profit", 0)) if r.get("profit", 0) > 0 else "Sold."): if v.beds == [""]: App.open_sheet("salvage"))

func _print(v: BenchView) -> int: return hash([v.build().parts, v.old().get("caps", []), v.thing().parts.values().map(func(p: Dictionary) -> bool: return p.broken)])
func _try(v: BenchView) -> void:
	var name: String = v.thing().name
	var r: Dictionary = game.part("salvage").attempt(v.machine)
	if not App.did(r): return
	tried[v.machine] = { steps = r.steps, parts = _print(v), at = game.state.next }
	App.felt.emit("press", v.machine, 1.0)
	App.selected_changed.emit()
	if r.works: App.say("%s works again." % name)
func _step(s: Dictionary) -> Control:
	var mark: Array = { ok = ["check", Look.c.good_ink], warn = ["M12 6v8M12 18h.01", Look.c.warn_ink], fail = ["close", Look.c.warn_ink], wait = ["M8 12h8", Look.c.soft] }[s.state]
	var t := TextureRect.new()
	t.texture = Icons.picture(mark[0])
	t.modulate = mark[1]
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(24, 24)
	t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return Kit.row([t, Kit.stretch(Kit.column([Kit.label(s.name, 16, 600), Kit.words(s.words)], -2))], 10)

func _second(into: VBoxContainer, v: BenchView) -> void:
	if v.other():
		var o := game.device(v.other())
		into.add_child(Kit.words("%s lies beside it. Drag parts from one to the other." % o.name))
		if game.device(v.machine).has("old") or o.has("old"): into.add_child(Kit.button("Make one good machine from both", func() -> void: _combine(v), "Tint"))
		into.add_child(Kit.button("Put %s away" % o.name, func() -> void: v.enter({ machine = v.machine }); App.stage.fit()))
		return
	var could := game.devices().filter(func(d: Dictionary) -> bool: return d.id != v.machine and d.get("parts") and not d.on and BenchPart.CASES.get(game.catalog.kind(d.kind).build.get("case"), {}).get("places", {}).has("cpu"))
	if not could: return
	into.add_child(Kit.toggle("Lay another machine beside it", beside, func(on: bool) -> void: beside = on; again()))
	if beside: into.add_child(Kit.flow(could.slice(0, 8).map(func(d: Dictionary) -> Button: return Kit.button(d.name, func() -> void: beside = false; v.enter({ beside = d.id }); App.view_changed.emit(); App.stage.fit())), 6))

func _combine(v: BenchView) -> void:
	var r: Dictionary = game.part("salvage").combine(v.machine, v.other())
	if not App.did(r): return
	v.turn_to(v.beds.find(r.machine))
	var name: String = game.device(r.machine).name
	App.say("%s got %d good part%s. %s" % [name, r.moved, "" if r.moved == 1 else "s", "Try it." if r.works else "Something is still wrong with it."])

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
		into.add_child(Kit.words("A graphics card or a radiator takes the place of three disks, so this place is not free."))
		return
	if g in ["cpu", "card"] and now:
		into.add_child(Kit.choice([[false, WORD[g]], [true, "Cooler and paste" if g == "cpu" else "Cooler"]], on_top, func(on: bool) -> void: on_top = on; again()))
		var heat: Dictionary = v.look().chips.get(place, {})
		if heat:
			var runs: bool = v.machine != "" and game.power.running(v.thing())
			into.add_child(Kit.fact("Warmth now" if runs else "At full work", "%d °C" % roundi(game.inside.chip(v.thing(), place) if runs else heat.degrees), Look.c.warn_ink if heat.pace < 0.99 else Look.c.ink))
			if heat.pace < 0.99 and game.rules.chip_heat: into.add_child(Kit.words("Too hot. It slows down to %d%% to stay below %d °C." % [roundi(heat.pace * 100), roundi(game.rules.chip_slow)], false))
		if on_top: _cooler(into, v, place); return
	if now:
		var part: Dictionary = v.thing().parts[place]
		var s := game.bench.sort(now)
		into.add_child(Kit.label(s.name, 17, 600))
		if part.get("unsure"): into.add_child(Kit.row([Kit.stretch(Kit.words("Nobody tested it yet.")), Kit.button("Test it", func() -> void: _test(part.id), "Main")]))
		elif part.broken: into.add_child(Kit.words("It is broken.", false))
		elif part.wear > 0.02: into.add_child(Kit.fact("Worn", "%d%%" % roundi(part.wear * 100)))
		if game.bench.can_tune(now) and game.unlocked("tool:tune"):
			var fast: float = 1.0 + part.tune * BenchPart.STEP
			into.add_child(_named("Speed", Kit.choice([[-3, "Frugal"], [-1, "Calm"], [0, "Normal"], [1, "Quick"], [3, "Fast"]], part.tune, func(n: int) -> void: App.did(v.tune(place, n)))))
			into.add_child(Kit.fact("Speed and power", "%d%% for %s" % [roundi(fast * 100), PowerPart.text(s.max * pow(fast, 3))]))
		var acts := [Kit.button("Take it out", func() -> void: App.did(v.clear_place(place)))]
		var there := _room_beside(v, place, now) if v.other() else ""
		if there: acts.append(Kit.button("Put it in %s" % game.device(v.other()).name, func() -> void: App.did(game.bench.swap(part.id, v.other(), there))))
		into.add_child(Kit.flow(acts))
	var many: int = v.places()[g]
	if many > 2 and g != "bay": into.add_child(Kit.toggle("Fill every place with my choice", filling, func(on: bool) -> void: filling = on; App.selected_changed.emit()))
	var rest: Dictionary = v.build().parts.duplicate()
	rest.erase(place)
	_offers(into, v, place, now, rest, many)
	if g == "cpu" and game.unlocked("tool:chip"): into.add_child(Kit.button("Design your own chip", func() -> void: App.go("chip", { fit = true })))

## The first place in the other machine where this part does some good.
func _room_beside(v: BenchView, place: String, s: String) -> String:
	var b := 1 - v.cur
	var part: Dictionary = v.thing().parts[place]
	var best := ""
	for to: String in v.every_place(b): if BenchPart.goes(to) == BenchPart.goes(place) and v._can(to, { sort = s, part = part, from = place, bed = v.cur }, b):
		var there: Dictionary = v.thing(b).parts.get(to, {})
		if there and there.broken and not there.get("unsure"): return to # instead of a dead one, before any empty place
		if not best: best = to
	return best

func _test(part: String) -> void:
	var r: Dictionary = game.part("salvage").test(part)
	if App.did(r): App.felt.emit("tick", part, 0.6); App.say("It works." if r.works else "It is broken.")

const WORD := { cpu = "Processor", card = "Graphics card" }

## What stands on a chip, and the paste between them.
func _cooler(into: VBoxContainer, v: BenchView, place: String) -> void:
	var at := InsidePart.cooler_of(place)
	var now: String = v.build().parts.get(at, "")
	var g := BenchPart.goes(at)
	if place.begins_with("cpu"):
		var paste: Dictionary = v.thing().parts[place].get("paste", {})
		into.add_child(Kit.fact("Paste", InsidePart.verdict(paste), Look.c.warn_ink if paste and (paste.cover < 0.8 or InsidePart.shorted(v.thing().parts[place])) else Look.c.ink))
		if v.machine: into.add_child(Kit.button("Spread the paste yourself", func() -> void: _paste(v, place), "Tint"))
	into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label("The cooler that came with it" if g == "cool" else "Its own fans", 16, 600), Kit.words("Good enough for most work." if g == "cool" else "They blow its heat into the case.")], 0)),
		Kit.label("In use", 16, 600, true) if not now else Kit.button("Put back", func() -> void: App.did(v.clear_place(at)), "Tint")], 12))
	var rest: Dictionary = v.build().parts.duplicate()
	rest.erase(at)
	_offers(into, v, at, now, rest, 1)
	if game.inside.is_wet(v.thing().parts.get(at, {})) and not v.build().parts.has("loop1"):
		into.add_child(Kit.button("Choose a pump and radiator", func() -> void: App.select("place/loop1"), "Main"))

func _paste(v: BenchView, place: String) -> void:
	var why := game.inside.why_not_open(v.machine, place)
	if why: App.say(why); return
	App.stage.go("socket", { machine = v.machine, place = place, fit = true })

## Everything for sale that fits here.
func _offers(into: VBoxContainer, v: BenchView, place: String, now: String, rest: Dictionary, many: int) -> void:
	for s: String in game.bench.for_sale(BenchPart.goes(place)):
		if BenchPart.goes(place) in BenchView.ON_TOP and s == now:
			into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(game.bench.sort(s).name, 16, 600), Kit.words(game.bench.sort(s).about)], 0)), Kit.label("In use", 16, 600, true)], 12))
			continue
		if game.bench.misfit(v.build().case, place, s, rest) or (s == now and not (filling and many > 2)): continue
		var k := game.bench.sort(s)
		var why := game.lock_reason(k.lock) if k.lock else ""
		var spare: int = v.shelf().filter(func(p: Dictionary) -> bool: return p.sort == s and not p.broken and not p.get("unsure", false)).size() if v.machine else 0
		var b := Kit.button("From shelf" if spare else MoneyPart.euro(k.price), func() -> void: _choose(place, s), "Tint")
		b.name = "Fit " + k.name
		b.disabled = why != "" and not spare
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var watts := " %s at full work." % PowerPart.text(k.max) if k.max >= 10 else ""
		into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(k.name, 16, 600), Kit.words(why if why else k.about + watts)], 0)), b], 12))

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
	if p.get("unsure"): into.add_child(Kit.row([Kit.stretch(Kit.words("Nobody tested it yet.")), Kit.button("Test it", func() -> void: _test(id), "Main")]))
	else: into.add_child(Kit.fact("State", "Broken" if p.broken else "As good as new" if p.wear < 0.02 else "%d%% worn" % roundi(p.wear * 100)))
	into.add_child(Kit.words("Drag it to a ringed place in the machine."))
	into.add_child(Kit.button("Sell for %s" % MoneyPart.euro(game.bench.worth(p)) if game.rules.money else "Throw away", func() -> void: App.did(game.bench.sell_part(id)); App.select("place/")))
