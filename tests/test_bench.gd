extends Test

func test_the_shop_prices_and_watts_add_up() -> void:
	var g := new_game()
	for want: Array in [["compute", 3200, 110.0, 360.0, 17.0], ["storage", 5400, 170.0, 320.0, 31.0], ["switch", 1450, 45.0, 70.0, 4.0]]:
		var k := g.catalog.kind(want[0])
		same(k.price, want[1], want[0] + " price")
		near(k.idle, want[2], want[0] + " idle")
		near(k.max, want[3], want[0] + " full")
		near(k.kg, want[4], want[0] + " weight")
	same(g.catalog.kind("compute").gives.compute, 8, "cores")
	same(g.catalog.kind("storage").gives.storage, 160, "terabytes, two disks spare")
	same(g.catalog.kind("switch").ports.filter(func(p: Dictionary) -> bool: return p.type == "rj45").size(), 24, "24 ports")
	for k: Dictionary in g.catalog.all(): ok(k.sort == "strip" or g.catalog.good(k), "%s could exist" % k.kind)

func test_ports_do_not_overlap() -> void:
	var g := new_game()
	for case: String in BenchPart.CASES:
		for block: String in g.bench.for_sale("bay"):
			var parts := { bay = [block, BenchPart.CASES[case].places.bay], psu = ["psu", 2] }
			var k := g.bench._shape("x", BenchPart.recipe(case, parts))
			var boxes: Array[Rect2] = []
			for p: Dictionary in k.ports:
				var b := Rect2(Vector2(p.x, p.y), Catalog.PORT[p.type].size)
				ok(Rect2(Vector2(16, 0), Catalog.size_of(k) - Vector2(32, 0)).encloses(b), "%s %s %s inside the panel" % [case, block, p.id])
				ok(not boxes.any(func(o: Rect2) -> bool: return o.intersects(b)), "%s %s %s free of the others" % [case, block, p.id])
				boxes.append(b)

func test_a_block_takes_its_settings_and_cables_along() -> void:
	var g := working()
	var d := first(g, "compute")
	var block: String = d.parts.bay1.id
	var ref := block + ":1"
	same(g.gear.owner(ref).id, d.id, "found by the block's own id")
	ok(g.bench.set_port(ref, "name", "Uplink").ok, "named")
	ok(not g.bench.set_port(ref, "type", "c13").ok, "hardware stays hardware")
	ok(not g.bench.put(block, d.id, "bay2").ok, "not while it runs")
	g.power.switch_on(d.id, false)
	ok(g.bench.put(block, d.id, "bay2").ok, "to another bay")
	same(g.gear.port(ref).name, "Uplink", "keeps its name")
	same(g.gear.port(ref).id, "bay2.1", "has a new address")
	g.power.switch_on(d.id, true)
	g.run_seconds(6)
	ok(g.network.online(g.device(d.id)), "and is still connected")
	g.power.switch_on(d.id, false)
	var e := g.gear.add("compute")
	ok(not g.bench.put(block, e.id, "bay1").ok, "that bay is taken")
	ok(g.bench.put(block, e.id, "bay2").ok, "into another machine")
	same(g.gear.owner(ref).id, e.id, "owner follows")
	same(g.gear.cables_of(e.id).size(), 1, "with its cable")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens again")
	same(h.gear.port(ref).get("name"), "Uplink", "settings kept")
	same(h.cables().size(), g.cables().size(), "cables kept")
	g.undo()
	same(g.gear.owner(ref).id, d.id, "undo brings it back")

