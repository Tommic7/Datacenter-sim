extends Sheet
## The other companies: what they have, what they can promise, and what you can do with them.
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
		var buy := Kit.button("Buy them for %s" % MoneyPart.euro(p.price(r)), func() -> void: _buy(r))
		buy.name = "Buy " + who.name
		buy.disabled = game.money.cannot(p.price(r)) != ""
		into.add_child(buy)

func _buy(r: String) -> void:
	var name: String = RivalsPart.LIST[r].name
	App.say("This cannot be undone. You get their machines, and three of their customers want a place here within 40 days.", "Buy " + name, func() -> void:
		if App.did(game.part("rivals").buy(r), "%s is yours." % name): App.open_sheet("customers"))
