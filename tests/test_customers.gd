extends Test

## A place with these servers running, each on both feeds and `switches` switches. No offers of its own.
func room_with(kinds: Array, switches := 1, own := {}) -> Game:
	var g := Game.new().start("realistic", true, { start_cash = 1000000.0, start_seconds = 0.0, energy_price = 0.0, rent = 0.0, place = "room" }.merged(own, true))
	for d: Dictionary in g.gear.loose(): g.gear.remove(d.id)
	for i in switches: up(g, "switch")
	for k: String in kinds: up(g, k)
	g.run_seconds(1)
	return g

func up(g: Game, kind: String) -> String:
	var id: String = g.gear.add(kind).id
	g.gear.mount(id, g.racks()[-1].id)
	g.gear.cable_up(id)
	if g.kind(g.device(id)).gives: # a second network cable, to the second switch
		var sw := g.devices().filter(func(d: Dictionary) -> bool: return d.kind == "switch")
		if sw.size() > 1:
			var mine := g.gear.refs(g.device(id), "net")
			var used: String = g.gear.owner(g.gear.far_end(mine[0])).id
			var to: Dictionary = sw[0] if sw[1].id == used else sw[1]
			for ref: String in g.gear.refs(to, "net"): if g.gear.port(ref).type == "rj45" and not g.gear.cable_at(ref): g.gear.join(mine[1], ref); break
	g.power.switch_on(id, true)
	return id

func people(g: Game) -> CustomersPart: return g.part("customers")
func call_for(g: Game, client: String, n := 0) -> String: ## put this customer's offer on the list
	var id := g.new_id("k")
	people(g).data.offers.append({ id = id, client = client, n = n, promise = [], date = "normal", pay = "even" })
	return id
func sign_up(g: Game, client: String, n := 0) -> String:
	var got := people(g).accept(call_for(g, client, n))
	g.run_seconds(0.2)
	return got.deal

func test_offers_wait_and_only_a_signed_job_expires() -> void:
	var g := room_with([])
	var c := people(g)
	same(c.data.offers.size(), 4, "four people call")
	var before: Array = c.data.offers.map(func(o: Dictionary) -> String: return o.client)
	g.run_hours(24 * 100)
	same(c.data.offers.map(func(o: Dictionary) -> String: return o.client), before, "the same four, a hundred days later")
	var t := c.terms(c.data.offers[0])
	var cash: float = g.money.data.cash
	var id: String = c.accept(c.data.offers[0].id).deal
	near(g.money.data.cash, cash + t.now, "half the fee at once")
	same(c.data.offers.size(), 4, "somebody else calls")
	g.run_hours(t.days * 24 + 2)
	same(c.deal(id), {}, "too late, gone")
	near(g.money.data.cash, cash, "the deposit went back", 0.5)

func test_no_date_when_the_player_wants_none() -> void:
	var g := room_with([], 1, { deadline = 0.0 })
	var id: String = people(g).accept(people(g).data.offers[0].id).deal
	g.run_hours(24 * 200)
	ok(people(g).deal(id), "still waiting")

func test_a_customer_goes_live_and_pays() -> void:
	var g := room_with(["compute"])
	var c := people(g)
	var cash: float = g.money.data.cash
	var id := sign_up(g, "bakery")
	var d := c.deal(id)
	ok(d.live, "runs at once, there is room")
	near(g.money.data.cash, cash + d.fee, "the whole fee", 1.0)
	cash = g.money.data.cash
	g.run_hours(720)
	near(g.money.data.cash, cash + d.pays, "a month of rent", 1.0)

func test_busy_hours_decide_who_can_share() -> void:
	var g := room_with(["compute"])
	var c := people(g)
	ok(c.deal(sign_up(g, "bus")).live, "eight cores, busy at eight and half past five")
	ok(c.deal(sign_up(g, "bakery")).live == false, "the bakery overlaps with the bus")
	ok(c.now().out.is_empty(), "nobody lost their place")
	var h := room_with(["compute", "storage"])
	ok(people(h).deal(sign_up(h, "studio")).live, "twelve cores that are never more than half busy fit on eight")
	var why := c.why_not({ id = "x", client = "school", cores = 6, disks = 0, needs = [], home = [], was = [] })
	ok(why.contains("around 08:") or why.contains("around 09:") or why.contains("around 07:"), "says when it is too busy: " + why)

