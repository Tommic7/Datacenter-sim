extends Test

func one_storage(own := {}) -> Array:
	var g := working(own)
	var d := g.gear.add("storage", { rack = g.racks()[0].id, slot = 10, on = true })
	g.gear.cable_up(d.id)
	g.run_seconds(8)
	return [g, d.id]
func shelf(g: Game) -> Array: return g.bench.data.shelf.keys()
func sick(g: Game, id: String) -> Array: return g.hardware.wrong(g.device(id)).map(func(w: Dictionary) -> String: return w.place + " " + w.state)

func test_a_dead_disk_is_swapped_while_it_runs() -> void:
	var a := one_storage()
	var g: Game = a[0]
	var id: String = a[1]
	ok(g.faults.start("disk", id), "a disk dies")
	same(sick(g, id), ["disk1 dead"], "one of them")
	ok(g.power.running(g.device(id)), "the server goes on")
	same(g.hardware.array(g.device(id)), "degraded", "with less to spare")
	var cash: float = g.money.data.cash
	var said := []
	g.happened.connect(func(what: String, _i: Dictionary) -> void: said.append(what))
	var r: Dictionary = g.hardware.swap(id, "disk1")
	ok(r.ok and r.bought, "a new one in")
	same(g.money.data.cash, cash - 280.0, "bought on the spot")
	ok("part_swapped" in said and "fault_over" in said, "told")
	same(g.hardware.array(g.device(id)), "rebuilding", "copies the data back")
	g.run_seconds(70)
	same(g.hardware.array(g.device(id)), "ok", "done")
	same(shelf(g), [r.old], "the dead one lies on the shelf")

func test_by_hand_on_the_workbench_is_the_same() -> void:
	var a := one_storage()
	var g: Game = a[0]
	var id: String = a[1]
	g.faults.start("disk", id)
	g.bench.take(id, "disk1")
	same(sick(g, id), ["disk1 empty"], "its place is known")
	ok(g.faults.on("disk", id), "not solved yet")
	var p: String = g.bench.buy_part("big").part
	ok(g.bench.put(p, id, "disk1").ok, "in")
	ok(not g.faults.on("disk", id), "solved")
	same(g.hardware.array(g.device(id)), "rebuilding", "fills up")

func test_too_many_dead_disks_lose_the_data() -> void:
	var a := one_storage()
	var g: Game = a[0]
	var id: String = a[1]
	for i in 3: g.hardware.kill(id, "disk%d" % (i + 1))
	same(g.power.trouble(g.device(id)), "data", "lost")
	ok(not g.power.running(g.device(id)), "no use to anyone")
	ok(not g.hardware.restore(id).ok, "disks first")
	for i in 3: g.hardware.swap(id, "disk%d" % (i + 1))
	ok(g.hardware.restore(id).ok, "from the backup")
	g.run_seconds(65)
	ok(g.power.running(g.device(id)), "back")

func test_a_machine_that_never_ran_has_nothing_to_lose() -> void:
	var g := working()
	var d := g.gear.add("compute")
	for i in 4: g.bench.take(d.id, "disk%d" % (i + 1))
	same(g.hardware.array(d), "ok", "just fewer disks")

func test_a_dead_power_supply_leaves_one_cord() -> void:
	var g := working()
	var d := first(g, "compute")
	g.hardware.kill(d.id, "psu1")
	same(g.power.feeds_of(d).size(), 1, "one feed left")
	g.hardware.kill(d.id, "psu2")
	same(g.power.condition(d), "dark", "none left")
	same(g.hardware.fix_price(d.id), 320, "what it costs")
	ok(g.hardware.fix(d.id).ok, "everything at once")
	g.run_seconds(6)
	ok(g.power.running(d), "back")
	g.undo()
	same(sick(g, d.id), ["psu1 dead", "psu2 dead"], "one step back")

func test_memory_needs_the_machine_off() -> void:
	var g := working()
	var d := first(g, "compute")
	g.hardware.kill(d.id, "mem1")
	same(g.power.condition(d), "starting", "it crashed")
	g.run_seconds(6)
	same(g.power.work(d), 0.5, "half its memory")
	ok(not g.hardware.swap(d.id, "mem1").ok, "not while it runs")
	g.hardware.kill(d.id, "mem2")
	same(g.power.trouble(d), "parts", "no memory at all")
	g.power.switch_on(d.id, false)
	ok(g.hardware.fix(d.id).ok, "off is fine")
	ok(g.power.switch_on(d.id, true).ok, "starts")

