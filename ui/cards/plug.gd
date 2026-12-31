extends CardPart
## The card beside a port up close: what it is, or the choices for an own one.
static var reals := false
static var code := false

func order() -> int: return 5
func view() -> PlugView: return App.stage.views.plug
func title(id: String) -> String:
	if not id.get_slice("/", 0) in ["plug", "corner", "pin"] or not "/" in id: return ""
	var v := view()
	return v.def.name if v.making() and v.def.name else "Your own port" if v.making() else v.shown().name

func fill(into: VBoxContainer, id: String) -> void:
	if ":" in id and game.gear.port(id): into.add_child(Kit.button("Look inside", func() -> void: App.stage.go("plug", { ref = id, fit = true }))); return
	if title(id) == "": return
	var v := view()
	if v.making(): _make(into, id)
	else: _look(into)

# ---------- a port that exists ----------

func _look(into: VBoxContainer) -> void:
	var v := view()
	var d := v.shown()
	if v.ref: into.add_child(Kit.words(game.gear.port_name(v.ref), false))
	if d.has("words"):
		into.add_child(Kit.fact("Speed" if not d.words.ends_with(" A") else "Carries", d.words) if d.words.length() < 26 else Kit.words(d.words, false))
		into.add_child(Kit.words(d.about))
	else: _facts(into, PlugsPart.report(d))
	into.add_child(Kit.fact("Opening", "%.1f × %.1f mm" % [d.w, d.h]))
	into.add_child(Kit.fact("Contacts", str(d.pins.size())))
	into.add_child(Kit.fact("Stays in with", PlugsPart.LOCKS[d.lock].name.to_lower()))
	into.add_child(Kit.fact("Which way up", "Either" if PlugsPart.either_way(d) else "One way only"))
	if v.ref:
		if v._out: into.add_child(Kit.button("Leave the cable out", func() -> void: v.leave_out()))
		elif not v._in and v._to:
			var made := game.wiring.plan(v.ref, v._to)
			into.add_child(Kit.words("Push the plug in to connect it to %s.%s" % [game.gear.port_name(v._to), " The cable costs %s." % MoneyPart.euro(made.price) if made.ok and game.rules.money else ""], false))
		elif not v._in: into.add_child(Kit.words("There is no free port that fits this one yet."))
	var row := []
	if v._in and d.lock in ["screw", "twist", "lever", "key"]: row.append(Kit.button("Undo the lock" if v._held > 0.5 else "Lock it", func() -> void: v.use_lock()))
	elif not v._in and v.has_plug(): row.append(Kit.button("Turn the plug over", func() -> void: v.turn_over()))
	row.append(Kit.button("Make my own from this", func() -> void: _from(d)))
	if v.ref: row.append(Kit.button("Back to the rack", func() -> void: App.show_thing(v.ref)))
	into.add_child(Kit.flow(row))
	if not v.ref: _real_ones(into)

func _real_ones(into: VBoxContainer) -> void:
	var v := view()
	into.add_child(Kit.label("Real connectors", 15, 600, true))
	into.add_child(Kit.flow(PlugsPart.KNOWN.keys().map(func(k: String) -> Button: return Kit.button(PlugsPart.KNOWN[k].name, func() -> void: App.stage.go("plug", { known = k, fit = true }), "Main" if v.known == k else "")), 6))
	into.add_child(Kit.button("Back to my own port", func() -> void: App.stage.go("plug", { make = true, fit = true })))

func _from(d: Dictionary) -> void:
	var mine := d.duplicate(true)
	if d.has("words"): mine.name = ""
	App.stage.go("plug", { make = true, def = mine, fit = true })

func _facts(into: VBoxContainer, r: Dictionary) -> void:
	if r.speed > 0 or not r.amps: into.add_child(Kit.fact("Speed", PlugsPart.speed_text(r.speed) if r.speed else "Nothing"))
	if r.amps: into.add_child(Kit.fact("Carries", "%s A" % r.amps))
	if r.copper > 10 and not r.glass: into.add_child(Kit.fact("Reaches", "%d m" % r.reach))

# ---------- an own one ----------

func _make(into: VBoxContainer, id: String) -> void:
	var v := view()
	var d := v.def
	var r := PlugsPart.report(d)
	into.add_child(Kit.choice([["shape", "Shape"], ["pins", "Contacts"], ["extras", "Lock and extras"], ["try", "Try it"]], v.step, func(s: String) -> void: v.go_step(s)))
	match v.step:
		"shape": _shape(into, id)
		"pins": _pins(into, id, r)
		"extras": _extras(into)
		"try":
			_facts(into, r)
			into.add_child(Kit.words(PlugsPart.LOCKS[d.lock].about))
			into.add_child(Kit.button("Turn the plug over", func() -> void: v.turn_over()) if not v._in else Kit.button("Undo the lock" if v._held > 0.5 else "Lock it", func() -> void: v.use_lock()))
	if v.step != "pins": for n: Dictionary in r.notes: if n.bad: into.add_child(Kit.words(n.text, false))
	_finish(into, r)