func test_files_stay_on_their_server() -> void:
	var g := room_with(["storage", "storage"])
	var c := people(g)
	var one := sign_up(g, "photos")
	var home: String = c.data.homes[one][0][0][0]
	g.faults.start("machine", home)
	g.run_seconds(1)
	ok(not c.is_up(one), "their server died")
	g.faults.stop("machine", home)
	g.run_seconds(1)
	ok(c.is_up(one), "and came back")
	var two := sign_up(g, "podcast", 1)
	same(c.data.homes[two].size(), 2, "two copies")
	ok(c.data.homes[two][0][0][0] != c.data.homes[two][1][0][0], "on two servers")
	g.faults.start("machine", c.data.homes[two][0][0][0])
	g.run_seconds(1)
	ok(c.is_up(two), "the other copy takes over")
	near(c.rent(c.deal(two)), c.deal(two).pays / 1.45, "but the promise is not kept, so it is not paid for", 1.0)

func test_own_servers() -> void:
	var g := room_with(["compute"])
	var c := people(g)
	sign_up(g, "bakery")
	var d := sign_up(g, "dentist", 1)
	c.deal(d).disks = 0
	g.touch("test")
	g.run_seconds(1)
	ok(not c.deal(d).live, "the only server is shared")
	up(g, "compute")
	g.run_seconds(1)
	ok(c.deal(d).live, "a second one of their own")
	ok(c.now().on.values().all(func(l: Array) -> bool: return l.size() < 2), "nobody else on it")

func test_spare_room_for_a_dead_server() -> void:
	var g := room_with(["compute", "compute"])
	var c := people(g)
	var id := sign_up(g, "bakery", 2)
	ok(not c.deal(id).live, "twelve cores do not fit on the one that is left")
	ok(c.kept().out.is_empty(), "nobody else is hurt")
	up(g, "compute")
	g.run_seconds(1)
	ok(c.deal(id).live, "three servers, one may die")

func test_growing_keeps_the_old_job_running() -> void:
	var g := room_with(["compute"])
	var c := people(g)
	var id := sign_up(g, "bus")
	sign_up(g, "bus", 1)
	ok(c.deal(id).live and c.deal(id).next, "still running, and building")
	same(c.deal(id).cores, 8, "on the old size")
	g.run_hours(24 * 60)
	ok(c.deal(id).live and not c.deal(id).next, "too late: they stay with what they had")
	same(c.data.trust.bus, 0, "and trust you less")

func test_the_deal_sheet() -> void:
	var g := room_with(["compute", "compute"])
	var c := people(g)
	var o := c.offer(call_for(g, "bakery"))
	var t := c.terms(o)
	c.set_date(o.id, "soon")
	ok(c.terms(o).pays > t.pays and c.terms(o).days < t.days, "sooner pays more")
	c.set_date(o.id, "normal")
	c.set_pay(o.id, "now")
	ok(c.terms(o).fee > t.fee and c.terms(o).pays < t.pays, "more now, less later")
	c.set_pay(o.id, "even")
	ok(not c.promise(o.id, "spare").ok, "not proved yet")
	g.part("record").data.proofs["server"] = 0.0
	ok(c.promise(o.id, "spare").ok, "proved")
	ok(c.terms(o).pays > t.pays * 1.3, "a promise pays")
	c.promise(o.id, "spare")
	same(c.terms(o).pays, t.pays, "taken off again")

func test_files_twice_without_being_asked() -> void:
	var g := room_with(["storage"])
	var c := people(g)
	var id := sign_up(g, "photos")
	ok(not c.keep_twice(id, true).ok, "there is one storage server")
	up(g, "storage")
	g.run_seconds(1)
	ok(c.keep_twice(id, true).ok, "now it works")
	sign_up(g, "podcast")
	c.keep_twice(c.deal_of("podcast").id, true)
	ok(g.part("record").start("files").ok, "the test starts")
	g.run_seconds(16)
	ok(g.part("record").passed("files"), "and passes: " + str(g.part("record").data.last))
	c.keep_twice(id, false)
	same(c.data.homes[id].size(), 1, "one copy again")

