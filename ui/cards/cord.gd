extends CardPart
## The card beside a cable up close: what is in it, or the choices for an own one, or the next step of the work.
static var code := false

func order() -> int: return 5
func view() -> CordView: return App.stage.views.cord
func title(id: String) -> String:
	if not id.get_slice("/", 0) in ["cord", "layer"] or not "/" in id: return ""
	var v := view()
	if v.part == "hands": return "Made by hand"
	return v.shown().name if not v.making() else v.recipe.name if v.recipe.name else "Your own cable"

func fill(into: VBoxContainer, id: String) -> void:
	if title(id) == "": return
	var v := view()
	if v.part == "hands": _hands(into)
	elif v.making(): _make(into)
	else: _look(into)

func _parts(r: Dictionary) -> Array:
	return [["wires", "Copper"], ["glass", "Glass"], ["cores", "Power"], ["between", "Filling"], ["shield", "Shield"], ["sleeve", "Outside"], ["extras", "Extras"]]

# ---------- a cable that hangs somewhere ----------

func _look(into: VBoxContainer) -> void:
	var v := view()
	var c := game.cable(v.cable)
	if not c: return
	var r := v.shown()
	var rate := game.wiring.rating(c)
	for ref: String in [c.a, c.b]: into.add_child(Kit.words(game.gear.port_name(ref), false))
	into.add_child(Kit.choice([["wires", "Cut open"], ["sleeve", "Outside"]], "wires" if v.inside() else "sleeve", func(s: String) -> void: v.go_part(s)))
	if c.type == "power": into.add_child(Kit.fact("Current", "%.1f of %s A" % [game.cords.amps_in(c), rate.amps]))
	else: into.add_child(Kit.fact("Speed", PlugsPart.speed_text(rate.speed)))
	_inside(into, r)
	var known: Dictionary = CordsPart.KNOWN.get(game.wiring.sort_of(c), {})
	if known: into.add_child(Kit.words(known.about))
	if v.inside(): into.add_child(Kit.words("Pull the sleeve to and fro."))
	into.add_child(Kit.button("Design my own cable from this", func() -> void: _from(r, c)))
	into.add_child(Kit.button("Make one like it by hand", func() -> void: v.start_hands()))
	_swap(into, c)
	into.add_child(Kit.button("Back to the rack", func() -> void: App.show_thing(c.id)))

func _inside(into: VBoxContainer, r: Dictionary) -> void:
	var me := CordsPart.report(r)
	if r.wires: into.add_child(Kit.fact("Copper wires", "%d of %s mm" % [r.wires, r.wire]))
	if r.fibres: into.add_child(Kit.fact("Glass fibres", str(r.fibres)))
	if r.cores: into.add_child(Kit.fact("Power wires", "%d of %s mm" % [r.cores, r.core]))
	if r.shields: into.add_child(Kit.fact("Shields", str(r.shields)))
	into.add_child(Kit.fact("Thickness", "%s mm" % me.d))

func _from(r: Dictionary, c := {}) -> void:
	var mine := r.duplicate(true)
	mine.erase("shop")
	if c: for f: Array in [["paint", c.paint], ["stripe", c.spec.get("stripe", "")], ["plug", c.spec.get("plug_a", "")]]: if f[1]: mine[f[0]] = f[1]
	if CordsPart.KNOWN.values().any(func(k: Dictionary) -> bool: return k.name == mine.name): mine.name = ""
	App.stage.go("cord", { make = true, recipe = mine, fit = true })

## Give this one, its bundle, or every cable of its sort another cable.
func _swap(into: VBoxContainer, c: Dictionary) -> void:
	var mine: Array = game.wiring.sorts_for(c.a, c.b).filter(func(s: String) -> bool: return s != game.wiring.sort_of(c))
	if not mine: return
	into.add_child(_named("Replace it by", Kit.flow(mine.map(func(s: String) -> Button: return Kit.button(WiringPart.SORTS[s].name, func() -> void: _replace(c, s))), 6)))