func _shape(into: VBoxContainer, id: String) -> void:
	var v := view()
	var d := v.def
	if v.drawing: into.add_child(Kit.words("Draw one closed loop on the paper.", false))
	elif id.begins_with("corner/"):
		var i := id.get_slice("/", 1).to_int()
		into.add_child(Kit.flow([Kit.button("Add a corner beside it", func() -> void: _add_corner(i)), Kit.button("Remove this corner", func() -> void: _drop_corner(i))]))
	else: into.add_child(Kit.words("Pull a corner, or a whole edge by its dot."))
	into.add_child(Kit.flow([Kit.toggle("Draw it freely", v.drawing, func(on: bool) -> void: v.drawing = on; v.redraw(); App.selected_changed.emit()),
		Kit.toggle("Both sides match", v.mirror, func(on: bool) -> void:
			v.mirror = on
			if on: v.edit(func() -> void: d.points = PlugsPart.mirrored(d.points); PlugsPart.refit(d))
			else: v.redraw(); App.selected_changed.emit())], 6))
	into.add_child(_number("Width in mm", d.w, 0.5, 3.0, PlugsPart.LARGEST.x, func(x: float) -> void: d.w = x))
	into.add_child(_number("Height in mm", d.h, 0.5, 2.5, PlugsPart.LARGEST.y, func(x: float) -> void: d.h = x))
	into.add_child(_named("Corners", Kit.choice([[0.0, "Sharp"], [0.2, "Soft"], [0.5, "Rounder"], [1.0, "Round"]], d.round, func(x: float) -> void: v.edit(func() -> void: d.round = x))))
	into.add_child(_named("Start again from", Kit.flow(PlugsPart.SHAPES.keys().map(func(s: String) -> Button: return Kit.button(PlugsPart.SHAPES[s].name, func() -> void: _start(s))) + [Kit.button("A real connector", func() -> void: App.stage.go("plug", { known = "usb-c", fit = true }))], 6)))

func _start(s: String) -> void:
	var from: Dictionary = PlugsPart.SHAPES[s]
	var d := view().def
	view().edit(func() -> void:
		d.points = PlugsPart._points(from.points) if from.has("points") else PlugsPart.ring(from.sides)
		d.round = from.round
		d.w = from.get("w", 14.0)
		d.h = from.get("h", 14.0)
		PlugsPart.arrange(d, _jobs(d)))
func _add_corner(i: int) -> void:
	var d := view().def
	if d.points.size() >= PlugsPart.MAX_CORNERS: App.say("That is as many corners as it takes."); return
	view().edit(func() -> void: d.points.insert(i + 1, (d.points[i] as Vector2).lerp(d.points[(i + 1) % d.points.size()], 0.5)))
func _drop_corner(i: int) -> void:
	var d := view().def
	var rest: Array = d.points.duplicate()
	rest.remove_at(i)
	if rest.size() < 3 or not PlugsPart.simple(PlugView._to_unit(rest)): App.say("The shape needs this corner."); return
	App.select("plug/")
	view().edit(func() -> void: d.points = rest; PlugsPart.refit(d))
static func _jobs(d: Dictionary) -> Array: return d.pins.map(func(p: Dictionary) -> String: return p.job)

func _pins(into: VBoxContainer, id: String, r: Dictionary) -> void:
	var v := view()
	var d := v.def
	_facts(into, r)
	for n: Dictionary in r.notes: into.add_child(Kit.words(n.text, not n.bad))
	if id.begins_with("pin/") and id.get_slice("/", 1).to_int() < d.pins.size():
		var i := id.get_slice("/", 1).to_int()
		var pin: Dictionary = d.pins[i]
		into.add_child(Kit.label("Contact %d" % (i + 1), 17, 600))
		into.add_child(Kit.choice(PlugsPart.JOBS.keys().map(func(j: String) -> Array: return [j, PlugsPart.JOBS[j].name]), pin.job, func(j: String) -> void: v.edit(func() -> void: pin.job = j)))
		into.add_child(Kit.toggle("Longer, so it touches first", pin.first, func(on: bool) -> void: v.edit(func() -> void: pin.first = on)))
		into.add_child(Kit.button("Remove it", func() -> void: App.select("plug/"); v.edit(func() -> void: d.pins.remove_at(i))))
	else: into.add_child(Kit.words("Drag a contact to its place, or tap it to change it. A line joins the two contacts of a pair."))
	if r.notes.any(func(n: Dictionary) -> bool: return n.bad): into.add_child(Kit.button("Arrange them for me", func() -> void: v.edit(func() -> void: PlugsPart.arrange(d, _jobs(d))), "Tint"))
	for j: String in PlugsPart.JOBS:
		var have := _jobs(d).count(j)
		into.add_child(_number(PlugsPart.JOBS[j].name, have, 1 if j == "power" else 2, 0, PlugsPart.MAX_PINS - d.pins.size() + have, func(n: float) -> void: _set_count(j, int(n))))
	into.add_child(_number("Thickness in mm", d.thick, 0.1, 0.2, 3.0, func(x: float) -> void: d.thick = x))
	into.add_child(_named("Made of", Kit.choice(PlugsPart.METALS.keys().map(func(m: String) -> Array: return [m, PlugsPart.METALS[m].name]), d.metal, func(m: String) -> void: v.edit(func() -> void: d.metal = m))))

