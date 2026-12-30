extends Test

func disks(g: Game, d: Dictionary) -> Array: return range(g.hardware.count(d, "disk")).map(func(i: int) -> String: return g.hardware.state(d.id, "disk", i))
func one_storage(own := {}) -> Array:
	var g := working(own)
	var d := g.gear.add("storage", { rack = g.racks()[0].id, slot = 10, on = true })
	g.gear.cable_up(d.id)
	g.run_seconds(8)
	return [g, d.id]

func test_a_dead_disk_is_swapped_while_it_runs() -> void:
	var a := one_storage()
	var g: Game = a[0]
	var id: String = a[1]
	ok(g.faults.start("disk", id), "a disk dies")
	var i := disks(g, g.device(id)).find("dead")
	ok(i >= 0, "one of them")
	ok(g.power.running(g.device(id)), "the server goes on")
	same(g.hardware.array(g.device(id)), "degraded", "without a spare")
	ok(not g.hardware.fit(id, "disk", i).ok, "the old one is still in there")
	ok(g.hardware.pull(id, "disk", i).ok, "out")
	var cash: float = g.money.data.cash
	ok(g.hardware.fit(id, "disk", i).ok, "a new one in")
	same(g.money.data.cash, cash - 180.0, "bought on the spot")
	ok(not g.faults.on("disk", id), "trouble over")
	same(g.hardware.array(g.device(id)), "rebuilding", "copies the data back")
	g.run_seconds(70)
	same(g.hardware.array(g.device(id)), "ok", "done")
	same(g.hardware.shelf().size(), 1, "the dead one lies on the shelf")

func test_too_many_dead_disks_lose_the_data() -> void:
	var a := one_storage()
	var g: Game = a[0]
	var id: String = a[1]
	for i in 3: g.hardware.kill(id, "disk", i)
	same(g.power.trouble(g.device(id)), "data", "lost")
	ok(not g.power.running(g.device(id)), "no use to anyone")
	ok(not g.hardware.restore(id).ok, "disks first")
	for i in 3:
		g.hardware.pull(id, "disk", i)
		g.hardware.fit(id, "disk", i)
	ok(g.hardware.restore(id).ok, "from the backup")
	g.run_seconds(65)
	ok(g.power.running(g.device(id)), "back")

func test_a_dead_power_supply_leaves_one_cord() -> void:
	var g := working()
	var d := first(g, "compute")
	g.hardware.kill(d.id, "psu", 0)
	same(g.power.feeds_of(d).size(), 1, "one feed left")
	g.hardware.kill(d.id, "psu", 1)
	same(g.power.condition(d), "dark", "none left")
	ok(g.hardware.fix(d.id).ok, "everything at once")
	g.run_seconds(6)
	ok(g.power.running(d), "back")

func test_memory_needs_the_machine_off() -> void:
	var g := working()
	var d := first(g, "compute")
	ok(not g.hardware.pull(d.id, "dimm", 0).ok, "not while it runs")
	g.power.switch_on(d.id, false)
	ok(g.hardware.pull(d.id, "dimm", 0).ok, "off is fine")

func test_used_parts_keep_their_wear() -> void:
	var g := working({ part_year = 100.0 })
	var d := first(g, "compute")
	g.run_hours(250)
	near(g.hardware.wear(d.id, "fan", 1), 2.5, "years old", 0.2)
	var part: String = g.hardware.pull(d.id, "fan", 1).part
	near(g.hardware.item(part).wear, 2.5, "on the shelf", 0.2)
	g.run_hours(100)
	near(g.hardware.item(part).wear, 2.5, "does not age there", 0.2)
	var e := g.gear.add("compute", { rack = d.rack, slot = 12 })
	g.hardware.pull(e.id, "fan", 1)
	ok(g.hardware.fit(e.id, "fan", 1, part).ok, "in another server")
	near(g.hardware.wear(e.id, "fan", 1), 2.5, "just as old", 0.2)
	ok(not g.hardware.fit(e.id, "disk", 0, part).ok, "a fan is no disk")

func test_undo_puts_the_part_back_but_does_not_heal_it() -> void:
	var g := working()
	var d := first(g, "compute")
	g.mark()
	g.hardware.kill(d.id, "disk", 2)
	g.undo()
	same(g.hardware.state(d.id, "disk", 2), "dead", "still dead")
	g.hardware.pull(d.id, "disk", 2)
	g.undo()
	same(g.hardware.state(d.id, "disk", 2), "dead", "back in its slot")
	same(g.hardware.shelf(), [], "and not on the shelf")

