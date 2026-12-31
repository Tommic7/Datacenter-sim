extends Test

func _pair(g: Game) -> Array: # two free copper ports in one rack
	return [g.gear.refs(first(g, "compute"), "net")[1], g.gear.refs(first(g, "switch"), "net")[9]]

func test_automatic_takes_the_shortest_that_reaches() -> void:
	var g := working()
	var p := _pair(g)
	var plan := g.wiring.plan(p[0], p[1])
	ok(plan.ok and plan.length >= g.wiring.need(p[0], p[1]), "reaches")
	ok(plan.length <= 1.0, "and no longer than needed: %s" % plan.length)
	var cash: float = g.money.data.cash
	var id: String = g.gear.connect_ports(p[0], p[1]).cable
	near(cash - g.money.data.cash, plan.price, "costs what it said")
	same(g.wiring.sort_of(g.cable(id)), "cat6a", "the usual sort")
	same(g.cable(id).spec, {}, "stays on Automatic")

func test_choices_have_limits() -> void:
	var g := working()
	var p := _pair(g)
	ok(not g.gear.connect_ports(p[0], p[1], { sort = "dac" }).ok, "wrong plug")
	ok(not g.gear.connect_ports(p[0], p[1], { length = 4.0 }).ok, "not a length for sale")
	ok(not g.gear.connect_ports(p[0], p[1], { paint = "red" }).ok, "not a colour")
	ok(not g.gear.connect_ports(p[0], p[1], { length = 200.0 }).ok, "beyond its reach")
	var r := g.gear.connect_ports(p[0], p[1], { sort = "cat5e", length = 5.0, paint = "#2f62b5", plug_a = "#b4483a", label = "  To the switch, port ten " })
	ok(r.ok, r.why)
	var c := g.cable(r.cable)
	same(g.wiring.rating(c).speed, 1.0, "slower")
	same(c.label.length() <= 18, true, "a short label")
	ok(g.wiring.slack(c) > 3.0, "hangs loose")
	var hanging := g.wiring.slack_in(first(g, "compute").rack)
	g.gear.tidy(first(g, "compute").rack, true)
	ok(g.wiring.slack_in(first(g, "compute").rack) < hanging, "tied cables are out of the way")
	var carrier: String = g.gear.refs(first(g, "carrier"))[3]
	var up: String = g.gear.refs(first(g, "switch"), "net")[-1]
	ok(not g.gear.connect_ports(up, carrier, { sort = "dac" }).ok, "a direct cable does not fit the carrier")
	var cash: float = g.money.data.cash
	ok(g.wiring.change(c.id, { sort = "cat6a", length = 0.0 }).ok, "swapped")
	ok(g.money.data.cash < cash, "for money")
	cash = g.money.data.cash
	ok(g.wiring.change(c.id, {}).ok, "nothing changed")
	same(g.money.data.cash, cash, "costs nothing")

func test_a_short_cable_holds_a_rack_back() -> void:
	var g := working()
	g.room.get_room().w = 20.0
	var far := g.room.add_rack(Vector2(4.6, 2.1))
	var sw := g.gear.add("switch", { rack = far.id, slot = 0 })
	var a: String = g.gear.refs(first(g, "compute"), "net")[1]
	var b: String = g.gear.refs(sw, "net")[0]
	var id: String = g.gear.connect_ports(a, b, { length = 5.0 }).get("cable", "")
	ok(id, "between two racks")
	ok(not g.room.move_rack(far.id, Vector2(18.0, 2.1)).ok, "too far")
	near(far.x, 4.6, "stayed")
	g.wiring.change(id, { length = 0.0 })
	ok(g.room.move_rack(far.id, Vector2(18.0, 2.1)).ok, "Automatic grows along")

func test_presets_follow_their_use() -> void:
	var g := new_game()
	var orange: String = g.wiring.save_preset("Feed B", "power", { paint = "#dca83a", length = 0.5 }).preset
	ok(not g.wiring.save_preset("", "power", {}).ok, "needs a name")
	ok(not g.wiring.follow("network", orange).ok, "a power cord is no network cable")
	ok(g.wiring.follow("feed B", orange).ok, "follows")
	var d := first(g, "compute")
	g.gear.mount(d.id, g.racks()[0].id, 12)
	g.gear.cable_up(d.id)
	for c: Dictionary in g.gear.cables_of(d.id):
		same(c.paint, "#dca83a" if g.wiring.use_of(c.a, c.b) == "feed B" else "", g.wiring.use_of(c.a, c.b))
		ok(g.wiring.length_of(c) >= g.wiring.need(c.a, c.b), "a preset that is too short grows")
	g.wiring.follow("feed A", orange, true)
	ok(g.gear.cables_of(d.id).all(func(c: Dictionary) -> bool: return c.paint == "#dca83a"), "colours what hangs there")
	var h := Game.new()
	h.from_text(g.to_text())
	same(h.wiring.data.uses.size(), 2, "kept")
	ok(g.wiring.drop_preset(orange).ok, "dropped")
	same(g.wiring.data.uses.size(), 0, "and followed no more")