func _replace(c: Dictionary, s: String) -> void: if App.did(game.wiring.change(c.id, { sort = s })): view().redraw(); App.selected_changed.emit()

# ---------- an own one ----------

func _make(into: VBoxContainer) -> void:
	var v := view()
	var r := v.recipe
	var me := CordsPart.report(r)
	into.add_child(Kit.choice(_parts(r), v.part, func(s: String) -> void: v.go_part(s)))
	match v.part:
		"wires":
			into.add_child(_number("Wires", r.wires, 2, 0, CordsPart.MOST.wires, func(n: float) -> void: r.wires = int(n)))
			into.add_child(_number("Thickness in mm", r.wire, 0.05, 0.2, 1.0, func(x: float) -> void: r.wire = x))
			into.add_child(_named("Twisted in pairs", Kit.choice([[0.0, "Not"], [0.35, "Loosely"], [0.7, "Well"], [1.0, "Tightly"]], r.twist, func(x: float) -> void: v.edit(func() -> void: r.twist = x))))
			into.add_child(Kit.words("Two wires make a pair. Twisted ones do not hear the noise from outside."))
		"glass":
			into.add_child(_number("Fibres", r.fibres, 2, 0, CordsPart.MOST.fibres, func(n: float) -> void: r.fibres = int(n)))
			into.add_child(Kit.words("One fibre sends and one listens, 100 Gb/s for every two."))
		"cores":
			into.add_child(_number("Power wires", r.cores, 1, 0, CordsPart.MOST.cores, func(n: float) -> void: r.cores = int(n)))
			into.add_child(_number("Thickness in mm", r.core, 0.1, 0.3, 2.0, func(x: float) -> void: r.core = x))
			into.add_child(Kit.words("One brings the power, one takes it back, a third is the earth wire. Thicker ones carry more."))
		"between":
			into.add_child(_choices(CordsPart.FILLINGS, r.filling, func(f: String) -> void: r.filling = f))
			into.add_child(Kit.toggle("Strong threads", r.strength, func(on: bool) -> void: v.edit(func() -> void: r.strength = on)))
			into.add_child(Kit.words("Yellow threads that take the pull, so the cable does not tear."))
		"shield":
			into.add_child(Kit.choice([[0, "None"], [1, "Foil"], [2, "Foil and braid"], [3, "Three layers"]], r.shields, func(n: int) -> void: v.edit(func() -> void: r.shields = n)))
			into.add_child(Kit.words("Metal around the wires keeps noise out. Every layer makes copper faster, and the cable thicker."))
		"sleeve": _outside(into)
		"extras":
			for f: String in CordsPart.FEATURES:
				into.add_child(Kit.toggle(CordsPart.FEATURES[f].name, f in r.features, func(on: bool) -> void: v.edit(func() -> void: if on: r.features.append(f) else: r.features.erase(f))))
				into.add_child(Kit.words(CordsPart.FEATURES[f].about))
	_result(into, me)

func _outside(into: VBoxContainer) -> void:
	var v := view()
	var r := v.recipe
	into.add_child(_choices(CordsPart.SLEEVES, r.sleeve, func(s: String) -> void: r.sleeve = s))
	var shape := func(name: String, f: String) -> Button: return Kit.toggle(name, r[f], func(on: bool) -> void: v.edit(func() -> void: r[f] = on))
	into.add_child(Kit.flow([shape.call("See-through", "clear"), shape.call("Flat", "flat"), shape.call("Coiled", "coil")], 6))
	if r.flat: into.add_child(Kit.words("A flat cable leaves room for the air behind the rack."))
	if r.coil: into.add_child(Kit.words("A coil rolls itself up, so nothing hangs loose."))
	into.add_child(Kit.field(r.text, "Text on the cable", func(t: String) -> void: v.edit(func() -> void: r.text = t.strip_edges().left(24))))
	into.add_child(_named("Colour", Swatches.pick(r.paint, func(c: String) -> void: v.edit(func() -> void: r.paint = c))))
	into.add_child(_named("Second colour", Swatches.pick(r.stripe, func(c: String) -> void: v.edit(func() -> void: r.stripe = c), "None")))
	into.add_child(_named("Colour of the plugs", Swatches.pick(r.plug, func(c: String) -> void: v.edit(func() -> void: r.plug = c), "Same")))

