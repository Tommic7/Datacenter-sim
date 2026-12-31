extends CardPart
## Something outside that makes or keeps power: "p1:sun", "p1:wind", "p1:water", "p1:store", "p1:homes".
func order() -> int: return 10
func title(id: String) -> String: return GreenPart.SORTS[id.get_slice(":", 1)].name if game.green.knows(id) else ""

static func kw(n: float) -> String: return "%.1f kW" % n
static func kwh(n: float) -> String: return "%.1f kWh" % n if n < 100 else "%d kWh" % roundi(n)

func fill(into: VBoxContainer, id: String) -> void:
	if not game.green.knows(id): return
	var g := game.green
	var sort := id.get_slice(":", 1)
	var p := id.get_slice(":", 0)
	var spec: Dictionary = GreenPart.SORTS[sort]
	var n := g.count(id)
	into.add_child(Kit.words(spec.about))
	if n and sort in ["sun", "wind", "water"]: into.add_child(Kit.live("Makes now", func() -> String: return kw(g.makes(id))))
	match sort:
		"sun", "wind": into.add_child(Kit.fact("One makes at most", kw(g.rules_kw(sort))))
		"water": into.add_child(Kit.fact("Always makes", kw(g.rules_kw(sort))))
		"store":
			if n:
				into.add_child(Kit.live("Holds now", func() -> String: return "%s of %s" % [kwh(g.place(p).kwh), kwh(g.most_kwh(p))]))
				into.add_child(Kit.toggle("Also fill when power is cheap", g.place(p).night, func(on: bool) -> void: App.did(g.fill_when_cheap(p, on))))
			else: into.add_child(Kit.fact("One cabinet holds", kwh(game.rules.store_kwh)))
		"homes": if n: into.add_child(Kit.live("Heat they get", func() -> String: return kw(g.heat_now(p))))
	if g.most(id) > 1: into.add_child(Kit.fact("You have", "%d of %d" % [n, g.most(id)]))
	var acts := []
	if n < g.most(id):
		var why := g.why_not(id)
		if why and game.money.cannot(g.price_of(sort)) == "": into.add_child(Kit.words(why + ".", false))
		var buy := Kit.button(("Add %s for %s" if n else "Buy %s for %s") % [spec.one, MoneyPart.euro(g.price_of(sort))] if game.rules.money else "Add %s" % spec.one, func() -> void: App.did(g.buy(id)), "Main")
		buy.name = "Buy " + sort
		buy.disabled = why != ""
		acts.append(buy)
	if n: acts.append(Kit.button(("Sell one for %s" if g.most(id) > 1 else "Sell it for %s") % MoneyPart.euro(g.price_of(sort) / 2) if game.rules.money else "Take one away" if g.most(id) > 1 else "Take it away", func() -> void: App.did(g.sell(id))))
	into.add_child(Kit.flow(acts))