func test_parts_wear_and_keep_it() -> void:
	var g := working({ part_year = 100.0 })
	var d := first(g, "compute")
	g.run_hours(400)
	near(g.hardware.wear(d, "fan1"), 0.5, "half its life", 0.02)
	var part: String = g.bench.take(d.id, "fan1").part
	near(g.bench.get_part(part).wear, 0.5, "on the shelf", 0.02)
	g.run_hours(100)
	near(g.bench.get_part(part).wear, 0.5, "does not age there", 0.02)

func test_a_swap_can_be_learned_later() -> void:
	var g := working({ hot_swap = false })
	var d := first(g, "compute")
	g.hardware.kill(d.id, "disk1")
	ok(not g.hardware.swap(d.id, "disk1").ok and not g.bench.take(d.id, "disk1").ok, "not while it runs")
	g.power.switch_on(d.id, false)
	ok(g.hardware.swap(d.id, "disk1").ok, "off is fine")

func test_undo_puts_the_part_back_but_does_not_heal_it() -> void:
	var g := working()
	var id: String = first(g, "compute").id
	g.mark()
	g.hardware.kill(id, "disk2")
	g.undo()
	same(sick(g, id), ["disk2 dead"], "still dead")
	g.hardware.swap(id, "disk2")
	same(sick(g, id), [], "swapped")
	g.undo()
	same(sick(g, id), ["disk2 dead"], "back in its place")
	same(shelf(g), [], "and not on the shelf")
	same(g.hardware.array(g.device(id)), "degraded", "as before")

func test_stopping_a_disk_fault_repairs_it() -> void:
	var g := working()
	var d := first(g, "compute")
	g.faults.start("disk", d.id)
	g.faults.stop("disk", d.id)
	same(sick(g, d.id), [], "whole again")
	same(g.hardware.array(d), "ok", "whole again")

func test_a_weak_fault_only_warns() -> void:
	var g := working()
	var d := first(g, "compute")
	g.faults.start("fan", d.id, 0.3)
	same(sick(g, d.id), ["fan1 worn"], "complains")
	ok(g.alerts.list().any(func(a: Dictionary) -> bool: return a.target == d.id and a.level == 3), "told quietly")
	g.run_hours(200)
	same(sick(g, d.id), ["fan1 dead"], "then it goes")

func test_dead_fans_make_a_machine_hot() -> void:
	var g := working()
	var d := first(g, "compute")
	var was := g.air.temp(d)
	for place: String in g.hardware.places(d, "fan"): g.hardware.kill(d.id, place)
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
	g.power.switch_on(d.id, false)
	ok(g.hardware.fix(d.id).ok, "one press repairs it")
	same(sick(g, d.id), [], "whole again")

func test_selling_a_machine_forgets_it() -> void:
	var g := working()
	var d := g.gear.add("compute")
	g.faults.start("disk", d.id)
	g.gear.sell(d.id)
	g.run_seconds(1.5)
	ok(not g.hardware.data.hurt.has(d.id) and not g.faults.on("disk", d.id), "gone")

func test_odd_things_in_a_save() -> void:
	var g := working()
	var s := g.state.duplicate(true)
	s.parts.hardware = { worn = { x = 5, y = NAN, d1 = "old" }, filling = { q = -1.0 }, gone = { d9 = 3, d2 = { "disk1": "dragon" } }, run = { d1 = INF }, lost = [], left = { d2 = "soon" }, hurt = { d1 = true } }
	s.parts.power.heat = { a = "hot", b = NAN }
	s.parts.power.lit = { q = 4 }
	s.parts.supply = { places = { p1 = { feeds = { A = { batt = 40.0, kw = INF } }, gens = [5, { state = "flying" }] } } }
	s.parts.air = { places = { p1 = -INF }, coolers = { a = 3 }, racks = { r = 1 }, temps = { z = "x" }, heat = { a = 5 } }
	s.parts.faults = { active = { a = 4, b = { name = "dragon", target = "x", since = 1.0 }, grid = { name = "grid" } }, luck = "good" }
	var h := Game.new()
	same(h.from_text(JSON.stringify(JSON.from_native(s))), "", "opens")
	h.run_seconds(20)
	ok(h.power.total() > 0 and is_finite(h.air.room()), "and runs")
	ok(h.supply.feed(h.room.get_room().id + ":A").batt <= 1.0, "within reason")
	same(h.faults.active(), [], "no trouble that does not exist")

func test_save_and_open_go_on_the_same() -> void:
	var a := one_storage({ breakdowns = 30.0, grid_cuts = 20.0 })
	var g: Game = a[0]
	g.run_hours(300)
	var h := Game.new()
	h.from_text(g.to_text())
	g.run_hours(300)
	h.run_hours(300)
	same(h.device(a[1]).parts.values().map(func(p: Dictionary) -> bool: return p.broken), g.device(a[1]).parts.values().map(func(p: Dictionary) -> bool: return p.broken), "the same parts broke")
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