func test_deposits_do_not_pay_for_everything() -> void:
	var g := room_with([])
	var now: Array = []
	for who in ["bakery", "school", "bus"]:
		var o := people(g).offer(call_for(g, who))
		now.append(people(g).terms(o).now / people(g).terms(o).fee)
		people(g).accept(o.id)
	near(now[0], 0.5, "half", 0.01)
	near(now[1], 0.25, "a quarter while one job is open", 0.01)
	near(now[2], 0.0, "nothing after that")

func test_offline_too_long() -> void:
	var g := room_with(["compute"])
	var c := people(g)
	var id := sign_up(g, "bakery")
	g.power.switch_on(first(g, "compute").id, false)
	g.run_hours(100)
	ok(c.deal(id), "patient")
	near(c.rent(c.deal(id)), 0.0, "but not paying")
	g.run_hours(150)
	same(c.deal(id), {}, "gone after ten days")
	same(c.data.trust.bakery, 0, "one up, one down")

func test_undo_does_not_undo_a_signature() -> void:
	var g := room_with(["compute"])
	g.gear.buy("small")
	var cash: float = g.money.data.cash
	var id := sign_up(g, "bakery")
	var fee: float = people(g).deal(id).fee
	g.undo()
	ok(people(g).deal(id).live, "still a customer")
	near(g.money.data.cash, cash + g.catalog.kind("small").price + fee, "the server's price is back, the fee stays", 2.0)

func test_proof_of_a_dead_server() -> void:
	var g := room_with(["compute", "compute", "compute"])
	var r: RecordPart = g.part("record")
	ok(not r.start("server").ok, "nobody is watching")
	sign_up(g, "bakery")
	sign_up(g, "bus")
	same(r.cannot("server"), "", "ready")
	ok(r.start("server").ok, "starts")
	g.run_seconds(16)
	same(r.running(), "", "over")
	ok(r.passed("server"), "passed: " + str(r.data.last))
	same(g.part("research").data.picks, 1, "one pick")
	ok(g.devices().all(func(d: Dictionary) -> bool: return not d.broken), "nothing stays broken")
	r.start("server")
	g.run_seconds(16)
	same(g.part("research").data.picks, 1, "no second pick for the same thing")

func test_a_failed_proof_says_why_and_mends_everything() -> void:
	var g := room_with(["compute", "compute"])
	var r: RecordPart = g.part("record")
	sign_up(g, "bakery")
	sign_up(g, "bus")
	sign_up(g, "school")
	sign_up(g, "studio")
	r.start("server")
	g.run_seconds(16)
	ok(not r.passed("server"), "too full")
	ok(r.data.last.why.contains("Short of"), "says why: " + r.data.last.why)
	ok(g.devices().all(func(d: Dictionary) -> bool: return not d.broken), "mended")
	g.run_seconds(1)
	ok(people(g).now().out.is_empty(), "everybody is back")

func test_feeds_and_switches() -> void:
	var g := room_with(["compute", "compute", "compute"])
	var r: RecordPart = g.part("record")
	for who in ["bakery", "bus", "school"]: sign_up(g, who)
	ok(r.start("feed").ok, "starts")
	g.run_seconds(30)
	ok(not r.passed("feed"), "the switch has one cord")
	var h := room_with(["compute", "compute", "compute"], 2)
	r = h.part("record")
	var s := h.devices().filter(func(d: Dictionary) -> bool: return d.kind == "switch")
	h.gear.unplug(h.gear.cable_at(s[1].id + ":psu1").id)
	h.gear.join(s[1].id + ":psu1", h.gear.strip(s[1].rack, "B").id + ":o10")
	for who in ["bakery", "bus", "school"]: sign_up(h, who)
	ok(r.start("switch").ok, "starts")
	h.run_seconds(17)
	ok(r.passed("switch"), "two switches: " + str(r.data.last))
	ok(r.start("feed").ok, "starts: " + r.cannot("feed"))
	h.run_seconds(40)
	ok(r.passed("feed"), "two switches on two feeds: " + str(r.data.last))
	ok(r.start("restart").ok, "starts")
	h.run_seconds(61)
	ok(r.passed("restart"), "all back: " + str(r.data.last))

func test_research() -> void:
	var g := room_with([])
	var r: ResearchPart = g.part("research")
	ok(not g.gear.buy("compute16").ok, "locked")
	ok(not r.learn("part:cpu-16").ok, "nothing to spend")
	r.first("a", "a")
	r.first("a", "a")
	same(r.data.picks, 1, "once")
	ok(r.learn("part:cpu-16").ok, "learned")
	ok(g.gear.buy("compute16").ok, "for sale")
	ok(r.shown("power").all(func(i: Array) -> bool: return i[0] != "kind:solar"), "nothing that does not exist yet")

