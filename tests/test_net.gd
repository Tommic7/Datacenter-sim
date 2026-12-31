extends Test
## The network rules on a small network made by hand. The same cases as the first version of the game had.

func nets() -> Array:
	return [{ id = 10, name = "Servers", ip = "10.0.10.1", prefix = 24, dhcp = false }, { id = 20, name = "Management", ip = "10.0.20.1", prefix = 24, dhcp = true }, { id = 30, name = "Wi-Fi", ip = "10.0.30.1", prefix = 24, dhcp = true }]
func fixed(ip: String, prefix := 24, gw := "10.0.10.1") -> Dictionary: return { mode = "static", ip = ip, prefix = prefix, gw = gw }
func n(id: String, kind: String, vlan := 0) -> Dictionary: return { id = id, kind = kind, vlan = vlan, name = id, up = true }
func world() -> Dictionary:
	var links := [["c1", "l1:q1", "rt:q1"], ["c2", "m1:r48", "rt:g1"], ["c3", "rt:q4", "pp:l1"], ["c4", "s1:n1", "l1:s1"], ["c5", "s2:n1", "l1:s2"], ["c6", "s1:bmc", "m1:r1"], ["c7", "W1:eth", "m1:r2"]]
	return {
		nodes = [n("rt", "router", 20), n("l1", "switch", 10), n("m1", "switch", 20), n("pp", "patch"), n("s1", "host"), n("s2", "host"), n("W1", "ap"), n("ph", "client")],
		links = links.map(func(l: Array) -> Dictionary: return { id = l[0], a = l[1], b = l[2] }),
		ifaces = [{ id = "s1", node = "s1", name = "s1", ports = ["s1:n1"] }, { id = "s2", node = "s2", name = "s2", ports = ["s2:n1"] }, { id = "s1/bmc", node = "s1", name = "s1 BMC", ports = ["s1:bmc"], dhcp = true }, { id = "ph", node = "ph", name = "phone", air = { ap = "W1", snr = 30.0, rate = 200.0 }, dhcp = true }],
		nets = nets(), port = {}, host = { s1 = fixed("10.0.10.21"), s2 = fixed("10.0.10.22") },
	}
func code(w: Dictionary, a := "s1", b := "s2") -> String:
	var r := Net.new(w).ping(a, b)
	return "ok" if r.ok else r.why.code
func link(w: Dictionary, id: String) -> Dictionary: return w.links.filter(func(l: Dictionary) -> bool: return l.id == id)[0]
func node(w: Dictionary, id: String) -> Dictionary: return w.nodes.filter(func(x: Dictionary) -> bool: return x.id == id)[0]
func without(w: Dictionary, id: String) -> Dictionary:
	w.links = w.links.filter(func(l: Dictionary) -> bool: return l.id != id)
	return w

