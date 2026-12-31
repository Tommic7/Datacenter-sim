extends NetTest
## The network of a whole game: racks, cables, settings, a second line, Wi-Fi and practice faults.

func test_the_first_server_works_on_the_carriers_own_network() -> void:
	var b := base()
	ok(b[0].network.managed(), "the carrier's box routes")
	ok(b[0].network.online(b[1]) and b[0].network.online(b[2]), "online")
	ok(b[0].network.address(b[2].id).ip.begins_with("10.0.10."), "an address by itself")

func test_a_router_takes_the_switches_behind_it() -> void:
	var f := full()
	same(f.net.charge().id, f.r.id, "the router routes")
	ok(not f.net.managed(), "not the carrier")
	for d: String in ["a", "b", "sw", "poe", "r", "ap"]: ok(f.net.online(f[d]), "%s online: %s" % [d, f.net.needs(f[d])])
	ok(f.net.ping(f.a.id, f.b.id).ok, "and each other")
	same(f.net.link(f.a.id), { vlan = 10, switches = [f.sw.id] }, "in its network, on its switch")
	same(f.net.switches_of(f.a), [f.r.id, f.sw.id], "on the way to the outside")
	f.g.undo()

func test_an_access_point_needs_a_switch_that_gives_power() -> void:
	var f := full()
	var w: WirelessPart = f.g.part("wireless")
	w.move(f.ap.id, 9.5, 2.5)
	same(w.air().w1.ap, f.ap.id, "the laptop joins")
	ok(f.net.address("w1").ip.begins_with("10.0.30."), "in the Wi-Fi network")
	ok(f.net.ping("w1").ok, "online")
	near(f.net.given(f.poe), 15.4, "the switch pays for it")
	same(f.g.power.watts(f.ap), 0.0, "and it draws nothing itself")
	var b := base()
	var lone: Dictionary = b[0].gear.add("ap")
	b[0].part("wireless").hang(lone.id)
	ok(not b[0].gear.cable_up(lone.id).ok, "no switch with power")
	yes(b[0].gear.connect_ports(at(lone, "eth1"), at(b[1], "p20")))
	ok(not b[0].power.running(lone), "a plain switch gives none")
	ok(b[0].network.needs(lone).contains("no power"), b[0].network.needs(lone))

func test_wifi_fades() -> void:
	var f := full()
	var w: WirelessPart = f.g.part("wireless")
	w.tune(f.ap.id, { pw = 5.0 })
	w.move(f.ap.id, 9.5, 2.5)
	var near_by: float = w.air().w1.rssi
	w.move("w1", 9.7, 10)
	ok(not w.air().w1 or w.air().w1.rssi < near_by - 15, "with distance and walls")
	w.move("w1", 9.7, 2.3)
	w.tune(f.ap.id, { band = 2, ch = 6 })
	var clean: float = w.air().w1.snr
	w.ether.add({ id = "jam", x = 9.7, y = 2.4, mhz = 2437.0, width = 20.0, pw = 10.0 })
	w.refresh()
	ok(not w.air().w1 or w.air().w1.snr < clean - 10, "and with a jammer")

func test_every_place_has_a_storey() -> void:
	var g := new_game({ place = "closet" })
	var s: Dictionary = g.part("wireless").storey()
	for r: Array in s.rooms: ok(r[3] > 0.5 and r[4] > 0.5 and r[1] + r[3] <= s.w + 0.01 and r[2] + r[4] <= s.h + 0.01, "%s fits" % [r])
	for c: Dictionary in g.part("wireless").data.clients.values(): ok(c.x > 0 and c.x < s.w and c.y > 0 and c.y < s.h, c.name + " is inside")

