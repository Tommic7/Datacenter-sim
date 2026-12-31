extends CardPart
func order() -> int: return 10
func title(id: String) -> String: return game.rack(id).get("name", "")

func fill(into: VBoxContainer, id: String) -> void:
	var r := game.rack(id)
	if not r: return
	var all := game.gear.in_rack(id)
	var used: int = all.reduce(func(n: int, d: Dictionary) -> int: return n + game.kind(d).u, 0)
	into.add_child(Kit.fact("Space", "%d of %d units used" % [used, r.units]))
	into.add_child(Kit.fact("Uses", PowerPart.text(all.reduce(func(n: float, d: Dictionary) -> float: return n + game.power.watts(d), 0.0))))
	var acts := [Kit.button("Look into it" if game.water.is_bath(id) else "Open it", func() -> void: App.go("rack", { rack = id, fit = true }), "Main")]
	if all.is_empty(): acts.append(Kit.button("Sell for %s" % MoneyPart.euro((game.room.rack_price(r.units) + game.water.worth(id)) / 2), func() -> void: App.did(game.room.sell_rack(id))))
	into.add_child(Kit.flow(acts))