func cases() -> Array: # name, what ping says, what is changed, from, to
	return [
		["same network", "ok", func(_w: Dictionary) -> void: pass, "s1", "s2"],
		["across networks", "ok", func(_w: Dictionary) -> void: pass, "s1", "ph"],
		["phone to server", "ok", func(_w: Dictionary) -> void: pass, "ph", "s1"],
		["internet", "ok", func(_w: Dictionary) -> void: pass, "ph", "internet"],
		["router", "ok", func(_w: Dictionary) -> void: pass, "s1", "router"],
		["remote management", "ok", func(_w: Dictionary) -> void: pass, "ph", "s1/bmc"],
		["no address", "noaddr", func(w: Dictionary) -> void: w.host.erase("s1"), "s1", "s2"],
		["target has no address", "noaddr", func(w: Dictionary) -> void: w.host.erase("s2"), "s1", "s2"],
		["duplicate", "dup", func(w: Dictionary) -> void: w.host.s2 = fixed("10.0.10.21"), "s1", "router"],
		["duplicate of the gateway", "dup", func(w: Dictionary) -> void: w.host.s2 = fixed("10.0.10.1"), "s1", "internet"],
		["no gateway", "nogw", func(w: Dictionary) -> void: w.host.s1 = fixed("10.0.10.21", 24, ""), "s1", "internet"],
		["gateway outside", "gwoutside", func(w: Dictionary) -> void: w.host.s1 = fixed("10.0.10.21", 24, "10.0.20.1"), "s1", "internet"],
		["gateway wrong", "gwwrong", func(w: Dictionary) -> void: w.host.s1 = fixed("10.0.10.21", 24, "10.0.10.9"), "s1", "internet"],
		["mask too wide", "mask", func(w: Dictionary) -> void: w.host.s1 = fixed("10.0.10.21", 16), "s1", "ph"],
		["mask too narrow", "gwoutside", func(w: Dictionary) -> void: w.host.s1 = fixed("10.0.10.21", 30), "s1", "internet"],
		["broadcast address", "badip", func(w: Dictionary) -> void: w.host.s1 = fixed("10.0.10.255"), "s1", "s2"],
		["wrong vlan", "vlan", func(w: Dictionary) -> void: w.port["l1:s2"] = 20, "s1", "s2"],
		["wrong vlan from afar", "vlan", func(w: Dictionary) -> void: w.port["l1:s2"] = 20, "ph", "s2"],
		["host on trunk", "trunk", func(w: Dictionary) -> void: w.port["l1:s1"] = Net.TRUNK, "s1", "s2"],
		["uplink on one vlan", "uplink", func(w: Dictionary) -> void: w.port["m1:r48"] = 20, "ph", "s1"],
		["unknown subnet", "nonet", func(w: Dictionary) -> void: w.host.s2 = fixed("192.168.5.5", 24, "192.168.5.1"), "s1", "s2"],
		["unplugged", "unplugged", func(w: Dictionary) -> void: link(w, "c4").out = true, "s1", "s2"],
		["no cable", "nocable", func(w: Dictionary) -> void: without(w, "c5"), "s1", "s2"],
		["server off", "off", func(w: Dictionary) -> void: node(w, "s2").up = false, "s1", "s2"],
		["switch off", "swoff", func(w: Dictionary) -> void: node(w, "l1").up = false, "s1", "s2"],
		["router off", "off", func(w: Dictionary) -> void: node(w, "rt").up = false, "s1", "internet"],
		["no router", "norouter", func(w: Dictionary) -> void:
			w.nodes.pop_front()
			for c in ["c1", "c2", "c3"]: without(w, c), "s1", "internet"],
		["switch not joined to router", "path", func(w: Dictionary) -> void: without(w, "c1"), "s1", "internet"],
		["no way out", "nowan", func(w: Dictionary) -> void: without(w, "c3"), "s1", "internet"],
		["dark line", "nolight", func(w: Dictionary) -> void: link(w, "c3").dark = "No light.", "s1", "internet"],
		["cut line", "linecut", func(w: Dictionary) -> void: node(w, "pp").cut = true, "s1", "internet"],
		["automatic addresses off", "nolease", func(w: Dictionary) -> void: w.nets[2].dhcp = false, "ph", "s1"],
		["no signal", "nosignal", func(w: Dictionary) -> void: w.ifaces[3].air = {}, "ph", "s1"],
		["access point unplugged", "apwire", func(w: Dictionary) -> void: without(w, "c7"), "ph", "s1"],
		["same network survives a dead router", "ok", func(w: Dictionary) -> void: node(w, "rt").up = false, "s1", "s2"],
	]

func test_every_mistake_has_its_own_reason() -> void:
	for c: Array in cases():
		var w := world()
		c[2].call(w)
		same(code(w, c[3], c[4]), c[1], c[0])