func test_parts_come_out_and_go_on_the_shelf() -> void:
	var g := working()
	var d := first(g, "compute")
	var watts: float = g.kind(d).max
	ok(not g.bench.take(d.id, "cpu1").ok, "not while it runs")
	ok(g.bench.take(d.id, "fan6").ok, "a fan may come out")
	ok(g.kind(d).max < watts, "and draws nothing any more")
	ok(not g.bench.take(d.id, "psu1").ok, "cord first")
	g.gear.unplug(g.gear.cable_at(d.id + ":psu1").id)
	ok(g.bench.take(d.id, "psu1").ok, "one of two supplies may come out")
	ok(g.power.running(g.device(d.id)), "still runs")
	ok(not g.bench.take(d.id, "psu2").ok, "the last one may not")
	g.power.switch_on(d.id, false)
	var cpu: String = g.bench.take(d.id, "cpu1").part
	same(g.power.switch_on(d.id, true).why, "It has no processor.", "will not start")
	same(g.bench.data.shelf.size(), 3, "all on the shelf")
	ok(not g.bench.put(cpu, d.id, "mem8").ok, "a processor is not memory")
	ok(g.bench.put(cpu, d.id, "cpu2").ok, "the other socket is fine")
	ok(g.power.switch_on(d.id, true).ok, "starts again")
	var cash: float = g.money.data.cash
	ok(g.bench.sell_part(g.bench.data.shelf.keys()[0]).ok, "sells")
	near(g.money.data.cash - cash, 10.0, "half of a fan")

func test_cards_take_the_place_of_disks() -> void:
	var g := new_game({ locks = false })
	var b := BenchPart.recipe("2u", { cpu = "cpu-8", mem = ["mem-s", 2], disk = ["big", 9], psu = "psu", card = "card-s" })
	same(g.bench.wrong(b), "", "nine disks and a card")
	b.parts.disk10 = "big"
	ok(g.bench.wrong(b), "ten do not fit")
	ok(g.bench.wrong(BenchPart.recipe("1u", { card = "card-s" })), "no cards in a thin case")
	ok(g.bench.wrong(BenchPart.recipe("1u", { disk = ["big", 2] })), "no hard disks either")
	ok(g.bench.wrong(BenchPart.recipe("1u", { disk = ["flash", 2] }, 2)), "two disks cannot survive losing two")
	ok(g.bench.wrong({ case = "9u", guard = 0, parts = {} }), "no such case")
	ok(g.bench.wrong({ case = "1u", guard = 0, parts = { cpu01 = "cpu-8" } }), "no such place")

func test_design_buy_and_refit() -> void:
	var g := new_game({ locks = false, start_cash = 50000.0 })
	var b := BenchPart.recipe("1u", { cpu = "cpu-4", mem = "mem-s", disk = "flash", fan = ["fan", 3], psu = "psu", ctl = "ctl", bay = "cu-2" })
	var made := g.bench.design("Little one", b)
	ok(made.ok, made.why)
	ok(not g.bench.design("little ONE", b).ok, "names are used once")
	var k := g.catalog.kind(made.kind)
	same(k.gives.compute, 4, "four cores")
	ok(k.about.contains("One power cord"), "says what is weak")
	var id: String = g.gear.buy(made.kind).device
	same(g.device(id).name, "Little one 1", "named after the design")
	g.bench.buy_part("cpu-4")
	var better := b.duplicate(true)
	better.parts.merge({ cpu2 = "cpu-4", mem2 = "mem-s", disk2 = "flash", psu2 = "psu" })
	better.guard = 1
	var cash: float = g.money.data.cash
	var q := g.bench.refit(id, better)
	ok(q.ok, q.why)
	same(q.cost, 90 + 160 + 160, "the processor came from the shelf")
	near(cash - g.money.data.cash, 410.0, "paid")
	same(g.kind(g.device(id)).gives.compute, 8, "eight cores now")
	same(g.catalog.kind(made.kind).gives.compute, 4, "the design is unchanged")
	same(g.bench.refit(id, b).cost, 0, "back again costs nothing")
	same(g.bench.data.shelf.size(), 4, "the rest is on the shelf")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.kind(h.device(id)).gives, g.kind(g.device(id)).gives, "the same machine")
	ok(g.bench.drop_design(made.kind).ok, "design dropped")
	ok(g.kind(g.device(id)).name == "Little one", "the machine stays")

