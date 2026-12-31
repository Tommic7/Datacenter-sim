extends Test

## A rack full of servers, all cabled and running.
func full(n: int, own := {}) -> Game:
	var g := working(own)
	for i in n - 1:
		var d := g.gear.add("compute")
		g.gear.mount(d.id, g.racks()[0].id)
		g.gear.cable_up(d.id)
		g.power.switch_on(d.id, true)
	g.run_seconds(6)
	return g
func strip(g: Game, side := "A") -> Dictionary: return g.gear.strip(g.racks()[0].id, side)

func test_a_breaker_warms_up_before_it_opens() -> void:
	var g := working()
	var s := strip(g)
	same(g.power.trips_in(s, g.power.limit(s) * 1.1), INF, "ten percent too much is allowed")
	near(g.power.trips_in(s, g.power.limit(s) * 1.5), 19.0, "half too much takes a moment", 3.0)
	same(g.power.trips_in(s, g.power.limit(s) * 8.0), 0.0, "a short circuit does not")
	g.room.get_room().amps = 0.5
	g.run_seconds(2)
	ok(not g.power.tripped(s.id), "not at once")
	g.run_seconds(30)
	ok(g.power.tripped(s.id), "then it opens")
	ok(not g.power.reset(s.id).ok, "still hot")
	g.run_seconds(30)
	g.room.get_room().amps = 16.0
	ok(g.power.reset(s.id).ok, "cool again")
	g.run_seconds(60)
	ok(not g.power.tripped(s.id), "and it holds")

func test_breaker_rules() -> void:
	var g := working({ instant_trip = true })
	g.room.get_room().amps = 0.5
	g.run_seconds(1)
	ok(g.power.tripped(strip(g).id), "opens at once when the player wants that")
	g = working({ breakers = false })
	g.room.get_room().amps = 0.5
	g.run_seconds(60)
	ok(g.power.data.tripped.is_empty(), "never opens when breakers are off")

func test_loads_are_shared_by_the_cords() -> void:
	var g := working()
	var l := g.power.loads()
	var d := first(g, "compute")
	ok(l[strip(g, "B").id] > 0, "the second feed carries some")
	near(l[strip(g).id] + l[strip(g, "B").id], g.power.total(), "nothing gets lost", 0.1)
	near(l[strip(g, "B").id], g.power.watts(d) / 2, "half each", 0.1)

func test_undo_does_not_close_a_breaker() -> void:
	var g := working()
	g.mark()
	first(g, "compute").name = "Bakery"
	g.faults.start("breaker", strip(g).id)
	g.undo()
	ok(g.power.tripped(strip(g).id), "still open")
	g.power.reset(strip(g).id)
	ok(not g.faults.on("breaker", strip(g).id), "a reset ends the trouble")

func test_everything_starting_together_opens_a_breaker() -> void:
	var g := full(8)
	var s := strip(g)
	same(g.power.together(s), 5, "five may start at once on 16 A")
	g.faults.start("feed", g.power.feed_of(s))
	g.faults.start("feed", g.power.feed_of(strip(g, "B")))
	g.run_seconds(1)
	g.faults.stop("feed", g.power.feed_of(s))
	g.run_seconds(1)
	ok(g.power.tripped(s.id), "eight at once is too many")
	ok(g.power.data.surge.has(s.id), "and it is known why")
	g.power.one_by_one(g.racks()[0].id, true)
	g.power.reset(s.id)
	g.run_seconds(1)
	ok(not g.power.tripped(s.id), "one by one is fine")
	same(g.power.condition(first(g, "compute")), "starting", "waiting its turn")
	g.run_seconds(16)
	ok(g.devices().all(func(d: Dictionary) -> bool: return d.kind != "compute" or g.power.running(d)), "all up")

func test_the_network_starts_first() -> void:
	var g := full(4)
	g.power.one_by_one(g.racks()[0].id, true)
	g.faults.start("grid")
	for f: String in g.power.feeds(): g.supply.feed(f).batt = 0.0
	g.run_seconds(1)
	g.faults.stop("grid")
	g.run_seconds(0.5)
	ok(not g.power.data.waiting.has(first(g, "switch").id), "the switch does not wait")
	same(g.power.data.waiting.size(), 4, "the servers do")