func test_a_second_place() -> void:
	var g := Game.new().start("realistic", true, { place = "closet", start_cash = 50000.0, start_seconds = 0.0 })
	var got: Dictionary = g.part("places").open("room")
	ok(got.ok, "opens")
	same(g.room.rooms().size(), 2, "and the closet stays")
	up(g, "switch")
	up(g, "compute")
	g.run_seconds(1)
	same(people(g).online_servers().size(), 1, "a server works there")

func test_a_save_with_customers() -> void:
	var g := room_with(["compute"])
	sign_up(g, "bakery")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	h.run_seconds(1)
	ok(people(h).live().size() == 1 and people(h).now().out.is_empty(), "still served")
	g.state.parts.customers.deals["x"] = { client = "nobody" }
	g.state.parts.customers.offers.append({ client = 5 })
	same(h.from_text(g.to_text()), "", "opens a strange one")
	h.run_seconds(1)
	same(people(h).live().size(), 1, "without the nonsense")

func test_your_own_price() -> void:
	var g := room_with([])
	var c := people(g)
	var before: float = c.terms(c.data.offers[0]).pays
	c.set_price(0.8)
	ok(c.terms(c.data.offers[0]).pays < before * 0.85, "cheaper for whoever is on the list")
	same(c.data.offers.size(), 4, "nobody leaves over that")
	c.set_price(1.4)
	ok(c.data.offers.all(func(o: Dictionary) -> bool: return c.most(o.client) >= 1.4), "only who can pay it calls")
	ok(c.can_pay(0.7) == 1.0 and c.can_pay(1.4) < 0.3, "and the game says how many that are")
	c.set_price(9.0)
	same([c.data.price, c.data.offers], [2.0, []], "nobody pays anything you like")
	c.set_price(1.0)
	same(c.data.offers.size(), 4, "they all come back")

func test_customers_never_run_out() -> void:
	var g := room_with(["compute", "storage"])
	var c := people(g)
	for client: String in Clients.LIST: c.data.done[client] = 9
	c.data.offers.clear()
	c.refill()
	same(c.data.offers.size(), 4, "somebody from the wide world")
	for o: Dictionary in c.data.offers: ok(Clients.who(o.client).name != "" and c.terms(o).say != "" and c.terms(o).cores > 0, "a real job: " + o.client)
	c.set_focus("science")
	for i in 12: c.decline(c.data.offers[0].id)
	ok(c.data.offers.filter(func(o: Dictionary) -> bool: return o.client.begins_with("science")).size() >= 2, "they know what you want to be known for")
	same(Clients.who("science.-1.5"), {}, "a damaged id is nobody")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	ok(people(h).data.offers == c.data.offers, "saved")

func test_nobody_gets_in() -> void:
	var g := room_with(["compute", "compute", "compute"])
	var c := people(g)
	for who: String in ["bakery", "school", "bus"]: sign_up(g, who)
	var r: RecordPart = g.part("record")
	same(r.start("guard").get("why", ""), "", "a friend tries")
	ok(not r.passed("guard") and r.data.last.why.contains("firewall"), "it is open, and what helps: " + r.data.last.why)
	ok(c.why_not({ id = "x", client = "bank", cores = 2, disks = 0, needs = ["checked"], home = [], was = [] }).contains("firewall"), "a bank says no")
	up(g, "firewall-1")
	g.run_seconds(5)
	r.start("guard")
	ok(r.passed("guard"), "shut")

func test_moving_up() -> void:
	var g := Game.new().start("realistic", true, { start_cash = 1000000.0 })
	for sort: String in ["garage", "room", "factory", "tower"]:
		ok(g.part("places").open(sort).ok, sort)
		ok(g.room.free_spot(g.room.rooms()[-1].id).x >= 0 or sort == "closet", "space for a second rack in the " + sort)
	same(g.part("research").data.picks, 4, "each new place teaches something")
	ok(people(g).proved("place:tower"), "in the middle of the city")
	near(g.part("places").rent(), 60 + 220 + 700 + 5200 + 16000, "and they all want rent")