func test_a_forged_save_gives_nothing_extra() -> void:
	var g := new_game({ locks = false })
	var id: String = g.bench.design("Cheat", BenchPart.recipe("1u", { cpu = "cpu-4", mem = "mem-s", psu = "psu" })).kind
	var d := g.gear.add(id)
	g.state.kinds[id].gives = { compute = 9999 }
	g.state.kinds[id].price = 1
	d.parts.cpu7 = g.bench._part("cpu-32", "x900")
	d.parts.cpu2 = g.bench._part("made-up", "x901")
	d.parts.disk1 = d.parts.cpu1.duplicate()
	d.guard = 9
	g.bench.data.shelf = { x5 = "nonsense", x902 = { id = "x902", sort = "fan", wear = NAN } }
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.catalog.kind(id).gives.compute, 4, "added up again")
	ok(h.catalog.kind(id).price > 500, "at the real price")
	same(h.device(d.id).parts.size(), 3, "only the parts that can be there")
	same(h.bench.data.shelf.keys().map(func(k: Variant) -> String: return str(k)), ["x902"], "and on the shelf")
	same(h.bench.data.shelf.x902.wear, 0.0, "with sane wear")

func test_worn_machines_sell_for_less() -> void:
	var g := new_game()
	var d := first(g, "compute")
	same(g.bench.machine_worth(d), 1600, "half of the price when new")
	d.parts.cpu1.wear = 0.5
	d.parts.disk1.broken = true
	same(g.bench.machine_worth(d), 1600 - 124 - 72, "less when worn or broken")

func test_locks() -> void:
	var g := new_game()
	var p := LockAll.new()
	p.game = g
	g.parts["zz"] = p
	ok(not g.bench.buy_part("cpu-16").ok, "part is locked")
	ok(g.bench.buy_part("cpu-8").ok, "others are not")
	ok(not g.bench.design("Big", BenchPart.recipe("1u", { cpu = "cpu-16", mem = "mem-l", psu = "psu" })).ok, "nor in a design")
class LockAll extends Part:
	func lock_reason(what: String) -> String: return "Not yet." if what == "part:cpu-16" else ""

func test_adding_up_is_quick() -> void:
	var g := new_game()
	for i in 150: g.gear.add("storage")
	var t := Time.get_ticks_usec()
	for d in g.devices(): g.kind(d)
	g.touch("x")
	t = Time.get_ticks_usec()
	for d in g.devices(): g.kind(d)
	g.gear.owner(first(g, "storage").parts.bay1.id + ":1")
	ok(Time.get_ticks_usec() - t < 60000, "150 machines after a change took %d us" % (Time.get_ticks_usec() - t))
	t = Time.get_ticks_usec()
	g.mark()
	ok(Time.get_ticks_usec() - t < 60000, "keeping an undo took %d us" % (Time.get_ticks_usec() - t))
	print("   150 machines: undo copy %d us" % (Time.get_ticks_usec() - t))

func test_two_parts_change_places() -> void:
	var g := new_game({ start_cash = 1000000.0 })
	var a: String = g.gear.buy("compute").device
	var b: String = g.gear.buy("compute").device
	var one: String = g.device(a).parts.cpu1.id
	var two: String = g.device(b).parts.cpu1.id
	ok(g.bench.swap(one, b, "cpu1").ok, "swapped")
	same(g.device(b).parts.cpu1.id, one, "in the other machine")
	same(g.device(a).parts.cpu1.id, two, "and the other one came back")
	ok(g.bench.take(b, "cpu1").ok, "to the shelf")
	ok(g.bench.swap(one, a, "cpu1").ok, "from the shelf")
	same(g.device(a).parts.cpu1.id, one, "it is in")
	ok(g.bench.data.shelf.has(two), "the old one lies on the shelf")
	ok(not g.bench.swap(two, a, "disk1").ok, "a processor is no disk")
	ok(g.bench.data.shelf.has(two), "and nothing moved")
	g.undo()
	same(g.device(a).parts.has("cpu1"), false, "undone in one step")