func test_starting_takes_no_time_when_the_rule_says_so() -> void:
	var g := new_game({ start_seconds = 0 })
	var d := first(g, "compute")
	g.gear.mount(d.id, g.racks()[0].id)
	g.gear.cable_up(d.id)
	g.power.switch_on(d.id, true)
	ok(g.power.running(d), "at once")

func test_forecast_of_a_lost_feed() -> void:
	var g := full(3)
	var f := g.power.forecast(g.racks()[0].id)
	same(f.single, [first(g, "switch").id], "only the switch has one cord")
	ok(f.watts > g.power.loads()[strip(g).id], "the other strip gets it all")
	ok(f.holds, "and can carry it")
	g.room.get_room().amps = 2.0
	g.touch("room")
	f = g.power.forecast(g.racks()[0].id)
	ok(not f.holds and is_finite(f.seconds), "too little amps")

# ---------- grid, batteries and generators ----------

func test_batteries_fill_the_gap() -> void:
	var g := working()
	var p: String = g.room.get_room().id
	ok(g.faults.start("grid"), "the grid goes")
	g.run_seconds(2)
	ok(g.power.running(first(g, "compute")), "batteries carry it")
	var left := g.supply.seconds_left(p + ":A")
	ok(left > 30 and left < 2000, "for a while: %d s" % left)
	g.run_seconds(left + 60)
	same(g.power.condition(first(g, "switch")), "dark", "until they are empty")
	g.faults.stop("grid")
	g.run_seconds(8)
	ok(g.power.running(first(g, "switch")), "comes back by itself")

func test_a_closet_has_no_batteries() -> void:
	var g := working({ place = "closet" })
	g.faults.start("grid")
	same(g.power.condition(first(g, "compute")), "dark", "dark at once")

func test_buying_batteries() -> void:
	var g := working()
	var f: String = g.room.get_room().id + ":A"
	var cash: float = g.money.data.cash
	var before := g.supply.feed(f).kw as float
	ok(g.supply.buy_battery(f).ok, "buys")
	ok(g.supply.feed(f).kw > before, "bigger")
	same(g.money.data.cash, cash - 1800.0, "paid")
	g.undo()
	same(g.supply.feed(f).kw, before, "undone")
	same(g.money.data.cash, cash, "money back")
	g.set_rule("money", false)
	g.supply.buy_battery(f)
	g.supply.buy_battery(f)
	ok(not g.supply.buy_battery(f).ok, "there is a biggest one")

func test_a_generator_takes_over() -> void:
	var g := working()
	var p: String = g.room.get_room().id
	ok(g.supply.buy_generator(p).ok, "buys")
	g.faults.start("grid")
	g.run_seconds(5)
	same(g.supply.generators(p)[0].state, "crank", "turning")
	g.run_seconds(6)
	same(g.supply.generators(p)[0].state, "on", "running")
	ok(g.supply.bus(p), "the place has power")
	var b: float = g.supply.feed(p + ":A").batt
	g.run_seconds(30)
	ok(g.supply.feed(p + ":A").batt > b, "the batteries fill again")
	ok(g.supply.generators(p)[0].fuel < 1.0, "burns fuel")
	ok(not g.supply.sell_generator(p, 0).ok, "not while it carries the place")
	g.faults.stop("grid")
	g.run_seconds(1)
	same(g.supply.generators(p)[0].state, "idle", "rests")
	ok(g.supply.sell_generator(p, 0).ok, "now it can go")