func test_stopping_a_disk_fault_repairs_it() -> void:
	var g := working()
	var d := first(g, "compute")
	g.faults.start("disk", d.id)
	g.faults.stop("disk", d.id)
	ok("dead" not in disks(g, d), "whole again")

func test_a_weak_fault_only_warns() -> void:
	var g := working()
	var d := first(g, "compute")
	g.faults.start("fan", d.id, 0.3)
	same(g.hardware.state(d.id, "fan", 0), "worn", "complains")
	ok(g.alerts.list().any(func(a: Dictionary) -> bool: return a.target == d.id and a.level == 3), "told quietly")
	g.run_hours(200)
	same(g.hardware.state(d.id, "fan", 0), "dead", "then it goes")

func test_dead_fans_make_a_machine_hot() -> void:
	var g := working()
	var d := first(g, "compute")
	var was := g.air.temp(d)
	for i in g.hardware.count(d, "fan"): g.hardware.kill(d.id, "fan", i)
	g.run_seconds(30)
	ok(g.air.temp(d) > was + 15, "no air through it")

func test_breakdowns_when_the_player_wants_them() -> void:
	var g := working({ breakdowns = 20.0 })
	var d := first(g, "compute")
	var n := [0]
	g.happened.connect(func(what: String, _i: Dictionary) -> void:
		if what in ["part_worn", "part_dead"]: n[0] += 1)
	g.run_hours(8000)
	ok(n[0] > 3, "%d parts" % n[0])
	ok(g.hardware.fix(d.id).ok, "one press repairs it")
	ok("dead" not in disks(g, d), "whole again")

func test_selling_a_machine_forgets_its_parts() -> void:
	var g := working()
	var d := g.gear.add("compute")
	g.hardware.kill(d.id, "disk", 0)
	g.gear.sell(d.id)
	g.run_seconds(1.5)
	ok(not g.hardware.data.slots.has(d.id), "gone")
	same(g.hardware.data.items, {}, "with everything in it")

func test_buying_and_selling_parts() -> void:
	var g := working()
	var cash: float = g.money.data.cash
	var p: String = g.hardware.buy_part("fan").part
	same(g.money.data.cash, cash - 35.0, "paid")
	ok(g.hardware.sell_part(p).ok, "sold")
	near(g.money.data.cash, cash - 35.0 + 17.0, "half back", 1.0)

func test_odd_things_in_a_save() -> void:
	var g := working()
	var s := g.state.duplicate(true)
	s.parts.hardware = { items = { x = 5, y = { sort = "disk", wear = NAN }, z = { sort = "fan", state = "purple" } }, slots = { d9 = 3, nope = { "disk:1": "x" } }, age = { d1 = "old" }, lost = [], left = {} }
	s.parts.power.heat = { a = "hot", b = NAN }
	s.parts.power.lit = { q = 4 }
	s.parts.supply = { places = { p1 = { feeds = { A = { batt = 40.0, kw = INF } }, gens = [5, { state = "flying" }] } } }
	s.parts.air = { places = { p1 = -INF }, coolers = { a = 3 }, racks = { r = 1 }, temps = { z = "x" }, heat = { a = 5 } }
	var h := Game.new()
	same(h.from_text(JSON.stringify(JSON.from_native(s))), "", "opens")
	h.run_seconds(20)
	ok(h.power.total() > 0 and is_finite(h.air.room()), "and runs")
	ok(h.supply.feed(h.room.get_room().id + ":A").batt <= 1.0, "within reason")

func test_save_and_open_go_on_the_same() -> void:
	var a := one_storage({ breakdowns = 30.0, grid_cuts = 20.0 })
	var g: Game = a[0]
	g.run_hours(300)
	var h := Game.new()
	h.from_text(g.to_text())
	g.run_hours(300)
	h.run_hours(300)
	same(h.hardware.data, g.hardware.data, "the same parts broke")
	near(h.supply.data.cut, g.supply.data.cut, "the same power cuts")
	near(h.air.room(), g.air.room(), "the same air")

func test_a_big_hall_is_fast_enough() -> void:
	var g := new_game({ money = false })
	var hall := g.room.add_room("room")
	hall.w = 40.0
	hall.h = 20.0
	for i in 20:
		var r := g.room.add_rack(Vector2(1.0 + i * 0.8, 3.0), "down", 42, hall.id)
		for s in 10: g.gear.cable_up(g.gear.add("compute", { rack = r.id, slot = s * 2, on = true }).id)
	g.run_seconds(10)
	var t := Time.get_ticks_msec()
	g.run_seconds(60)
	t = Time.get_ticks_msec() - t
	ok(t < 2500, "a minute with 200 servers takes %d ms" % t)
