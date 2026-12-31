extends NetTest
## Firewalls and hackers. The numbers follow the test cases in the design.

func walled(own := {}) -> Dictionary: ## a router, and a Basic firewall in its line
	var b := base(own)
	var g: Game = b[0]
	return { g = g, net = g.network, sw = b[1], a = b[2], r = add(g, "router"), fw = add(g, "firewall-1"), line = first(g, "carrier"), h = g.part("hackers") }
func open(f: Dictionary, attack := "breakin") -> Array: return f.net.exposure()[0].open.get(attack, [])
func pull(g: Game, ref: String) -> void: g.gear.unplug(g.gear.cable_at(ref).id)

func test_01_in_the_line() -> void:
	var f := walled()
	same(plug(f.g, f.fw.id + ":in1"), f.line.id, "the street goes in")
	same(plug(f.g, f.fw.id + ":out1"), f.r.id, "and on to the router")
	ok(f.net.online(f.a) and f.net.online(f.fw), "online")
	same(open(f), [], "nothing open")
	same(f.net.guarded(f.a.id), { all = true, stops = ["breakin"] }, "guarded")
	same(f.net.pair_state(f.fw, 0).light, "green", "light")
	same(f.net.needs(f.fw), "Works, but one feed failing would stop it" if f.g.power.inlets(f.fw).size() > 1 else "", "nothing left to do")

func test_02_half_a_pair() -> void:
	var f := walled()
	pull(f.g, f.fw.id + ":out1")
	ok(not f.net.online(f.a), "offline")
	ok(f.net.needs(f.fw).contains("OUT 1"), f.net.needs(f.fw))
	yes(f.g.gear.cable_up(f.fw.id))
	ok(f.net.online(f.a), "one press puts it back")
	pull(f.g, f.fw.id + ":in1")
	same(why(f.g, f.a.id), "fwhalf", "the other half")
	ok(f.net.needs(f.fw).contains("IN 1"), f.net.needs(f.fw))
	f.g.gear.cable_up(f.r.id)
	f.g.gear.cable_up(f.sw.id)
	ok(not f.net.online(f.a) and open(f) == [], "cabling up something else never goes around it")

func test_03_backwards() -> void:
	var f := walled()
	yes(f.net.swap_pair(f.fw.id, 0))
	same(why(f.g, f.a.id), "fwbackwards", "lets nothing through")
	same(open(f), [], "so nothing is open")
	same(f.net.pair_state(f.fw, 0).light, "amber", "light")
	ok(f.net.needs(f.fw).contains("Swap"), f.net.needs(f.fw))
	yes(f.net.swap_pair(f.fw.id, 0))
	ok(f.net.online(f.a), "one press repairs it")

func test_04_dead() -> void:
	var f := walled()
	f.g.power.switch_on(f.fw.id, false)
	same(why(f.g, f.a.id), "fwoff", "offline")
	same(open(f), [], "never open")
	f.g.power.switch_on(f.fw.id, true)
	f.g.run_seconds(6)
	f.fw.broken = true
	f.g.touch("broken")
	ok(not f.net.online(f.a) and open(f) == [], "broken is the same")
	same(f.net.pair_state(f.fw, 0).light, "red", "light")

func test_05_a_cable_around_it() -> void:
	var f := walled()
	var c: String = yes(f.g.gear.connect_ports(f.line.id + ":line3", f.r.id + ":wan2")).cable
	ok(f.net.online(f.a), "online")
	same(open(f), [f.a.id], "and open")
	same(f.net.exposure()[0].gap.breakin.cable, c, "names that cable")
	ok(f.net.exposure()[0].gap.breakin.text.contains("around"), f.net.exposure()[0].gap.breakin.text)
	f.g.power.switch_on(f.fw.id, false)
	ok(f.net.online(f.a), "a way out when the box is dead")

func test_06_pairs_never_mix() -> void:
	var f := walled()
	var two: Dictionary = add(f.g, "firewall-2")
	for ref in [f.fw.id + ":in1", f.fw.id + ":out1", two.id + ":in1", two.id + ":out1"]: if f.g.gear.cable_at(ref): pull(f.g, ref)
	yes(f.g.gear.connect_ports(f.line.id + ":line1", two.id + ":in1"))
	yes(f.g.gear.connect_ports(two.id + ":out2", f.r.id + ":wan"))
	ok(not f.net.online(f.a), "in 1 never comes out at 2")

func test_07_two_lines() -> void:
	var f := walled()
	add(f.g, "line2")
	var e: Array = f.net.exposure()
	same(e.size(), 2, "judged apart")
	ok("breakin" in e[0].stops and "breakin" not in e[1].stops, "the new one starts open")
	ok(not f.net.guarded(f.a.id).all, "so the machine is not safe")
	ok(f.net.online(f.fw) and f.net.pair_state(f.fw, 0).light == "green", "the first box does not mind")
	add(f.g, "firewall-1")
	ok(f.net.guarded(f.a.id).all, "until that has a box too")
	ok(f.net.online(f.a), "and it works")

