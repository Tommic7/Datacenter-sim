extends Test

func _r(more := {}) -> Dictionary: return CordsPart.blank().merged({ name = "River" }.merged(more, true), true)
func _pair(g: Game) -> Array: return [g.gear.refs(first(g, "compute"), "net")[1], g.gear.refs(first(g, "switch"), "net")[9]]

func test_real_rules() -> void:
	var plain := CordsPart.report(_r())
	near(plain.copper, 10.0, "four twisted pairs are an ordinary fast cable")
	near(CordsPart.report(_r({ shields = 1 })).copper, 20.0, "a shield doubles it")
	ok(CordsPart.report(_r({ filling = "foam" })).copper > 13, "foam helps")
	ok(CordsPart.report(_r({ twist = 0.0 })).copper < 3, "loose pairs are slow")
	near(CordsPart.report(_r({ flat = true })).copper, CordsPart.report(_r({ twist = 0.0 })).copper, "flat cannot be twisted")
	ok(CordsPart.report(_r({ wire = 1.0 })).reach > 150, "thick wires reach further")
	ok(CordsPart.report(_r({ wire = 1.0 })).metre > plain.metre * 2, "and cost more")
	ok(CordsPart.report(_r({ wires = 0 })).why, "an empty cable does nothing")
	ok(CordsPart.report(_r({ wires = 0, fibres = 2 })).tear < 1, "bare glass tears")
	ok(CordsPart.report(_r({ wires = 0, fibres = 2, strength = true })).tear > 1, "threads hold it")
	near(CordsPart.report(_r({ wires = 0, cores = 3, core = 1.15 })).amps, 10.0, "an ordinary cord", 0.6)
	for s: String in CordsPart.KNOWN:
		var r := CordsPart.known(s)
		same(CordsPart.report(r).why, "", s + " works")
		ok(CordsPart.takes(r, WiringPart.SORTS[s].type if s != "dac" else "copper"), s + " carries what it should")
	for f: String in CordsPart.FEATURES: ok(CordsPart.report(_r({ features = [f] })).start > plain.start, f + " costs something")

func test_making_and_using_one() -> void:
	var g := working()
	ok(not g.cords.make(_r({ name = "" })).ok, "needs a name")
	var made := g.cords.make(_r({ paint = "#b4483a", stripe = "#f4f6f8", features = ["bends"] }))
	ok(made.ok, made.why)
	ok(not g.cords.make(_r({ name = "river" })).ok, "a name is used once")
	var p := _pair(g)
	ok(made.sort in g.wiring.sorts_for(p[0], p[1]), "fits copper ports")
	var j := g.gear.connect_ports(p[0], p[1], { sort = made.sort })
	ok(j.ok, j.why)
	var c := g.cable(j.cable)
	same(c.paint, "#b4483a", "in its own colour")
	ok(c.tidy, "lies tidy by itself")
	near(g.wiring.rating(c).speed, 10.0, "at the speed of the ports")
	near(g.wiring.rating(c).reach, 100.0, "as far as copper goes")
	var h := Game.new()
	WiringPart.SORTS.erase(made.sort)
	same(h.from_text(g.to_text()), "", "opens")
	near(h.wiring.rating(h.cable(j.cable)).speed, 10.0, "known again after opening the save")
	ok(g.cords.drop(made.sort).ok, "no longer made")
	same(g.wiring.sort_of(c), made.sort, "the one that hangs there stays")
	ok(made.sort not in g.wiring.sorts_for(p[0], p[1]), "no new ones")
	var code := CordsPart.to_code(_r({ wires = 12, features = ["light"], paint = "#b4483a" }))
	same(CordsPart.from_code(code), CordsPart.clean(_r({ wires = 12, features = ["light"], paint = "#b4483a" })), "shared as a code")
	same(CordsPart.from_code("CABLE-zzz"), {}, "nonsense is no cable")

func test_slow_cable() -> void:
	var g := working()
	var s: String = g.cords.make(_r({ wires = 4, twist = 0.2 })).sort
	var p := _pair(g)
	var c := g.cable(g.gear.connect_ports(p[0], p[1], { sort = s }).cable)
	near(g.wiring.rating(c).speed, 0.1, "two pairs only do the slow speed")

func test_thin_cord_burns() -> void:
	var g := working()
	var d := first(g, "compute")
	var ids := g.gear.cables_of(d.id).filter(func(c: Dictionary) -> bool: return c.type == "power").map(func(c: Dictionary) -> String: return c.id)
	var thin: String = g.cords.make(_r({ name = "Hair", wires = 0, cores = 2, core = 0.3 })).sort
	var tough: String = g.cords.make(_r({ name = "Asbestos", wires = 0, cores = 2, core = 0.3, features = ["fireproof"] })).sort
	ok(g.cords.swap_all(ids, tough).ok, "swapped")
	ok(g.cords.amps_in(g.cable(ids[0])) > 0, "current flows")
	for other: String in ids.slice(1): g.gear.unplug(other)
	g.run_seconds(1)
	ok(g.cords.alerts(), "a warning")
	g.run_seconds(60)
	ok(g.cable(ids[0]), "fireproof holds")
	g.cords.swap_all([ids[0]], thin)
	g.run_seconds(60)
	ok(not g.cable(ids[0]), "the other burns through")

func test_many_and_by_hand() -> void:
	var g := working()
	var s: String = g.cords.make(_r()).sort
	var all := g.cables().filter(func(c: Dictionary) -> bool: return c.type == "copper").map(func(c: Dictionary) -> String: return c.id)
	var cash: float = g.money.data.cash
	var look := g.cords.swap_all(all, s, false)
	same(g.money.data.cash, cash, "asking is free")
	var r := g.cords.swap_all(all, s)
	ok(r.ok and r.count == all.size() and r.count == look.count, "every one: %s" % [r])
	ok(g.cords.bundle(all[0]).size() >= 1, "a bundle")
	var h := g.cords.by_hand(all[0], s, { wires = ["01245367", "01245367"] }, all)
	ok(h.ok and h.count == all.size(), "all by hand")
	ok(h.price < r.price, "for less")
	same(g.wiring.wire_speed(g.cable(all[0])), INF, "right order")
	g.cords.by_hand(all[0], s, { wires = ["01245367", "10245367"] })
	same(g.wiring.wire_speed(g.cable(all[0])), 0.0, "wrong order")
	ok(g.undo(), "one step back")
	same(g.wiring.wire_speed(g.cable(all[0])), INF, "as before")

func test_water() -> void:
	var g := working()
	g.set_mode("sandbox")
	var s: String = g.cords.make(_r({ name = "Duck", filling = "gel" })).sort
	var p := _pair(g)
	var c := g.cable(g.gear.connect_ports(p[0], p[1], { length = 5.0 }).cable)
	var k := g.rack(first(g, "compute").rack)
	g.part("wild").pour(g.room.box(k).get_center(), 40.0, k.room)
	for q: Dictionary in g.part("wild").data.puddles.values(): q.r = 2.0
	g.touch("wild")
	ok(g.network.dark(c), "a loose one gets wet")
	ok(g.wiring.change(c.id, { sort = s, length = 5.0 }).ok, "another")
	same(g.network.dark(c), "", "gel keeps it dry")
