extends CardPart
## The front of a server: its cover, handles, latch and small screen. The same on the workbench and in the rack.
static var shown := false
static var part := "cover"
static var alike := false

func order() -> int: return 90
func bench() -> BenchView: return App.stage.views.bench

func fill(into: VBoxContainer, id: String) -> void:
	var here := id == "place/" and App.view == "bench"
	var d: Dictionary = bench().thing() if here else game.device(id)
	if not d.get("parts") or (here and not bench().has_inside()): return
	var k: Dictionary = bench().kind() if here else game.kind(d)
	if k.sort != "server": return
	var f: Dictionary = bench().front() if here else game.front.now(d)
	if FrontArt.has_cover(f) and (here or App.stage.now.get("face") == "front"):
		into.add_child(Kit.button("Open the front cover" if FrontArt.shut(d, f) else "Close the front cover", func() -> void: FrontArt.toggle(d.id)))
	into.add_child(Kit.toggle("Front", shown, func(on: bool) -> void: shown = on; bench().punching = false; again()))
	if not shown: return
	var put := func(field: String, value: String) -> void:
		if here and alike and bench().machine: App.did(game.front.set_front(d.id, field, value, true))
		elif here: App.did(bench().set_front(field, value))
		else: App.did(game.front.set_front(d.id, field, value, alike))
	into.add_child(Kit.choice([["cover", "Cover"], ["handle", "Handles"], ["latch", "Latch"], ["screen", "Screen"]].filter(func(o: Array) -> bool: return o[0] != "latch" or FrontArt.has_cover(f)), part, func(p: String) -> void: part = p; bench().punching = false; again()))
	var names := func(all: Dictionary) -> Array: return all.keys().map(func(n: String) -> Array: return [n, all[n] if all[n] is String else all[n].name])
	match part:
		"cover":
			into.add_child(Kit.choice(names.call(FrontPart.COVERS), f.get("cover", ""), func(n: String) -> void: FrontArt.set_open(d.id, false); put.call("cover", n)))
			if FrontArt.has_cover(f):
				var air := FrontPart.lets_through(f)
				into.add_child(Kit.fact("Lets air through", "Enough" if air >= 0.99 else "%d%% of what it needs" % roundi(air * 100), Look.c.ink if air >= 0.99 else Look.c.warn_ink))
				if f.cover == "own":
					if here:
						into.add_child(Kit.toggle("Punch holes with a finger", bench().punching, func(on: bool) -> void: _punch(d.id, on)))
						into.add_child(Kit.flow([Kit.button("Close all", func() -> void: put.call("holes", "0".repeat(f.holes.length()))), Kit.button("Open all", func() -> void: put.call("holes", "1".repeat(f.holes.length())))]))
					else: into.add_child(Kit.words("Punch the holes on the workbench."))
				into.add_child(Swatches.pick(f.get("paint", ""), func(c: String) -> void: put.call("paint", c), "Like the machine"))
		"handle", "latch":
			var all: Dictionary = FrontPart.HANDLES if part == "handle" else FrontPart.LATCHES
			into.add_child(Kit.choice(names.call(all), f.get(part, ""), func(n: String) -> void: put.call(part, n)))
			into.add_child(Kit.label("Colour of handles and latch", 15, 600, true))
			into.add_child(Swatches.pick(f.get("trim", ""), func(c: String) -> void: put.call("trim", c)))
		"screen":
			if not d.parts.has("screen1"):
				into.add_child(Kit.words("A small screen that shows its name, heat, power, or whatever you write on it."))
				var price: int = game.bench.sort("screen").price
				into.add_child(Kit.button("Add a screen for %s" % MoneyPart.euro(price) if game.rules.money else "Add a screen", func() -> void: App.did(bench().set_place("screen1", "screen") if here else game.bench.fit(d.id, "screen1", "screen")), "Main"))
			else:
				into.add_child(Kit.choice(names.call(FrontPart.SHOWS), f.get("show", "name"), func(n: String) -> void: put.call("show", n)))
				if f.get("show") == "words": into.add_child(Kit.field(f.get("words", ""), "Your words", func(t: String) -> void: put.call("words", t.strip_edges())))
				into.add_child(Swatches.pick(f.get("ink", ""), func(c: String) -> void: put.call("ink", c)))
				into.add_child(Kit.button("Take the screen off", func() -> void: App.did(bench().clear_place("screen1") if here else game.bench.take(d.id, "screen1"))))
	if d.id == "plan": return
	into.add_child(Kit.toggle("Every machine of this kind", alike, func(on: bool) -> void: alike = on; again()))
	var kept: Dictionary = game.part("salvage").data.kept
	if kept: into.add_child(Kit.column([Kit.label("Use the front of", 15, 600, true), Kit.flow(kept.values().map(func(o: Dictionary) -> Button: return Kit.button(o.old.model, func() -> void: _borrow(o, d.id))), 6)], 6))

func _punch(id: String, on: bool) -> void:
	FrontArt.set_open(id, false)
	bench().punching = on
	bench().brushing = false
	if on: App.stage.look_at_box(bench().place_of("front").grow(20))
	else: App.stage.fit()
	again()
func _borrow(o: Dictionary, to: String) -> void:
	if App.did(game.front.give(o.front, to)): App.did(game.looks.paint([to], o.paint))