func test_every_journey_has_words() -> void:
	for c: Array in cases():
		var w := world()
		c[2].call(w)
		var net := Net.new(w)
		var r := net.ping(c[3], c[4])
		var t := net.tell(c[3], c[4], r)
		ok(t.size() > 0, c[0] + " has lines")
		for s: Dictionary in t: ok(s.text and not s.text.contains("null") and not s.text.contains("%"), "%s: %s" % [c[0], s.text])
		if not r.ok: same(t[-1].why.code, c[1], c[0] + " ends with the reason")
		elif c[4] == "internet":
			var back := []
			for i in range(r.path.size() - 1, -1, -1): back.append({ node = r.path[i].node, link = "" if i == r.path.size() - 1 else r.path[i + 1].link })
			ok(net.tell("internet", c[3], { ok = true, path = back }).size() == back.size(), "and back")

func test_a_broken_reply_is_blamed_on_the_far_end() -> void:
	var w := world()
	w.host.s1 = fixed("10.0.10.21", 24, "")
	var r := Net.new(w).ping("ph", "s1")
	ok(not r.ok and r.reply, "only the answer is lost")
	same(r.why.code, "nogw", "why")

func test_a_wrong_gateway_shows_in_the_journey() -> void:
	var w := world()
	w.host.s1 = fixed("10.0.10.21", 24, "10.0.10.9")
	var net := Net.new(w)
	var t := net.tell("s1", "internet", net.ping("s1", "internet"))
	ok(t[0].text.contains("gateway, 10.0.10.9"), "names it: " + t[0].text)
	same(t[1].node, "l1", "asks at the switch")
	ok(t[1].text.contains("who has 10.0.10.9"), "asks for it: " + t[1].text)
	same(t[1].why.code, "gwwrong", "and says why")

func test_paths() -> void:
	var net := Net.new(world())
	var names := func(r: Dictionary) -> Array: return r.path.map(func(p: Dictionary) -> String: return p.node)
	same(names.call(net.ping("ph", "s1")), ["ph", "W1", "m1", "rt", "l1", "s1"], "to a server")
	same(names.call(net.ping("s1", "internet")), ["s1", "l1", "rt", "pp", "internet"], "out")

func test_a_second_link_is_used_when_the_first_fails() -> void:
	var w := world()
	w.nodes.append({ id = "l2", kind = "switch", vlan = 10, name = "l2", up = true })
	w.links.append_array([{ id = "x1", a = "l1:q2", b = "l2:q1" }, { id = "x2", a = "l2:q2", b = "rt:q2" }])
	same(code(w, "s1", "ph"), "ok", "with both")
	link(w, "c1").out = true
	same(code(w, "s1", "ph"), "ok", "with one")

func test_a_dirty_fibre_loses_some() -> void:
	var w := world()
	link(w, "c3").bad = true
	var r := Net.new(w).ping("s1", "internet")
	ok(r.ok and r.loss > 0.1, "connects, but loses packets")

func test_addresses() -> void:
	var net := Net.new(world())
	same(net.addr["s1/bmc"].ip, "10.0.20.100", "handed out")
	same(net.addr.ph.ip, "10.0.30.100", "in its own network")
	same(Net.fmt(Net.net_of(Net.parse("10.0.10.77"), 26)), "10.0.10.64", "start of a network")
	for bad in ["10.0.300.1", "10.0.1", "", "a.b.c.d", "10.0.-1.2", "1.2.3.4.5"]: same(Net.parse(bad), -1, "not an address: " + bad)
	same(Net.cidr("10.0.10.1/24"), { ip = "10.0.10.1", prefix = 24 }, "with a size")
	same(Net.cidr("10.0.10.1"), {}, "without")
	ok(Net.bad_host("10.0.10.0", 24), "the network's own name")
	same(Net.bad_host("10.0.10.5", 24), "", "fine")

# ---------- rings ----------

func ring(guard: bool) -> Dictionary:
	var w := world()
	w.links.append({ id = "x", a = "l1:q2", b = "m1:r47" })
	w.guard = guard
	return w

