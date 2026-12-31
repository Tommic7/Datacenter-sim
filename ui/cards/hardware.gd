extends CardPart
## Broken, worn or missing parts of a machine, each with its own button, and one for all.
func order() -> int: return 8

func fill(into: VBoxContainer, id: String) -> void:
	var d := game.device(id)
	if not d or game.gear.is_strip(d): return
	if game.power.watts(d) > 0.0: into.add_child(Kit.live("Liquid around it" if game.water.in_bath(d) else "Air it takes in", func() -> String: return "%d°C" % roundi(game.air.temp(d))))
	var trouble := game.power.trouble_text(d)
	if trouble and d.on: into.add_child(Kit.words(trouble + ".", false))
	var bad := game.hardware.wrong(d)
	for w: Dictionary in bad:
		var sort := BenchPart.goes(w.place)
		if not HardwarePart.SORTS.has(sort): continue
		var name: String = HardwarePart.SORTS[sort]
		var swap := Kit.button("Fit one" if w.state == "empty" else "Swap", func() -> void: App.did(game.hardware.swap(id, w.place)), "Tint")
		swap.name = "Swap " + w.place
		var cost := "one on the shelf" if game.hardware.spare(w.sort) else MoneyPart.euro(game.bench.sorts[w.sort].price) if game.rules.money else ""
		var state: String = { dead = "Failed", worn = "Wearing out", empty = "Missing" }.get(w.state, "")
		into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label("%s %d" % [name.left(1).to_upper() + name.substr(1), BenchPart.number(w.place)], 16, 600), Kit.label("%s, %s" % [state, cost] if cost else state, 15, 450, true)], 0)), swap], 10))
	if bad.size() > 1 or (not bad and game.hardware.trouble(d) == "data"):
		var price := game.hardware.fix_price(id)
		into.add_child(Kit.button("Bring the backup back" if not bad else "Fix it all for %s" % MoneyPart.euro(price) if price and game.rules.money else "Fix it all", func() -> void:
			var r := game.hardware.fix(id)
			if App.did(r) and r.left: App.say("%d parts are left." % r.left), "Tint"))
	if game.hardware.array(d) == "rebuilding": into.add_child(Kit.words("A new disk is being filled from the others."))