func test_a_wrong_setting_breaks_one_machine() -> void:
	var f := full()
	var s: Dictionary = f.net.suggest(f.a.id)
	yes(f.net.set_host(f.a.id, { mode = "static" }.merged(s)))
	ok(f.net.online(f.a), "a fixed address works")
	yes(f.net.set_host(f.a.id, { mode = "static" }.merged(s).merged({ gw = "10.0.10.99" }, true)))
	same(why(f.g, f.a.id), "gwwrong", "why")
	ok(not f.net.online(f.a) and f.net.online(f.b), "only that one")
	same(f.net.needs(f.a), "Its gateway is wrong", "says so")
	ok(f.g.undo() and f.net.online(f.a), "undo")
	ok(not f.net.set_host(f.a.id, { mode = "static", ip = "10.0.10.255", prefix = 24, gw = "" }).ok, "refuses nonsense")
	yes(f.net.set_port(f.g.gear.far_end(at(f.a, "eth1")), 20))
	same(why(f.g, f.a.id), "vlan", "a port in the wrong network")
	ok(not f.net.set_net(20, { ip = "10.0.10.200" }).ok, "networks do not overlap")

func test_settings_and_files_are_saved() -> void:
	var f := full()
	yes(f.net.set_host(f.a.id, { mode = "static", ip = "10.0.10.40", prefix = 24, gw = "10.0.10.1" }))
	f.g.part("traffic").mail.put(f.a.id, "note", "hello".to_utf8_buffer())
	f.g.tick()
	var h := Game.new()
	same(h.from_text(f.g.to_text()), "", "opens")
	same(h.network.address(f.a.id).ip, "10.0.10.40", "address")
	same(h.part("traffic").mail.has(f.a.id)[0].bytes.get_string_from_utf8(), "hello", "file")
	var s: Dictionary = f.g.state.duplicate(true)
	s.parts.network.nets = [{ id = "x" }, 5, { id = 10, name = "A", ip = "10.0.10.255", prefix = 24, dhcp = true }]
	s.parts.network.host = { d1 = 5, d2 = { mode = "static" } }
	s.parts.network.port = { a = "b" }
	s.parts.traffic.files = { d1 = [5], d2 = 3 }
	s.parts.wireless.clients = { w1 = 4, w2 = { x = "a" } }
	same(h.from_text(JSON.stringify(JSON.from_native(s))), "", "odd values are left out")
	ok(h.network.online(h.device(f.a.id)), "and it still works")

func test_a_message_crosses_the_games_own_cables() -> void:
	var f := full()
	var mail: Traffic = f.g.part("traffic").mail
	mail.send(f.a.id, f.b.id, "Are you there?".to_utf8_buffer(), "hi")
	f.g.run_seconds(8)
	same(mail.has(f.b.id)[0].bytes.get_string_from_utf8(), "Are you there?", "arrives")

func test_a_second_cable_between_switches() -> void:
	var f := full()
	var c: String = yes(f.g.gear.connect_ports(at(f.sw, "p20"), at(f.poe, "p15"))).cable
	ok(f.net.online(f.a) and f.net.net().standby(c), "waits its turn")
	f.net.set_guard(false)
	same(why(f.g, f.a.id), "storm", "floods without protection")
	ok(not f.net.online(f.sw), "the switch too")
	ok(f.net.needs(f.sw).contains("ring of cables"), f.net.needs(f.sw))
	f.g.gear.unplug(c)
	ok(f.net.online(f.a), "pulling it cures it")

# ---------- a network for each customer ----------

func test_a_network_of_its_own_follows_the_machine() -> void:
	var f := full()
	var v: int = yes(f.net.add_net("  Bakery ")).id
	ok(v > 30, "a new number")
	same(f.net.network(v).name, "Bakery", "name")
	yes(f.net.set_lan(f.a.id, v))
	same(f.net.link(f.a.id).vlan, v, "its port follows")
	same(f.net.link(f.b.id).vlan, 10, "the other stays")
	ok(f.net.online(f.a) and f.net.address(f.a.id).ip.begins_with("10.0.%d." % v), "with a new address")
	var s2 := add(f.g, "switch")
	f.g.gear.unplug(f.g.gear.cable_at(at(f.a, "eth1")).id)
	yes(f.g.gear.connect_ports(at(f.a, "eth1"), at(s2, "p9")))
	same(f.net.link(f.a.id), { vlan = v, switches = [s2.id] }, "also on another switch")
	yes(f.net.drop_net(v))
	same(f.net.link(f.a.id).vlan, 10, "back when it is gone")
	ok(f.net.online(f.a), "and online")