func _result(into: VBoxContainer, me: Dictionary) -> void:
	var v := view()
	var r := v.recipe
	if me.why: into.add_child(Kit.words(me.why, false))
	else:
		into.add_child(Kit.fact("Carries", CordsPart.carries(me)) if CordsPart.carries(me).length() < 24 else Kit.words("Carries %s." % CordsPart.carries(me), false))
		into.add_child(Kit.fact("Thickness", "%s mm" % me.d))
		into.add_child(Kit.fact("Price of 2 m", MoneyPart.euro(WiringPart._cost({ start = me.start, per_metre = me.metre }, 2.0))))
	for n: Dictionary in me.notes: into.add_child(Kit.words(n.text, not n.bad))
	var cords := game.cords
	var name := Kit.field(r.name, "Name of your cable", func(t: String) -> void: r.name = t.strip_edges().left(24))
	name.text_changed.connect(func(t: String) -> void: r.name = t.strip_edges().left(24))
	into.add_child(name)
	var make := Kit.button("Make it for %s" % MoneyPart.euro(CordsPart.FEE) if game.rules.money else "Make it", func() -> void:
		if App.did(cords.make(r)): App.say("%s is ready. Choose it for any cable that fits." % r.name, "Rack", func() -> void: App.go("rack")), "Main")
	make.disabled = me.why != ""
	into.add_child(Kit.flow([make, Kit.toggle("Share it as a code", code, func(on: bool) -> void: code = on; App.selected_changed.emit())]))
	if code:
		into.add_child(Kit.button("Copy the code of this cable", func() -> void: DisplayServer.clipboard_set(CordsPart.to_code(r)); App.say("Copied.")))
		into.add_child(Kit.field("", "Paste a code here", func(t: String) -> void: _read(t)))
	into.add_child(_named("Start from a real one", Kit.flow(CordsPart.KNOWN.keys().map(func(k: String) -> Button: return Kit.button(CordsPart.KNOWN[k].name, func() -> void: _from(CordsPart.known(k)))), 6)))
	var mine := cords.for_sale()
	if mine: into.add_child(_named("Your cables", Kit.flow(mine.map(func(o: String) -> Button: return Kit.button(cords.data.made[o].name, func() -> void: _from(cords.data.made[o]))), 6)))
	for o: String in mine: if CordsPart.id_of(CordsPart.clean(r)) == o:
		into.add_child(Kit.button("Use %s for every cable it fits" % r.name, func() -> void: _everywhere(o)))
		into.add_child(Kit.button("Stop making %s" % r.name, func() -> void: App.did(cords.drop(o))))

func _everywhere(sort: String) -> void:
	var all := game.cables().filter(func(c: Dictionary) -> bool: return CordsPart.takes(WiringPart.SORTS[sort].recipe, c.type)).map(func(c: Dictionary) -> String: return c.id)
	var r := game.cords.swap_all(all, sort)
	if App.did(r): App.say("%d cables for %s." % [r.count, MoneyPart.euro(r.price)], "Undo", func() -> void: game.undo())

func _read(t: String) -> void:
	if t.strip_edges() == "": return
	var r := CordsPart.from_code(t)
	if not r: App.say("That is not the code of a cable."); return
	App.stage.go("cord", { make = true, recipe = r, fit = true })

# ---------- by hand ----------

