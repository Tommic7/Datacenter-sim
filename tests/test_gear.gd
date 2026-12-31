extends Test

func test_a_machine_needs_rack_power_and_network() -> void:
	var g := new_game()
	var rack: String = g.racks()[0].id
	var sw := first(g, "switch")
	var d := first(g, "compute")
	same(g.network.needs(d), "Put it in a rack", "first")
	ok(g.gear.mount(d.id, rack).ok, "mounts")
	same(g.network.needs(d), "Needs a power cord", "then")
	ok(not g.power.switch_on(d.id, true).ok, "cannot start without a cord")
	ok(g.gear.connect_ports("%s:psu1" % d.id, g.gear.best_port("%s:psu1" % d.id)).ok, "cord fits")
	same(g.network.needs(d), "Ready to switch on", "then")
	ok(g.power.switch_on(d.id, true).ok, "starts")
	same(g.power.condition(d), "starting", "takes a moment")
	g.run_seconds(5.2)
	ok(g.power.running(d), "runs")
	ok(not g.network.online(d), "not online yet")
	g.gear.mount(sw.id, rack)
	ok(g.gear.cable_up(sw.id).ok, "cables the switch")
	ok(g.gear.cable_up(d.id).ok, "cables the rest")
	g.power.switch_on(sw.id, true)
	g.run_seconds(6)
	ok(g.network.online(d), "online")
	same(g.power.feeds_of(d).size(), 2, "on both feeds")
	same(g.network.needs(d), "", "nothing left to do")
	same(g.network.switches_of(d), [sw.id], "through the switch")

func test_wrong_cables_are_refused() -> void:
	var g := working()
	var d := first(g, "compute")
	ok(not g.gear.connect_ports("%s:mgmt" % d.id, g.gear.refs(d, "net")[1]).ok, "to itself")
	ok(not g.gear.connect_ports("%s:mgmt" % d.id, "%s:o9" % g.gear.strip(d.rack, "A").id).ok, "copper in a socket")
	ok(not g.gear.connect_ports("%s:psu1" % d.id, "%s:o9" % g.gear.strip(d.rack, "A").id).ok, "port in use")
	ok(not g.gear.connect_ports("nothing", "d1:x").ok, "not a port")

func test_slots() -> void:
	var g := working()
	var rack: String = g.racks()[0].id
	var s := g.gear.add("storage")
	ok(not g.gear.mount(s.id, rack, 2).ok, "taken")
	ok(not g.gear.mount(s.id, rack, 23).ok, "sticks out below")
	ok(g.gear.mount(s.id, rack, 22).ok, "just fits")
	ok(not g.gear.unmount(first(g, "carrier").id).ok, "the carrier panel stays")
	ok(not g.gear.unmount(first(g, "compute").id).ok, "cables first")
	ok(g.gear.unmount(s.id, Vector2(5, 6)).ok, "out again")

func test_buying_and_selling() -> void:
	var g := new_game()
	ok(g.gear.buy("compute").ok, "buys")
	same(g.money.data.cash, 20800.0, "paid")
	ok(g.gear.sell(first(g, "switch").id).ok, "sells")
	same(g.money.data.cash, 21525.0, "half back")
	g.money.data.cash = 10.0
	ok(not g.gear.buy("compute").ok, "too poor")
	ok(not g.gear.buy("strip").ok, "not for sale")
	g.set_rule("money", false)
	ok(g.gear.buy("compute").ok, "free when money is off")

func test_faults_have_names() -> void:
	var g := working()
	var d := first(g, "compute")
	var sw := first(g, "switch")
	var a: String = g.power.feeds()[0]
	ok(g.faults.start("feed", a), "starts")
	ok(not g.faults.start("feed", a), "only once")
	ok(g.power.running(d), "two cords survive")
	same(g.power.condition(sw), "dark", "one cord does not")
	ok(not g.network.online(d), "and the network goes with it")
	ok(g.faults.stop("feed", a), "stops")
	g.run_seconds(6)
	ok(g.network.online(d), "comes back by itself")

func test_breaker_opens() -> void:
	var g := working()
	g.room.get_room().amps = 0.5
	g.run_seconds(40)
	ok(g.power.data.tripped.size() > 0, "tripped")

