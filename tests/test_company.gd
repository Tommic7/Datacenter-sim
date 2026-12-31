extends Test
## Rivals, skills, statistics and goals.

func company(own := {}) -> Game:
	var g := Game.new().start("realistic", true, { start_cash = 1000000.0, start_seconds = 0.0, place = "room", customers = true, locks = false }.merged(own, true))
	for d: Dictionary in g.gear.loose(): seat(g, d.id)
	for i in 3: put(g, "compute")
	g.run_seconds(1)
	return g
func put(g: Game, kind: String) -> void: seat(g, g.gear.add(kind).id)
func seat(g: Game, id: String) -> void:
	g.gear.mount(id, g.racks()[0].id)
	g.gear.cable_up(id)
	g.power.switch_on(id, true)
func people(g: Game) -> CustomersPart: return g.part("customers")
func rivals(g: Game) -> RivalsPart: return g.part("rivals")
func offer_with_bid(g: Game, client: String, rival: String) -> Dictionary:
	var o := { id = g.new_id("k"), client = client, n = 0, promise = [], date = "normal", pay = "even", bid = { rival = rival }, meet = false }
	people(g).data.offers.append(o)
	return o

func test_a_rival_asks_less() -> void:
	var g := company()
	var c := people(g)
	c.data.jobs = 9
	var o := offer_with_bid(g, "bakery", "north")
	same(c.beaten_by(o), "north", "cheaper than you")
	ok(not c.accept(o.id).ok, "so they do not sign with you")
	var usual: float = c.terms(o).pays
	c.meet(o.id, true)
	ok(c.beaten_by(o) == "" and c.terms(o).pays < usual * 0.85, "you can meet their price")
	c.meet(o.id, false)
	g.part("record").data.proofs["server"] = 0.0
	ok(c.promise(o.id, "spare").ok and c.beaten_by(o) == "", "or promise what they cannot")
	var size: float = rivals(g).data.all.north.cores
	ok(c.accept(o.id).ok and rivals(g).data.all.north.cores < size, "and then they shrink")
	var p := offer_with_bid(g, "bus", "north")
	size = rivals(g).data.all.north.cores
	c.decline(p.id)
	ok(rivals(g).data.all.north.cores > size, "what you turn down makes them grow")

func test_rivals_only_move_when_you_do() -> void:
	var g := company()
	people(g).data.jobs = 9
	var before: Dictionary = rivals(g).data.duplicate(true)
	g.run_hours(24 * 60)
	same(rivals(g).data, before, "two months of waiting changes nothing")

func test_a_rival_can_fail() -> void:
	var g := company()
	people(g).data.jobs = 9
	people(g).data.offers.clear()
	for i in 20: if rivals(g).open("north"): rivals(g).settled({ rival = "north" }, 10.0, true)
	same(rivals(g).data.all.north.state, "failed", "they lost too much")
	ok(people(g).data.offers.size() > 0, "their customers call you")
	ok(not rivals(g).buy("north").ok, "too late to buy them")

func test_buying_a_rival() -> void:
	var g := company()
	var cash: float = g.money.data.cash
	var price := rivals(g).price("north")
	ok(rivals(g).buy("north").ok, "bought")
	near(g.money.data.cash, cash - price, "paid")
	ok(g.gear.loose().size() >= 2, "machines on the trolley")
	same(people(g).open_jobs().size(), 3, "three customers to move in")
	ok(people(g).open_jobs().all(func(d: Dictionary) -> bool: return d.due > 0 and d.fee == 0.0), "with a date, and no second fee")
	g.run_seconds(1)
	ok(people(g).live().size() > 0, "whoever fits is in at once")

func test_a_partner_helps_out() -> void:
	var g := company()
	var c := people(g)
	rivals(g).team_up("lantern")
	var id: String = c.accept(c.data.offers[0].id).deal
	g.run_seconds(1)
	ok(c.deal(id).live, "runs")
	for d: Dictionary in c.online_servers(): g.power.switch_on(d.id, false)
	g.run_hours(24 * 30)
	ok(c.deal(id), "a month offline, and they are still yours")
	rivals(g).team_up("")
	g.run_hours(24 * 11)
	same(c.deal(id), {}, "without a partner they leave")

func test_rivals_rent_from_you() -> void:
	var w := Clients.who("rival.kestrel.16")
	same([w.name, w.wishes[0].cores, w.wishes[0].needs], ["Kestrel Vaults", 16, ["own"]], "sixteen cores of their own")
	same(Clients.who("rival.nobody.16"), {}, "only the ones there are")

func test_no_rivals_in_easy() -> void:
	var g := Game.new().start("easy")
	people(g).data.jobs = 30
	ok(not rivals(g).around(), "nobody there")

func test_skills() -> void:
	var g := company()
	var s: SkillsPart = g.part("skills")
	same(s.room_for(), 1, "one place, one skill")
	var was: float = g.rules.energy_price
	ok(s.choose("energy", true).ok, "chosen")
	near(g.rules.energy_price, was * 0.75, "cheaper power")
	ok(not s.choose("cables", true).ok, "no room for two")
	s.choose("energy", false)
	near(g.rules.energy_price, was, "and back")
	ok(s.choose("cables", true).ok and g.wiring.price("cat6a", 3.0) == 0, "free cables")
	g.part("places").open("garage")
	same(s.room_for(), 2, "a place more, a skill more")
	s.choose("deals", true)
	same(people(g).data.offers.size(), 6, "more offers")
	var h := Game.new()
	h.from_text(g.to_text())
	ok(h.part("skills").has("deals") and h.rules.offers_shown == 6, "saved")
	g.undo()
	same([g.part("skills").data.chosen, g.rules.offers_shown], [["cables"], 4], "an undo takes the rule back too")

func test_statistics() -> void:
	var g := company()
	var c := people(g)
	c.accept(c.data.offers[0].id)
	g.run_hours(24 * 5)
	var s: StatsPart = g.part("stats")
	ok(s.data.points.income.size() >= 10 and s.data.points.income[-1] > 0, "a point every half day")
	near(s.uptime(), 1.0, "always online", 0.01)
	near(s.data.best_calm, 120.0, "five days without trouble", 2.0)
	for k: String in StatsPart.SERIES: for i in 300: s.data.points[k].append(1.0)
	s.data.next = 0.0
	g.run_seconds(0.2)
	ok(s.data.points.cash.size() < 240 and s.data.every == 24.0, "old points are thinned out")

func test_goals() -> void:
	var g := company()
	var p: GoalsPart = g.part("goals")
	same(p.data.list, [], "none unless you want them")
	ok(p.ideas().size() >= 4, "but there are ideas")
	ok(p.add("online", 1.0).ok and p.add("own", 0.0, "Every cable blue").ok and not p.add("own", 0.0, "  ").ok, "set")
	people(g).accept(people(g).data.offers[0].id)
	g.run_seconds(3)
	ok(p.data.list[0].done >= 0 and p.data.list[1].done < 0, "reached the first")
	p.tick_off(p.data.list[1].id)
	ok(p.data.list[1].done >= 0, "and you decide about your own")