func test_a_generator_that_is_too_small() -> void:
	var g := full(8)
	var p: String = g.room.get_room().id
	g.supply.buy_generator(p)
	g.supply.generators(p)[0].kw = 1.0
	g.faults.start("grid")
	g.run_seconds(12)
	ok(g.supply.short(p) > 0.3, "it cannot carry everything")
	ok(g.alerts.list().any(func(a: Dictionary) -> bool: return a.id == "grid" and a.title == "Too much for the generators"), "says so")
	g.run_seconds(900)
	same(g.power.condition(first(g, "compute")), "dark", "then the batteries are empty")
	var log := []
	g.happened.connect(func(what: String, _i: Dictionary) -> void: log.append(what))
	g.run_seconds(60)
	ok("started" not in log, "it does not flicker")
	for d: Dictionary in g.devices(): if d.kind == "compute" and d.id != first(g, "compute").id: d.on = false
	g.touch("power")
	g.run_seconds(10)
	ok(g.power.running(first(g, "compute")), "with less to carry it works")

func test_a_stuck_generator_is_started_by_hand() -> void:
	var g := working()
	var p: String = g.room.get_room().id
	g.supply.buy_generator(p)
	ok(g.faults.start("generator", p + ":0"), "breaks")
	g.faults.start("grid", p)
	g.run_seconds(12)
	same(g.supply.generators(p)[0].state, "stuck", "does not start")
	ok(not g.supply.start_generator(p, 0).ok, "needs a new starter")
	g.supply.repair_generator(p, 0)
	ok(not g.faults.on("generator", p + ":0"), "repaired")
	ok(g.supply.start_generator(p, 0).ok, "by hand")
	g.run_seconds(10)
	same(g.supply.generators(p)[0].state, "on", "runs")

func test_the_grid_of_one_place() -> void:
	var g := working()
	var q := g.room.add_room("room")
	g.faults.start("grid", q.id)
	ok(not g.supply.grid_up(q.id), "gone there")
	ok(g.supply.grid_up(g.room.get_room().id), "not here")

func test_undo_does_not_charge_a_battery() -> void:
	var g := working()
	var f: String = g.room.get_room().id + ":A"
	g.mark()
	g.supply.feed(f).batt = 0.3
	g.undo()
	near(g.supply.feed(f).batt, 0.3, "still low")

func test_a_full_power_room() -> void:
	var g := new_game()
	var p: String = g.room.get_room().id
	g.supply.full(p)
	same(g.supply.generators(p).size(), 2, "two generators")
	ok(g.supply.feed(p + ":B").kw >= 12.0, "large batteries")
	g = new_game({ start_generators = 1, start_battery_kw = 3.0 })
	p = g.room.get_room().id
	same(g.supply.generators(p).size(), 1, "as the rules say")
	same(g.supply.feed(p + ":A").kw, 3.0, "as the rules say")

func test_nothing_breaks_by_itself() -> void:
	var g := working()
	var log := []
	g.happened.connect(func(what: String, _i: Dictionary) -> void: log.append(what))
	g.run_hours(2000)
	same(log, [], "a quiet life")
	same(g.alerts.list().filter(func(a: Dictionary) -> bool: return a.level < 3), [], "no warnings")

func test_power_cuts_when_the_player_wants_them() -> void:
	var g := working({ grid_cuts = 20.0 })
	var n := [0, 0]
	g.happened.connect(func(what: String, i: Dictionary) -> void:
		if i.get("name") == "grid": n[0 if what == "fault" else 1] += 1)
	g.run_hours(2000)
	ok(n[0] > 10 and n[0] < 90, "%d cuts" % n[0])
	ok(n[0] - n[1] <= 1, "and they end")

func test_the_main_switch_and_ids_of_the_power_room() -> void:
	var g := Game.new()
	g.start()
	var p: String = g.room.rooms()[0].id
	ok(g.power.switch_feed(p + ":A", false).ok, "it works")
	ok(not g.power.feed_up(p + ":A"), "off")
	ok(g.power.switch_feed(p + ":A", true).ok, "it works")
	ok(g.power.feed_up(p + ":A"), "on")
	ok(not g.power.switch_feed("p99:A", true).ok, "no such feed")
	for id: String in [p, p + ":A", p + ":new"]: ok(g.supply.knows(id), id)
	for id: String in ["", "p99", p + ":0", p + ":x", "d1:psu1"]: ok(not g.supply.knows(id), "not " + id)