func test_a_machine_can_have_its_own_ports() -> void:
	var g := working()
	var d := first(g, "compute")
	d.spec = { ports = Catalog.server_ports(1, 2, 4), gives = { compute = 32 } }
	g.touch("device")
	ok(g.gear.port("%s:eth4" % d.id), "a fourth network port")
	same(g.kind(d).gives.compute, 32, "a bigger chip")
	same(g.catalog.kind("compute").gives.compute, 8, "the shop's model is unchanged")
	var h := Game.new()
	h.from_text(g.to_text())
	ok(h.gear.port("%s:eth4" % d.id), "kept in the save")

func test_traffic_through_pairs_of_ports() -> void: # a firewall: in at one port, out at its partner
	var g := working()
	var d := first(g, "compute")
	var sw := first(g, "switch")
	var kind := g.catalog.design({ name = "Box", sort = "network", passes = "pairs", pairs = [["in1", "out1"], ["in2", "out2"]], checks = 3, ports = [
		{ id = "in1", type = "sfp", x = 60, y = 10, label = "in 1"}, { id = "out1", type = "sfp", x = 80, y = 10, label = "out 1"},
		{ id = "in2", type = "sfp", x = 120, y = 10, label = "in 2"}, { id = "out2", type = "sfp", x = 140, y = 10, label = "out 2"}] })
	ok(kind, "design accepted")
	same(g.catalog.kind(kind).checks, 3, "extra fields stay")
	var fw := g.gear.add(kind, { rack = sw.rack, slot = 10, on = true })
	var uplink: String = g.gear.refs(sw, "net").filter(func(ref: String) -> bool: return g.gear.port(ref).type == "sfp")[0]
	var line := ""
	for c: Dictionary in g.cables(): if c.type == "fibre": line = c.id
	g.gear.unplug(line)
	ok(not g.network.online(d), "cut off")
	ok(g.gear.connect_ports("%s:line1" % first(g, "carrier").id, "%s:in1" % fw.id).ok, "line in")
	ok(g.gear.connect_ports("%s:out2" % fw.id, uplink).ok, "wrong way out")
	ok(not g.network.online(d), "in 1 does not reach out 2")
	g.gear.unplug(g.gear.cable_at("%s:out2" % fw.id).id)
	g.gear.connect_ports("%s:out1" % fw.id, uplink)
	ok(g.network.online(d), "in 1 reaches out 1")

func test_going_online_is_told_once() -> void:
	var g := new_game()
	var log := []
	g.happened.connect(func(what: String, info: Dictionary) -> void: if what in ["online", "offline"]: log.append([what, info.get("first")]))
	for kind in ["switch", "compute"]:
		g.gear.mount(first(g, kind).id, g.racks()[0].id)
		g.gear.cable_up(first(g, kind).id)
		g.power.switch_on(first(g, kind).id, true)
	g.run_seconds(6)
	same(log.filter(func(l: Array) -> bool: return l == ["online", true]).size(), 3, "panel, switch and server")
	g.power.switch_on(first(g, "compute").id, false)
	g.power.switch_on(first(g, "compute").id, true)
	g.run_seconds(6)
	same(log.slice(3), [["offline", null], ["online", false]], "off and on again is not a first time")

func test_racks() -> void:
	var g := new_game()
	var at := g.room.free_spot()
	ok(at.x >= 0, "room for another")
	ok(g.room.buy_rack(at).ok, "buys")
	same(g.racks()[1].name, "Rack B", "name")
	same(g.racks()[1].paint, "", "paint")
	ok(not g.room.buy_rack(at).ok, "not on top of it")
	ok(not g.room.move_rack(g.racks()[1].id, Vector2(50, 0)).ok, "not through the wall")
	ok(not g.room.sell_rack(g.racks()[0].id).ok, "not while it is in use")
	ok(g.room.sell_rack(g.racks()[1].id).ok, "sells an empty one")
	g.gear.rename(g.racks()[0].id, "North")
	same(g.gear.strip(g.racks()[0].id, "A").name, "North strip A", "strips follow the name")