func test_08_further_in() -> void:
	var b := base()
	var g: Game = b[0]
	var s2 := add(g, "switch")
	var c := add(g, "compute")
	pull(g, at(c, "eth1"))
	yes(g.gear.connect_ports(at(c, "eth1"), at(s2, "p1")))
	for r: String in g.network.ports(s2): if g.gear.port(r).type == "sfp" and g.gear.far_end(r): pull(g, r)
	var fw := g.gear.add("firewall-1", { rack = g.racks()[0].id, slot = 15 })
	yes(g.gear.connect_ports(at(b[1], "up3"), fw.id + ":in1"))
	yes(g.gear.connect_ports(fw.id + ":out1", at(s2, "up3")))
	g.gear.cable_up(fw.id)
	g.power.switch_on(fw.id, true)
	g.run_seconds(6)
	ok(g.network.online(c) and g.network.online(b[2]), "both online")
	ok(g.network.guarded(c.id).all and not g.network.guarded(b[2].id).all, "only what is behind it is safe")

func test_09_each_box_knows_what_it_knows() -> void:
	var f := walled()
	ok("flood" not in f.net.exposure()[0].stops, "Basic does not stop floods")
	ok(f.net.exposure()[0].gap.flood.text.contains("doesn’t know floods"), f.net.exposure()[0].gap.flood.text)
	for ref in [f.fw.id + ":in1", f.fw.id + ":out1"]: pull(f.g, ref)
	var c: Array = f.g.cables().filter(func(x: Dictionary) -> bool: return f.line.id in [x.a.get_slice(":", 0), x.b.get_slice(":", 0)])
	same(c.size(), 0, "line free")
	var best := add(f.g, "firewall-3")
	if not f.net.online(f.a):
		for ref in [best.id + ":in1", best.id + ":out1"]: if f.g.gear.far_end(ref) == "": f.g.gear.cable_up(best.id)
	ok(f.net.online(f.a), "online: " + f.net.needs(best))
	same(f.net.guarded(f.a.id).stops, ["breakin", "flood", "clever"], "Best stops all")

func test_10_first_a_warning_then_harm() -> void:
	var f := walled({ money = true, start_cash = 90000.0 })
	pull(f.g, f.fw.id + ":in1")
	pull(f.g, f.fw.id + ":out1")
	yes(f.g.gear.connect_ports(f.line.id + ":line1", f.r.id + ":wan"))
	f.g.gear.remove(f.fw.id)
	var log := []
	f.g.happened.connect(func(what: String, i: Dictionary) -> void: if what.begins_with("hackers"): log.append([what, i]))
	same(f.h.stir(), "", "nobody comes before the game has got that far")
	same(f.h.stir(["breakin"]), "warn", "first a warning")
	same(f.g.power.busy(f.a), f.g.rules.busy, "no harm")
	ok(log[0][1].fix.contains("basic firewall"), "names the box: " + log[0][1].fix)
	f.g.run_hours(500)
	ok(not f.h.trouble(), "time alone does nothing")
	same(f.h.stir(), "in", "then they get in")
	ok(f.h.borrowed(f.a.id) and f.g.power.busy(f.a) == 1.0, "it works for somebody else")
	same(f.h.stir(), "", "one trouble at a time")
	f.g.mark()
	f.g.undo()
	ok(f.h.borrowed(f.a.id) and f.g.faults.on("hack:borrow", f.a.id), "undo does not throw them out")
	yes(f.h.clean(f.a.id))
	ok(not f.h.trouble() and not f.g.power.running(f.a), "start clean")
	f.g.run_seconds(6)
	ok(f.net.online(f.a) and not f.g.faults.on("hack:borrow", f.a.id), "and it is back")
	same(log[-1][0], "hackers_gone", "told")

func test_10b_never_before_you_can_afford_it() -> void:
	var b := base({ money = true })
	var h: HackersPart = b[0].part("hackers")
	b[0].money.data.cash = 100.0
	same(h.stir(["breakin"]), "warn", "warned")
	b[0].run_seconds(1)
	same(h.stir(), "", "too poor to do anything about it")
	b[0].money.data.cash = 5000.0
	b[0].run_seconds(1)
	b[0].money.data.cash = 100.0
	same(h.stir(), "in", "had the money, spent it on something else")

func test_11_a_checked_line_never_lets_anybody_in() -> void:
	var f := walled()
	for i in 10000: if f.h.stir(["breakin"]): ok(false, "got in"); return
	ok(not f.h.trouble(), "after ten thousand tries")