func test_loop_protection() -> void:
	var net := Net.new(ring(true))
	ok(net.standby("x"), "holds one cable back")
	ok(not net.standby("c1"), "and not another")
	ok(not net.storm.on and net.ping("s1", "ph").ok, "works")
	net = Net.new(without(ring(true), "c2"))
	ok(not net.standby("x"), "steps in when another fails")
	ok(net.ping("s1", "ph").path.any(func(p: Dictionary) -> bool: return p.link == "x"), "and carries traffic")

func test_a_ring_without_protection_floods() -> void:
	var net := Net.new(ring(false))
	ok(net.storm.on, "storm")
	for p in [["s1", "s2"], ["s1", "ph"], ["ph", "internet"], ["s1", "router"]]: same(net.ping(p[0], p[1]).why.get("code"), "storm", "%s to %s" % p)
	for id in ["x", "c1", "c2"]:
		net = Net.new(without(ring(false), id))
		ok(not net.storm.on and net.ping("s1", "ph").ok, "pulling %s cures it" % id)
	var w := world()
	w.guard = false
	ok(not Net.new(w).storm.on, "no ring, no storm")
	w = without(ring(false), "c1")
	w.port = { "l1:q2": 20, "m1:r47": 20 }
	ok(not Net.new(w).storm.on, "a ring needs one network all the way round")
	w = world()
	w.links.append({ id = "x", a = "l1:q2", b = "rt:q2" })
	ok(Net.new(w).standby("x"), "two cables between two boxes are a ring too")
	w.guard = false
	ok(Net.new(w).storm.on, "and flood")

# ---------- firewalls ----------

func walled() -> Dictionary: # the line goes through a firewall
	var w := without(world(), "c3")
	w.nodes.append({ id = "fw", kind = "firewall", name = "Firewall", up = true, pairs = [["fw:in1", "fw:out1"], ["fw:in2", "fw:out2"]], checks = 1000.0 })
	w.links.append_array([{ id = "f1", a = "pp:l1", b = "fw:in1", mbps = 10000.0 }, { id = "f2", a = "fw:out1", b = "rt:q4", mbps = 10000.0 }])
	return w

func test_a_firewall_is_part_of_the_cable() -> void:
	var net := Net.new(walled())
	var r := net.ping("s1", "internet")
	ok(r.ok, "through")
	same(r.path.map(func(p: Dictionary) -> String: return p.node), ["s1", "l1", "rt", "fw", "pp", "internet"], "past the box")
	same(r.path.map(func(p: Dictionary) -> String: return p.link), ["", "c4", "c1", "f2", "f1", "wan:pp"], "over both cables")
	same(net.hop("f1").mbps, 1000.0, "no faster than it can check")
	var t := net.tell("s1", "internet", r)
	ok(t[3].text.contains("looks inside"), "says so: " + t[3].text)

func test_a_firewall_that_does_not_work_says_why() -> void:
	var w := walled()
	node(w, "fw").up = false
	same(code(w, "s1", "internet"), "fwoff", "no power")
	w = walled()
	node(w, "fw").wrong = ["fw:in1"]
	same(code(w, "s1", "internet"), "fwbackwards", "cables swapped")
	same(code(without(walled(), "f2"), "s1", "internet"), "nowan", "nothing on the router side: the router sees no cable at all")
	same(code(without(walled(), "f1"), "s1", "internet"), "fwhalf", "nothing on the street side")
	w = walled()
	link(w, "f2").a = "fw:out2"
	same(code(w, "s1", "internet"), "fwhalf", "pairs never mix")
	w = walled()
	link(w, "f1").dark = "No light."
	same(code(w, "s1", "internet"), "nolight", "a dark cable in front of it")
	same(code(w, "s1", "s2"), "ok", "the inside goes on")