func _set_count(job: String, n: int) -> void:
	var d := view().def
	var out := []
	for j: String in PlugsPart.JOBS: for i in (n if j == job else _jobs(d).count(j)): out.append(j)
	d.thick = maxf(d.thick, 2.0) if job == "power" and n and not "power" in _jobs(d) else d.thick
	PlugsPart.arrange(d, out)

func _extras(into: VBoxContainer) -> void:
	var v := view()
	var d := v.def
	into.add_child(_named("What keeps the plug in", Kit.choice(PlugsPart.LOCKS.keys().map(func(l: String) -> Array: return [l, PlugsPart.LOCKS[l].name]), d.lock, func(l: String) -> void: v.edit(func() -> void: d.lock = l))))
	into.add_child(Kit.words(PlugsPart.LOCKS[d.lock].about))
	for f: String in PlugsPart.FEATURES:
		into.add_child(Kit.toggle(PlugsPart.FEATURES[f].name, f in d.features, func(on: bool) -> void: v.edit(func() -> void: if on: d.features.append(f) else: d.features.erase(f))))
		into.add_child(Kit.words(PlugsPart.FEATURES[f].about))
	into.add_child(_named("Colour of the port", Swatches.pick(d.shell, func(c: String) -> void: v.edit(func() -> void: d.shell = c if c else "#3a404c"))))
	into.add_child(_named("Colour inside", Swatches.pick(d.inside, func(c: String) -> void: v.edit(func() -> void: d.inside = c if c else "#14171d"))))

func _finish(into: VBoxContainer, r: Dictionary) -> void:
	var v := view()
	var d := v.def
	var plugs: PlugsPart = game.part("plugs")
	if r.why: into.add_child(Kit.words(r.why, false))
	else:
		into.add_child(Kit.fact("One place holds", "1 port" if r.fits == 1 else "%d ports" % r.fits))
		into.add_child(Kit.fact("Price for that", MoneyPart.euro(plugs._block("", d.merged({ shop = true })).price)))
	var name := Kit.field(d.name, "Name of your port", func(t: String) -> void: d.name = t.strip_edges().left(24))
	name.text_changed.connect(func(t: String) -> void: d.name = t.strip_edges().left(24))
	into.add_child(name)
	var make := Kit.button("Make it for %s" % MoneyPart.euro(PlugsPart.FEE) if game.rules.money else "Make it", func() -> void:
		if App.did(plugs.make(d)): App.say("%s is ready. Put it in a port bay of any machine." % d.name, "Workbench", func() -> void: App.go("bench")), "Main")
	make.disabled = r.why != ""
	into.add_child(Kit.flow([make, Kit.toggle("Share it as a code", code, func(on: bool) -> void: code = on; App.selected_changed.emit())]))
	if code:
		into.add_child(Kit.button("Copy the code of this port", func() -> void: DisplayServer.clipboard_set(PlugsPart.to_code(d)); App.say("Copied.")))
		into.add_child(Kit.field("", "Paste a code here", func(t: String) -> void: _read(t)))
	var mine: Array = plugs.data.made.keys().filter(func(o: String) -> bool: return plugs.data.made[o].shop)
	if mine:
		into.add_child(_named("Your ports", Kit.flow(mine.map(func(o: String) -> Button: return Kit.button(plugs.data.made[o].name, func() -> void: _from(plugs.data.made[o]))), 6)))
		for o: String in mine: if plugs.data.made[o].name == d.name and PlugsPart.id_of(PlugsPart.clean(d)) == o: into.add_child(Kit.button("Stop selling %s" % d.name, func() -> void: App.did(plugs.drop(o))))

func _read(t: String) -> void:
	if t.strip_edges() == "": return
	var d := PlugsPart.from_code(t)
	if not d: App.say("That is not the code of a port."); return
	App.stage.go("plug", { make = true, def = d, fit = true })

func _named(name: String, c: Control) -> Control: return Kit.column([Kit.label(name, 15, 600, true), c], 6)
## A number to step up and down, or to type.
func _number(name: String, now: float, by: float, least: float, most: float, run: Callable) -> Control:
	var v := view()
	var put := func(x: float) -> void: v.edit(func() -> void: run.call(snappedf(clampf(x, least, most), 0.01)))
	var text := str(int(now)) if now == roundf(now) else str(snappedf(now, 0.01))
	var field := Kit.field(text, "", func(t: String) -> void: if t.replace(",", ".").is_valid_float(): put.call(t.replace(",", ".").to_float()))
	field.custom_minimum_size.x = 62
	field.size_flags_horizontal = Control.SIZE_SHRINK_END
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var less := Kit.button("−", func() -> void: put.call(now - by))
	less.name = "Less " + name
	var more := Kit.button("+", func() -> void: put.call(now + by))
	more.name = "More " + name
	return Kit.row([Kit.stretch(Kit.label(name, 16)), less, field, more], 6)
