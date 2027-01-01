extends Play
## Looking inside a cable, designing one, and putting one together by hand.

func run() -> void:
	var g := App.game
	var rack: String = g.racks()[0].id
	g.set_rule("start_seconds", 0.0)
	var ids := {}
	for d: Dictionary in g.gear.loose():
		ids[d.kind] = d.id
		g.gear.mount(d.id, rack)
		g.gear.cable_up(d.id)
		g.power.switch_on(d.id, true)
	g.money.data.cash = 200000.0
	var id := ""
	for c: Dictionary in g.gear.cables_of(ids.compute): if c.type == "copper": id = c.id
	App.show_thing(id)
	await wait(0.6)
	await press("Look inside")
	await wait(0.6)
	var v: CordView = App.stage.views.cord
	ok(App.view == "cord" and not v.making(), "the cable up close")
	await shot("c-real")
	var was := v.peel
	await pull(on_screen("edge"), on_screen("edge") + Vector2(-9, 0) * v.zoom)
	ok(v.peel < was - 0.2, "the sleeve slides")
	await shot("c-closed")
	await press("Design my own cable from this")
	await wait(0.5)
	ok(v.making() and v.recipe.wires == 8, "a copy to change")
	await press("Shield")
	await press("Foil and braid")
	await press("Filling")
	await press("Foam")
	await press("Strong threads")
	await wait(0.2)
	await shot("c-shield")
	ok(CordsPart.report(v.recipe).copper > 30, "fast now: %s" % CordsPart.report(v.recipe).copper)
	await press("Copper")
	await press("More Wires")
	ok(v.recipe.wires == 10, "two more")
	await press("Less Wires")
	await press("Outside")
	await wait(0.4)
	await press("Braided")
	await press("Coiled")
	v.edit(func() -> void: v.recipe.text = "RIVER"; v.recipe.paint = "#2f6b4f"; v.recipe.stripe = "#f4f6f8"; v.recipe.plug = "#dca83a"; v.recipe.name = "River")
	await wait(0.3)
	await shot("c-outside")
	await press("Extras")
	await press("Light along the cable")
	await press("Screen on the plug")
	await wait(0.3)
	await shot("c-extras")
	await press("Glass")
	await press("More Fibres")
	await wait(0.3)
	await press("Power")
	await press("More Power wires")
	await press("More Power wires")
	await wait(0.2)
	await shot("c-everything")
	await press("Make it for €150")
	ok(g.cords.for_sale().size() == 1, "made")
	var sort: String = g.cords.for_sale()[0] if g.cords.for_sale() else ""
	await press("Use River for every cable it fits")
	ok(g.wiring.sort_of(g.cable(id)) == sort, "it hangs in the rack")
	App.show_thing(id)
	await wait(0.8)
	await shot("c-rack")
	# by hand
	await press("Look inside")
	await wait(0.4)
	await press("Make one like it by hand")
	await wait(0.4)
	await shot("h1-strip")
	await pull(on_screen("off"), on_screen("off") + Vector2(-12, 0) * v.zoom)
	ok(v.stage == "order", "the sleeve is off: %s" % v.stage)
	await shot("h2-mixed")
	var want: String = WiringPart.ORDERS.T568B
	for pin in 8: # as a player would: from the top, take the wire you need and drag it there
		var at: int = v.orders[0].find(want[pin])
		if at != pin: await pull(on_screen("wire/%d" % at), on_screen("wire/%d" % pin))
	ok(v.orders[0] == want, "in order: %s" % v.orders[0])
	await shot("h3-order")
	await press("Next")
	await wait(0.2)
	await shot("h4-press")
	await pull(on_screen("plug"), on_screen("plug") + Vector2(18, 0) * v.zoom)
	ok(v.stage == "again", "it clicks")
	await press("Make the other end the same")
	await wait(2.0)
	await shot("h5-test")
	var cash: float = g.money.data.cash
	await press("Hang it…")
	ok(g.cable(id).spec.get("wires") == [want, want] and g.money.data.cash < cash, "it hangs there")
	# glass
	var glass := ""
	for c: Dictionary in g.cables(): if c.type == "fibre": glass = c.id
	if glass:
		g.wiring.change(glass, { sort = "multi" })
		App.stage.go("cord", { cable = glass, fit = true })
		await wait(0.4)
		await shot("c-glass")
		await press("Make one like it by hand")
		await press("Do it for me")
		await wait(0.2)
		await shot("h6-dust")
		for i in 8: await pull(on_screen("tip") + Vector2(-3, 0) * v.zoom, on_screen("tip") + Vector2(4, 2) * v.zoom)
		ok(v.clean[0] > 0.4, "cleaner: %s" % v.clean[0])
		for i in 8: await pull(on_screen("tip") + Vector2(-3, 0) * v.zoom, on_screen("tip") + Vector2(4, 2) * v.zoom)
		await shot("h7-clean")
	var cord := ""
	for c: Dictionary in g.cables(): if c.type == "power": cord = c.id
	App.stage.go("cord", { cable = cord, fit = true })
	await wait(0.4)
	await shot("c-cord")