func test_a_fixed_address_moves_along() -> void:
	var f := full()
	f.net.set_host(f.a.id, { mode = "static" }.merged(f.net.suggest(f.a.id)))
	var v: int = f.net.add_net("School").id
	f.net.set_port(f.g.gear.far_end(at(f.a, "eth1")), 20)
	yes(f.net.set_lan(f.a.id, v))
	ok(f.net.online(f.a), "online")
	same(f.net.address(f.a.id).from, "static", "still fixed")

func test_twenty_networks() -> void:
	var f := full()
	ok(not f.net.add_net("servers").ok, "no two with one name")
	while f.net.data.nets.size() < 20: yes(f.net.add_net())
	ok(f.net.add_net().why.contains("20 networks"), "and no more")
	yes(f.net.drop_net(50))
	same(f.net.add_net("Again").id, 50, "a free number is used again")
	ok(not f.net.rename_net(50, "Wi-Fi").ok, "names stay apart")
	yes(f.net.rename_net(50, "Clinic"))
	var b := base()
	ok(b[0].network.set_lan(b[2].id, 10).why.contains("router"), "none without a router")

func test_a_second_switch_takes_over() -> void:
	var f := full()
	same(f.g.part("patching").second(f.a.id).get("to", "").get_slice(":", 0), f.poe.id, "any other switch will do")
	var s2 := add(f.g, "switch")
	yes(f.g.part("patching").add_second(f.a.id))
	ok(not f.g.part("patching").add_second(f.a.id).ok, "two is enough")
	same(f.net.link(f.a.id).switches, [f.sw.id, s2.id], "on both")
	var ip: String = f.net.address(f.a.id).ip
	f.g.tick()
	for dead: Dictionary in [f.sw, s2]:
		f.g.power.switch_on(dead.id, false)
		f.g.run_seconds(1)
		ok(f.net.online(f.a), dead.name + " may die")
		same(f.net.address(f.a.id).ip, ip, "and nobody notices")
		same(f.net.link(f.a.id).switches.size(), 1, "one left")
		f.g.power.switch_on(dead.id, true)
		f.g.run_seconds(6)
	var b := base()
	same(b[0].part("patching").second(b[2].id), {}, "with one switch there is nowhere to go")

# ---------- lines ----------

func test_a_digger_and_a_second_line() -> void:
	var f := full()
	var one := first(f.g, "carrier")
	ok(f.g.faults.start("line", one.id), "cut")
	same(why(f.g, f.a.id), "linecut", "why")
	ok(not f.net.online(one) and f.net.needs(f.r).contains("cut"), f.net.needs(f.r))
	f.g.faults.stop("line", one.id)
	ok(f.net.online(f.a), "mended")
	var two := add(f.g, "line2")
	same(plug(f.g, two.id + ":line1"), f.r.id, "goes to the router")
	same(f.net.lines().filter(func(l: Dictionary) -> bool: return l.used)[0].id, one.id, "the first is used")
	f.g.faults.start("line", one.id)
	ok(f.net.online(f.a), "the second takes over")
	f.g.faults.start("line", two.id)
	ok(not f.net.online(f.a), "both cut")
	f.g.mark()
	f.g.undo()
	ok(f.g.faults.on("line", two.id) and not f.net.online(f.a), "undo does not mend a street")
	f.g.run_hours(25)
	ok(f.net.online(f.a) and not f.g.faults.on("line", two.id), "the carrier does, in a day")
	var b := base()
	b[0].faults.start("line", first(b[0], "carrier").id)
	same(why(b[0], b[2].id), "linecut", "the carrier's own box is cut off too")

func test_a_switch_never_takes_the_second_line() -> void:
	var b := base()
	var g: Game = b[0]
	var two := g.gear.add("line2")
	g.gear.mount(two.id, g.racks()[0].id)
	ok(g.network.needs(two).contains("router"), g.network.needs(two))
	for c: Dictionary in g.gear.cables_of(b[1].id).filter(func(x: Dictionary) -> bool: return x.type == "fibre"): g.gear.unplug(c.id)
	yes(g.gear.cable_up(b[1].id))
	same(plug(g, at(b[1], "up1")), first(g, "carrier").id, "the carrier's")
	var r := add(g, "router")
	same(g.network.linked(r).size(), 3, "a router takes both lines and the switch")
	ok(g.network.online(b[1]), "and it works")

