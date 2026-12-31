extends CardPart
## The power room: the switchboard "p1", a feed "p1:A", a generator "p1:0", or the space for one "p1:new".
func order() -> int: return 10
func _place(id: String) -> String: return id.get_slice(":", 0)
func title(id: String) -> String:
	if not game.supply.knows(id): return ""
	if not ":" in id: return "Power"
	var what := id.get_slice(":", 1)
	return "Generator" if what == "new" else "Generator %d" % (what.to_int() + 1) if what.is_valid_int() else "Feed " + what

func fill(into: VBoxContainer, id: String) -> void:
	if not game.supply.knows(id): return
	for a: Dictionary in game.alerts.list(): if a.target == id: into.add_child(Kit.words("%s. %s" % [a.title, a.fix], false))
	var what := id.get_slice(":", 1) if ":" in id else ""
	if not what: _board(into, id)
	elif what == "new": _new(into, _place(id))
	elif what.is_valid_int(): _generator(into, _place(id), what.to_int())
	else: _feed(into, id)

func _price(p: float) -> String: return MoneyPart.euro(p) if game.rules.money else ""
static func time(s: float) -> String: return "" if not is_finite(s) else "%d seconds" % roundi(s) if s < 90 else "%d minutes" % roundi(s / 60)
static func priced(text: String, price: String) -> String: return "%s, %s" % [text, price] if price else text

func _board(into: VBoxContainer, p: String) -> void:
	into.add_child(Kit.live("Machines use", func() -> String: return PowerPart.text(game.power.wanted(p))))
	into.add_child(Kit.live("With cooling", func() -> String: return PowerPart.text(game.supply.ask(p) * 1000)))
	var n := game.supply.generators(p).size()
	if n: into.add_child(Kit.fact("Generators give", PowerPart.text(game.supply.generators(p).reduce(func(k: float, g: Dictionary) -> float: return k + g.kw * 1000, 0.0))))
	into.add_child(Kit.words("Each feed has its own switch, batteries and pipe to the racks. A machine on both feeds keeps running when one goes off."))

func _feed(into: VBoxContainer, f: String) -> void:
	var b := game.supply.feed(f)
	var off: bool = game.power.data.down.has(f)
	into.add_child(Kit.live("Carries", func() -> String: return PowerPart.text(game.power.feed_watts(f))))
	if b.kw > 0:
		into.add_child(Kit.live("Charge", func() -> String: return "%d%%" % roundi(game.supply.feed(f).batt * 100)))
		if game.power.feed_watts(f) > 0: into.add_child(Kit.live("Lasts at this load", func() -> String:
			var full := game.supply.feed(f)
			return time(game.supply._life(full.kw, f) * full.health * full.batt)))
	var next := game.supply.next_battery(f)
	var acts := []
	if b.bad: acts.append(Kit.button(priced("Replace the power module", _price(game.rules.ups_repair_price)), func() -> void: App.did(game.supply.repair_ups(f)), "Main"))
	if b.kw > 0 and b.health < 0.8: acts.append(Kit.button(priced("Fit new cells", _price(game.supply.new_cells_price(f))), func() -> void: App.did(game.supply.new_cells(f)), "" if b.bad else "Main"))
	if next:
		into.add_child(Kit.words(("%s would keep this feed up for %s." % [next.name, time(next.seconds)]) if game.power.feed_watts(f) > 0 else "Batteries keep a feed up while the grid is out."))
		var buy := Kit.button(priced("Fit " + next.name.to_lower(), _price(next.price)), func() -> void: App.did(game.supply.buy_battery(f)), "Main" if not acts and not off else "")
		buy.name = "Buy batteries"
		acts.append(buy)
	acts.append(Kit.button("Switch the feed on" if off else "Switch the feed off", func() -> void: App.did(game.power.switch_feed(f, off)), "Main" if off else ""))
	into.add_child(Kit.flow(acts))

func _generator(into: VBoxContainer, p: String, i: int) -> void:
	var g: Dictionary = game.supply.generators(p)[i]
	into.add_child(Kit.fact("Gives at most", PowerPart.text(g.kw * 1000)))
	into.add_child(Kit.live("Fuel", func() -> String:
		var all := game.supply.generators(p)
		return "%d%%" % roundi(all[i].fuel * 100) if i < all.size() else ""))
	if not g.bad and g.state == "idle" and game.supply.grid_up(p): into.add_child(Kit.words("It starts by itself %d seconds after the grid fails." % roundi(game.rules.generator_seconds)))
	var acts := []
	if g.bad: acts.append(Kit.button(priced("Fit a new starter", _price(game.rules.generator_repair_price)), func() -> void: App.did(game.supply.repair_generator(p, i)), "Main"))
	elif not game.supply.grid_up(p) and g.state in ["idle", "stuck"]: acts.append(Kit.button("Start it by hand", func() -> void: App.did(game.supply.start_generator(p, i)), "Main"))
	if g.fuel < 0.98: acts.append(Kit.button(priced("Fill the tank", _price(game.rules.tank_price * (1 - g.fuel))), func() -> void: App.did(game.supply.refuel(p, i)), "Main" if not acts and g.fuel < 0.4 else ""))
	acts.append(Kit.button("Sell for %s" % _price(game.rules.generator_price / 2) if game.rules.money else "Take it away", func() -> void:
		if App.did(game.supply.sell_generator(p, i)): App.select("")))
	into.add_child(Kit.flow(acts))

func _new(into: VBoxContainer, p: String) -> void:
	into.add_child(Kit.words("Runs on diesel. It starts by itself when the grid fails, and carries the machines and their cooling for as long as there is fuel."))
	into.add_child(Kit.fact("Gives at most", PowerPart.text(game.rules.generator_kw * 1000)))
	into.add_child(Kit.fact("This place asks for", PowerPart.text(game.supply.ask(p) * 1000)))
	var why := game.lock_reason("generator")
	if why: into.add_child(Kit.words(why, false))
	var buy := Kit.button("Buy for %s" % _price(game.rules.generator_price) if game.rules.money else "Place it", func() -> void: App.did(game.supply.buy_generator(p)), "Main")
	buy.name = "Buy generator"
	buy.disabled = why != "" or game.money.cannot(game.rules.generator_price) != ""
	into.add_child(buy)
