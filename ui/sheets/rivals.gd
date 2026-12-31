extends Sheet
## The other companies: what they have, what they can promise, and what you can do with them.
var asking := "" # the rival you are about to buy

func title() -> String: return "Rivals"
func in_dock() -> bool: return false

func fill(into: VBoxContainer) -> void:
	var p: RivalsPart = game.part("rivals")
	into.add_child(Kit.words("They sometimes ask less for the same job. When you turn a job down they may get it, and when you win one they shrink.", false))
	for r: String in RivalsPart.LIST:
		var x: Dictionary = p.data.all[r]
		var who: Dictionary = RivalsPart.LIST[r]
		into.add_child(Kit.label(who.name, 18, 650))
		if x.state != "open":
			into.add_child(Kit.words("Yours now." if x.state == "yours" else "They went out of business."))
			continue
		into.add_child(RivalRoom.make(who, p.racks(r)))
		into.add_child(Kit.words(who.about))
		into.add_child(Kit.column([Kit.fact("They ask", "%d%% of the usual price" % roundi(who.share * 100)), Kit.fact("Size", "%d cores" % int(x.cores)), Kit.fact("Jobs won and lost", "%d and %d" % [x.won, x.lost])], 4))
		var with_you: bool = p.data.partner == r
		into.add_child(Kit.toggle("Work together, %s a month" % MoneyPart.euro(p.fee(r)), with_you, func(on: bool) -> void: App.did(p.team_up(r if on else ""))))
		if with_you: into.add_child(Kit.words("When one of your customers goes offline, %s runs them until you are back, for half the money. Up to %d cores each." % [who.name, int(x.cores * RivalsPart.HELP)]))
		if asking == r:
			into.add_child(Kit.words("This cannot be undone. You get their machines, and three of their customers want a place here within 40 days.", false))
			var yes := Kit.button("Buy for %s" % MoneyPart.euro(p.price(r)), func() -> void:
				if App.did(p.buy(r), "%s is yours." % who.name): asking = ""; App.open_sheet("customers"), "Main")
			yes.name = "Yes, buy " + who.name
			into.add_child(Kit.flow([yes, Kit.button("Not now", func() -> void: asking = ""; again())]))
			continue
		var buy := Kit.button("Buy them for %s" % MoneyPart.euro(p.price(r)), func() -> void: asking = r; again())
		buy.name = "Buy " + who.name
		buy.disabled = game.money.cannot(p.price(r)) != ""
		into.add_child(buy)