const STEPS := {
	"strip": ["Pull the end of the sleeve off.", "Do it for me"],
	"order": ["Put the wires in the right order. Drag one up or down.", "Put them in order for me"],
	"polish": ["Rub the glass until no dust is left. Light has to get through a core thinner than a hair.", "Polish it for me"],
	"press": ["Push the plug onto the end until it clicks.", "Do it for me"],
}
func _hands(into: VBoxContainer) -> void:
	var v := view()
	var c := v.job()
	if not c: return
	into.add_child(Kit.label("First end" if v.end == 0 else "Second end", 15, 600, true))
	if STEPS.has(v.stage):
		into.add_child(Kit.words(STEPS[v.stage][0], false))
		if v.stage == "order":
			into.add_child(Kit.words("From 1 to 8: white-orange, orange, white-green, blue, white-blue, green, white-brown, brown. Any order works, as long as it is the same at both ends and pairs stay together."))
			into.add_child(Kit.button("Next", func() -> void: v.next(), "Main"))
		if v.stage == "polish" and v.clean[v.end] > 0.05: into.add_child(Kit.button("Next", func() -> void: v.next(), "Main"))
		into.add_child(Kit.button(STEPS[v.stage][1], func() -> void: v.skip()))
	elif v.stage == "again":
		into.add_child(Kit.words("That end is done.", false))
		into.add_child(Kit.flow([Kit.button("Make the other end the same", func() -> void: v.other_end(true), "Main"), Kit.button("Make it by hand too", func() -> void: v.other_end(false))]))
	elif v.stage == "done": _test(into, c)
	into.add_child(Kit.button("Stop", func() -> void: v.go_part("wires")))

func _test(into: VBoxContainer, c: Dictionary) -> void:
	var v := view()
	var sort := game.wiring.sort_of(c)
	var work := v.work()
	if work.has("wires"):
		var s := WiringPart.speed_of(work.wires[0], work.wires[1])
		into.add_child(Kit.words("All eight wires come through. It runs at full speed." if s == INF else "It works, and only at 0.1 Gb/s. Some wires are crossed or not beside their partner." if s > 0 else "Dead. Wires 1, 2, 3 and 6 have to arrive at the same number.", false))
	elif work.has("clean"): into.add_child(Kit.words("The light comes through clearly." if work.clean >= 0.9 else "It works, and dust takes part of the light." if work.clean > 0.5 else "No light gets through. It needs more polishing.", false))
	else: into.add_child(Kit.words("Both plugs sit tight.", false))
	var own := "" if sort.begins_with("made-") else sort
	var plan := game.wiring.plan(c.a, c.b, { sort = own } if own else {})
	into.add_child(Kit.button("Hang it for %s" % MoneyPart.euro(CordsPart.hand_price(plan)) if game.rules.money else "Hang it", func() -> void: _hang([], own), "Main"))
	var bundle: Array = game.cords.bundle(c.id)
	if bundle.size() > 1: into.add_child(Kit.button("The whole bundle, %d cables" % bundle.size(), func() -> void: _hang(bundle, own)))
	var all: Array = game.looks.alike(c.id)
	if all.size() > bundle.size(): into.add_child(Kit.button("Every cable for this use, %d of them" % all.size(), func() -> void: _hang(all, own)))
	into.add_child(Kit.button("Start again", func() -> void: v.start_hands()))
func _hang(many: Array, sort: String) -> void:
	var v := view()
	var r := game.cords.by_hand(v.cable, sort, v.work(), many)
	if not App.did(r): return
	App.say("Your own cable hangs in the rack." if r.count == 1 else "%d of your own cables hang in the rack, for %s." % [r.count, MoneyPart.euro(r.price)])
	App.show_thing(v.cable)

# ---------- bits ----------

func _named(name: String, c: Control) -> Control: return Kit.column([Kit.label(name, 15, 600, true), c], 6)
func _choices(from: Dictionary, now: String, run: Callable) -> Control:
	var v := view()
	return Kit.column([Kit.choice(from.keys().map(func(k: String) -> Array: return [k, from[k].name]), now, func(k: String) -> void: v.edit(func() -> void: run.call(k))), Kit.words(from[now].about)], 6)
func _number(name: String, now: float, by: float, least: float, most: float, run: Callable) -> Control:
	var v := view()
	return Kit.number(name, now, by, least, most, func(x: float) -> void: v.edit(func() -> void: run.call(x)))