# ---------- practice ----------

func test_every_practice_fault_breaks_something_and_can_be_mended() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 7
	var f := full()
	var fw: Dictionary = add(f.g, "firewall-1")
	ok(f.net.online(fw), "with a firewall in the line")
	f.g.part("wireless").move(f.ap.id, 9.5, 2.5)
	var seen := {}
	var p: PracticePart = f.g.part("practice")
	for i in 60:
		var r := p.start(chance)
		yes(r)
		seen[r.fault.tell] = true
		var hurt: Array = r.fault.hurt
		for id: String in hurt: ok(f.net.ping(id).why.text, "has a reason")
		yes(p.mend())
		for id: String in hurt: ok(f.net.ping(id).ok, r.fault.tell + " is mended")
	ok(seen.size() >= 9, "many sorts: %s" % [seen.keys()])

func test_fixing_a_practice_fault_yourself_counts() -> void:
	var chance := RandomNumberGenerator.new()
	var f := full()
	var log := []
	f.g.happened.connect(func(what: String, _i: Dictionary) -> void: log.append(what))
	for i in 300:
		var r: Dictionary = f.g.part("practice").start(chance)
		if r.fault.kind != "loop": f.g.part("practice").mend(); continue
		f.g.gear.unplug(f.g.gear.cable_at(r.fault.to.a).id)
		f.g.tick()
		ok("mended" in log, "noticed")
		return
	ok(false, "a loop never came up")

func test_the_access_point_tells_every_step_and_does_it() -> void:
	var b := base()
	var g: Game = b[0]
	var w: WirelessPart = g.part("wireless")
	var ap := g.gear.add("ap")
	w.hang(ap.id)
	var steps := []
	for i in 10:
		var n := w.next_step(ap.id)
		if not n.button: break
		steps.append(n.step)
		yes(w.do_step(ap.id), n.step)
		g.run_seconds(6)
	same(steps[0], "buy", "it starts with the switch that powers it")
	ok(steps.size() < 8, "it comes to an end: %s" % [steps])
	ok(g.network.online(ap), "and then it works: " + g.network.needs(ap))
	ok(not w.do_step(ap.id).ok, "nothing left to do")

func test_the_wrong_switch_is_seen_and_the_cable_moved() -> void:
	var b := base()
	var g: Game = b[0]
	var ap := g.gear.add("ap")
	g.part("wireless").hang(ap.id)
	yes(g.gear.connect_ports(g.network.ports(ap)[0], g.network.ports(b[1]).filter(func(r: String) -> bool: return g.gear.port(r).type == "rj45" and not g.gear.cable_at(r))[0]))
	add(g, "poe")
	same(g.part("wireless").next_step(ap.id).step, "move", "a plain switch gives no power")
	yes(g.part("wireless").do_step(ap.id))
	g.run_seconds(6)
	ok(g.network.online(ap), "it works on the other one")

func test_a_cable_from_box_to_box_picks_its_own_ports() -> void:
	var f := full()
	var hang: PatchingPart = f.g.part("patching")
	f.g.gear.unplug_all(f.ap.id)
	var no := hang.between(f.ap.id, f.a.id)
	ok(not no.ok and "PoE" in no.why, "an access point does not go on a server: %s" % no.why)
	same(no.get("ap", ""), f.ap.id, "and it says which one needs help")
	ok(not hang.between(f.ap.id, f.sw.id).ok, "nor on a switch without power")
	var good := yes(hang.between(f.poe.id, f.ap.id))
	yes(f.g.gear.connect_ports(good.from, good.to))
	ok(f.net.online(f.ap), "the ports it picks work")
	yes(hang.between(f.b.id, f.poe.id), "a server's second port")
	ok(not hang.between("nothing", f.a.id).ok, "a thing that is not there")
