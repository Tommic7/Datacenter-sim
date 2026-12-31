extends Test

func test_tuning() -> void:
	var g := working()
	var d := first(g, "compute")
	var watts: float = g.kind(d).max
	ok(g.bench.tune(d.id, "cpu1", 9).ok, "while it runs")
	near(g.kind(d).gives.speed, 1.21, "a fifth faster")
	ok(g.kind(d).max - watts > 120, "for much more power: %s" % (g.kind(d).max - watts))
	ok(not g.bench.tune(d.id, "fan1", 1).ok, "a fan cannot")
	g.bench.tune(d.id, "cpu1", -3)
	ok(watts - g.kind(d).max > 80, "frugal saves a lot")
	same(g.kind(d).gives.compute, 8, "and keeps its cores")
	var h := Game.new()
	h.from_text(g.to_text())
	same(h.kind(h.device(d.id)).max, g.kind(d).max, "kept in the save")
	var b := g.bench.build_of(d)
	same(b.tune, { "cpu1": -3 }, "part of the build")
	var id: String = g.bench.design("Frugal", b).kind
	same(g.catalog.kind(id).max, g.kind(d).max, "and of a design")
	b.tune = { "cpu1": 40 }
	ok(g.bench.wrong(b), "within limits")
	b.tune = {}
	g.power.switch_on(d.id, false)
	ok(g.bench.refit(d.id, b).ok, "refit to normal")
	near(g.kind(d).max, watts, "as it was")

func test_chip_trade_offs() -> void:
	var g := new_game()
	var c := g.part("chips") as ChipsPart
	var packed := c.look_at(4, "FFFFFFFFFFFFcccc")
	var spread := c.look_at(5, "FcFcFcFcFcFcFcFcFcFcFcFcF")
	ok(spread.speed > packed.speed, "spread out runs faster: %s and %s" % [spread.speed, packed.speed])
	ok(spread.price > packed.price, "but takes a bigger square")
	ok(c.look_at(4, "FFFFFFFFFFFFFFFF").speed < packed.speed, "without cache the cores wait")
	ok(c.look_at(9, "F".rpad(81, ".")).price > 4 * c.look_at(5, "F".rpad(25, ".")).price, "size costs steeply")
	ok(c.look_at(6, "F".repeat(36)).why, "too much for a socket")
	ok(c.look_at(4, "c".repeat(16)).why, "no cores")
	ok(c.look_at(40, "").why and c.look_at(4, "FFFFzzzz........").why, "nonsense")
	for side in range(ChipsPart.SMALLEST, ChipsPart.LARGEST + 1): print("   chip %d: %d euro, %d%% good" % [side, c.look_at(side, "F".rpad(side * side, ".")).price, c.look_at(side, "F".rpad(side * side, ".")).good * 100])

func test_an_own_chip_in_a_machine() -> void:
	var g := new_game({ start_cash = 90000.0 })
	var c := g.part("chips") as ChipsPart
	var made := c.make("Falcon", 5, "FcFcFcFcFcFcFcFcFcFceeccF")
	ok(made.ok, made.why)
	near(g.money.data.cash, 50000.0, "the fee")
	ok(not c.make("falcon", 3, "Fc.......").ok, "names are used once")
	ok(made.chip in g.bench.for_sale("cpu"), "in the shop")
	var b := BenchPart.recipe("1u", { cpu = made.chip, mem = ["mem-l", 1], psu = "psu", bay = "cu-2" })
	var id: String = g.gear.buy(g.bench.design("Nest", b).kind).device
	same(g.kind(g.device(id)).gives.encryption, 1, "has its own encryption")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens in a game that never saw it")
	same(h.kind(h.device(id)).gives, g.kind(g.device(id)).gives, "the same machine")
	ok(c.drop(made.chip).ok, "dropped")
	ok(made.chip not in g.bench.for_sale("cpu"), "not sold any more")
	same(g.kind(g.device(id)).gives.compute, 11, "still in the machine")
	var other: String = c.make("Spare", 3, "Fc.......").get("chip", "")
	g.undo()
	ok(not g.bench.sorts.has(other), "undo forgets a chip")
	g.start()
	ok(not g.bench.sorts.has(made.chip), "and so does a new game")

func test_own_rules() -> void:
	var g := new_game()
	var o := g.part("ownrules") as OwnRulesPart
	ok(o.choose("income", 2.0).ok, "double")
	same(g.rules.income, 2.0, "set")
	ok(not o.choose("income", 2000.0).ok, "not a choice")
	ok(not o.choose("nothing", true).ok, "no such rule")
	ok(o.offered().any(func(r: Dictionary) -> bool: return r.rule == "income" and r.mine), "shown as mine")
	ok(o.choose("income", 1.0).ok, "back")
	same(g.state.own_rules, PLAIN, "leaves nothing behind")
	o.choose("money", false)
	o.reset()
	same(g.rules.money, true, "all back")

func test_wires() -> void:
	var b: String = WiringPart.ORDERS["T568B"]
	var a: String = WiringPart.ORDERS["T568A"]
	same(WiringPart.speed_of(b, b), INF, "B to B")
	same(WiringPart.speed_of(a, a), INF, "A to A")
	same(WiringPart.speed_of(a, b), INF, "a crossed cable works too")
	same(WiringPart.speed_of(b, "01254367"), 0.1, "blue pair turned round")
	same(WiringPart.speed_of("01234567", "01234567"), 0.1, "straight, but the green wires do not share pins 3 and 6")
	same(WiringPart.speed_of(b, "10245367"), 0.0, "orange pair turned round")
	var g := working()
	var d := first(g, "compute")
	for ref: String in g.gear.refs(d, "net"): if g.gear.cable_at(ref): g.gear.unplug(g.gear.cable_at(ref).id)
	var from: String = g.gear.refs(d, "net")[0]
	var to: String = g.gear.refs(first(g, "switch"), "net")[5]
	ok(not g.wiring.hand_made(from, to, [b, "0123"]).ok, "eight wires")
	var made := g.wiring.hand_made(from, to, [b, "10245367"])
	ok(made.ok, made.why)
	ok(not g.network.online(d), "dead")
	g.gear.unplug(made.cable)
	var cash: float = g.money.data.cash
	var price: int = g.wiring.plan(from, to).price
	ok(g.wiring.hand_made(from, to, [b, b]).ok, "again")
	ok(g.network.online(d), "works")
	ok(cash - g.money.data.cash < price / 2.0, "for less")