func test_two_firewalls_in_a_row_and_one_between_switches() -> void:
	var w := walled()
	w.nodes.append({ id = "f9", kind = "firewall", name = "Second", up = true, pairs = [["f9:in1", "f9:out1"]] })
	link(w, "f2").b = "f9:in1"
	w.links.append({ id = "f3", a = "f9:out1", b = "rt:q4" })
	same(Net.new(w).ping("s1", "internet").path.map(func(p: Dictionary) -> String: return p.node), ["s1", "l1", "rt", "f9", "fw", "pp", "internet"], "both")
	w = world()
	w.nodes.append({ id = "fw", kind = "firewall", name = "Firewall", up = true, pairs = [["fw:in1", "fw:out1"]] })
	link(w, "c1").b = "fw:out1"
	w.links.append({ id = "f2", a = "fw:in1", b = "rt:q1" })
	same(code(w, "s1", "internet"), "ok", "further in works too")
	node(w, "fw").up = false
	same(code(w, "s1", "internet"), "fwoff", "and stops there")

# ---------- data ----------

func mail(w: Dictionary) -> Array: # [traffic, run(seconds)]
	var t := Traffic.new()
	t.net = func() -> Net: return w.net if w.has("net") else Net.new(w)
	t.chance.seed = 7
	w.net = Net.new(w)
	return [t, func(seconds: float) -> void:
		w.erase("net")
		w.net = Net.new(w)
		for i in int(seconds * 30): if t.jobs: t.step(1 / 30.0)]

func test_a_message_arrives_as_the_same_bytes() -> void:
	var m := mail(world())
	var j: Dictionary = m[0].send("ph", "s1", "Hallo wereld 👋".to_utf8_buffer(), "hi.txt")
	m[1].call(60)
	same(j.state, "done", "arrives")
	same(m[0].has("s1")[0].bytes.get_string_from_utf8(), "Hallo wereld 👋", "unchanged")
	same(m[0].has("s1")[0].from, "ph", "from")
	j = m[0].send("s1", "s2", PackedByteArray())
	m[1].call(60)
	same(j.state, "done", "even an empty one")
	same(Traffic.crc32("123456789".to_utf8_buffer()), 0xcbf43926, "the standard checksum")

func test_a_big_file_survives_a_dirty_cable() -> void:
	var w := world()
	link(w, "c5").bad = true
	var m := mail(w)
	var b := PackedByteArray()
	for i in 90000: b.append((i * 31 + (i >> 8)) & 255)
	var j: Dictionary = m[0].send("s1", "s2", b, "a.bin", "file")
	m[1].call(120)
	same(j.state, "done", "arrives")
	ok(j.lost > 0, "some were sent again")
	ok(m[0].has("s2")[0].bytes == b, "unchanged")

func test_a_pulled_cable_stalls_a_transfer() -> void:
	var w := world()
	var m := mail(w)
	var seen := []
	m[0].told.connect(func(e: String, _j: Dictionary, _p: Dictionary) -> void: seen.append(e))
	var b := PackedByteArray()
	b.resize(40000)
	var j: Dictionary = m[0].send("s1", "s2", b)
	m[1].call(1)
	link(w, "c5").out = true
	m[1].call(2)
	same(j.state, "stalled", "waits")
	same(j.why.code, "unplugged", "says why")
	link(w, "c5").out = false
	m[1].call(60)
	same(j.state, "done", "goes on")
	ok("stall" in seen and "resume" in seen, "and tells")
	link(w, "c5").out = true
	j = m[0].send("s1", "s2", b)
	m[1].call(60)
	same(j.state, "failed", "gives up in the end")

func test_asking_for_a_file() -> void:
	var m := mail(world())
	m[0].put("s1", "page", "hello".to_utf8_buffer())
	m[0].ask("ph", "s1", "page")
	m[1].call(60)
	same(m[0].has("ph")[0].bytes.get_string_from_utf8(), "hello", "comes back")
	m[0].ask("ph", "s1", "nope")
	m[1].call(60)
	ok(m[0].has("ph")[1].bytes.get_string_from_utf8().contains("404"), "or an honest answer")