func test_12_off_and_only_warnings() -> void:
	for mode in ["off", "warn"]:
		var b := base({ hackers = mode })
		for i in 50: ok(b[0].part("hackers").stir(["breakin", "flood", "clever"]) in (["", "warn"] if mode == "warn" else [""]), mode)
		ok(not b[0].part("hackers").trouble(), "no harm")

func test_13_no_faster_than_it_checks() -> void:
	var f := walled()
	var slow := INF
	for p: Dictionary in f.net.ping(f.a.id).path: if p.node == f.fw.id or p.node == f.line.id: slow = minf(slow, f.net.net().hop(p.link).mbps)
	same(slow, 1000.0, "1 Gb/s through a Basic box")

func test_14_without_a_router() -> void:
	var b := base()
	var g: Game = b[0]
	var fw := add(g, "firewall-1")
	ok(g.network.managed() and g.network.online(b[2]), "works on the carrier's network")
	same(plug(g, fw.id + ":out1"), b[1].id, "in front of the switch")
	ok(g.network.guarded(b[2].id).all, "and guards it")
	var r := add(g, "router")
	ok(g.network.online(b[2]) and g.network.charge().id == r.id, "a router can come later")
	same(plug(g, fw.id + ":out1"), r.id, "it goes behind the firewall")
	ok(g.network.guarded(b[2].id).all, "and nothing opens up")

func test_15_losing_a_feed() -> void:
	var f := walled()
	f.g.faults.start("feed", f.g.power.feeds_of(f.fw)[0])
	ok(not f.g.power.running(f.fw), "Basic has one cord")
	var g: Game = base()[0]
	var two := add(g, "firewall-2")
	g.faults.start("feed", g.power.feeds()[0])
	ok(g.power.running(two), "Better has two")

func test_16_wear_comes_from_heat() -> void:
	var g: Game = base()[0]
	var one := add(g, "firewall-1")
	var p: FirewallPart = g.part("firewall")
	g.run_hours(2000)
	same(p.wear(one.id), 0.0, "cool air: none")
	g.set_rule("heat", false) # exactly the temperature we ask for
	g.room.get_room().target = 37.0
	g.run_hours(500)
	near(p.wear(one.id), 0.5, "halfway", 0.02)
	g.run_hours(520)
	ok(one.broken or g.device(one.id).broken, "worn out")
	yes(p.service(one.id))
	ok(not g.device(one.id).broken and p.wear(one.id) == 0.0, "as good as new")
	var best := g.gear.add("firewall-3", { rack = g.racks()[0].id, slot = 14 })
	g.gear.cable_up(best.id)
	g.power.switch_on(best.id, true)
	g.run_seconds(6)
	p.data.wear[best.id] = 0.9999
	g.run_hours(2)
	ok(p.on_last_half(best.id) and g.power.running(g.device(best.id)), "Best goes on with one half")

func test_17_saving_in_the_middle() -> void:
	var b := base()
	var h: HackersPart = b[0].part("hackers")
	h.stir(["breakin"])
	same(h.stir(), "in", "in")
	var g := Game.new()
	same(g.from_text(b[0].to_text()), "", "opens")
	ok(g.part("hackers").borrowed(b[2].id), "still there")
	yes(g.part("hackers").clean(b[2].id))
	ok(not g.part("hackers").trouble(), "and can be cleaned")

func test_floods() -> void:
	var f := walled()
	f.h.stir(["flood"])
	same(f.h.stir(), "in", "a flood")
	ok(f.net.ping(f.a.id).ms > 100 and f.net.online(f.a), "slow, not offline")
	var two := add(f.g, "line2")
	same(f.net.net().wan().node, two.id, "the other line takes over")
	yes(f.h.restart_line(f.line.id))
	same(f.net.net().wan().node, f.line.id, "and back after a restart")

func test_the_friendly_tester() -> void:
	var f := walled()
	ok(f.h.test().ok, "the door is shut")
	pull(f.g, f.fw.id + ":in1")
	pull(f.g, f.fw.id + ":out1")
	yes(f.g.gear.connect_ports(f.line.id + ":line1", f.r.id + ":wan"))
	var t: Dictionary = f.h.test()
	ok(not t.ok and t.lines[0].text.contains("1 of your machines"), t.lines[0].text)

func test_a_rule_can_throw_them_out() -> void:
	var b := base()
	var g: Game = b[0]
	ok(g.part("auto").senses.has("hacked") and g.part("auto").deeds.has("clean"), "a rule can watch and act")
	g.part("hackers").stir(["breakin"])
	g.part("hackers").stir()
	ok(g.part("auto").senses.hacked.bad.call("", 0.0, {}), "sees it")
	ok(g.part("auto").deeds.clean.run.call({}, {}) != "", "does it")
	ok(not g.part("hackers").trouble(), "gone")
