extends Test

func busy_room(n: int, own := {}) -> Game:
	var g := working({ money = false }.merged(own))
	for i in n:
		var d := g.gear.add("compute", { rack = g.racks()[0].id, slot = 3 + i, on = true })
		g.gear.cable_up(d.id)
	g.run_seconds(300)
	return g

func test_a_working_room_stays_cool() -> void:
	var g := busy_room(4)
	near(g.air.room(), 22.0, "the handler keeps up", 0.5)
	var t := g.air.inlet(first(g, "compute"))
	ok(t > 22 and t < 28, "at the server: %.1f" % t)

func test_gaps_make_the_top_warm() -> void:
	var g := busy_room(6)
	var r: String = g.racks()[0].id
	var warm: float = g.air.rack(r).top
	ok(warm > g.air.rack(r).bottom + 0.4, "warmer at the top")
	for s in range(0, 24): if g.gear.fits(r, s, 1): g.gear.mount(g.gear.buy("blank").device, r, s)
	g.run_seconds(300)
	ok(g.air.rack(r).top < warm - 1.0, "blanking panels help: %.1f, was %.1f" % [g.air.rack(r).top, warm])

func test_closed_vents_starve_a_rack() -> void:
	var g := busy_room(12)
	var was := g.air.inlet(first(g, "compute"))
	g.room.get_room().vents.clear()
	g.touch("floor")
	g.run_seconds(200)
	ok(g.air.inlet(first(g, "compute")) > was + 5, "hot in front")
	ok(g.alerts.list().any(func(a: Dictionary) -> bool: return a.id.begins_with("warm")), "and it is told")

func test_a_closet_warms_up_slowly() -> void:
	var g := working({ place = "closet", money = false })
	for i in 2:
		var d := g.gear.add("compute", { rack = g.racks()[0].id, slot = 4 + i, on = true })
		g.gear.cable_up(d.id)
	g.run_seconds(900)
	var t := g.air.room()
	ok(t > 24 and t < 34, "three servers without cooling: %.1f" % t)
	ok(g.power.running(first(g, "compute")), "still works")

func test_no_cooling_shuts_machines_down_and_they_come_back() -> void:
	var g := busy_room(10, { busy = 1.0 })
	var c: String = g.room.get_room().coolers.keys()[0]
	ok(g.faults.start("cooler-fan", c), "the fan stops")
	g.run_seconds(1500)
	var d := first(g, "compute")
	same(g.power.trouble(d), "heat", "too hot to run")
	same(g.power.condition(d), "broken", "not running")
	ok(not g.air.repair(c).ok, "not while it runs")
	g.air.switch_cooler(c, false)
	ok(g.air.repair(c).ok, "a new belt")
	ok(not g.faults.on("cooler-fan", c), "fixed")
	g.air.switch_cooler(c, true)
	g.run_seconds(600)
	ok(g.power.running(d), "starts again by itself")

func test_heat_can_be_switched_off() -> void:
	var g := busy_room(8, { heat = false })
	g.faults.start("cooler-fan", g.room.get_room().coolers.keys()[0])
	g.run_seconds(1000)
	same(g.air.room(), 22.0, "always the same")
	near(g.air.inlet(first(g, "compute")), 22.0, "everywhere", 0.1)

func test_hot_exhaust_of_another_rack() -> void:
	var g := busy_room(2)
	var r: Dictionary = g.racks()[0]
	same(g.air.breath(r), 0.0, "nothing behind it")
	g.room.add_rack(Vector2(r.x, r.y + 1.8), "down")
	ok(g.air.breath(r) > 0.1, "now it breathes warm air")
	same(g.air.breath(g.racks()[1]), 0.0, "the one behind does not")
	g.racks()[1].facing = "up"
	same(g.air.breath(r), 0.0, "front to front is how it should be")

func test_a_heatwave_weakens_the_handlers() -> void:
	var g := busy_room(2)
	var c: String = g.room.get_room().coolers.keys()[0]
	var kw := g.air.cooler_kw(c)
	g.faults.start("heatwave")
	ok(g.air.cooler_kw(c) < kw, "less cooling")
	g.faults.stop("heatwave")
	same(g.air.cooler_kw(c), kw, "back to normal")

func test_filters() -> void:
	var g := busy_room(2)
	var c: String = g.room.get_room().coolers.keys()[0]
	g.faults.start("filter", c)
	ok(g.air.cooler_flow(c) < 7500.0, "less air")
	g.air.switch_cooler(c, false)
	ok(g.air.clean(c).ok, "clean")
	g.air.switch_cooler(c, true)
	g.run_seconds(20)
	same(g.air.cooler_flow(c), 7500.0, "all of it")

func test_a_few_machines_survive_a_power_cut() -> void:
	var g := busy_room(1)
	g.air.switch_cooler(g.room.get_room().coolers.keys()[0], false)
	g.run_seconds(200)
	ok(g.power.running(first(g, "compute")), "a large room takes a while to warm up")
	ok(g.air.inlet(first(g, "compute")) < 32.0, "%.1f" % g.air.inlet(first(g, "compute")))

func test_air_outlets_can_be_hung_and_moved() -> void:
	var g := Game.new()
	g.start()
	g.rules.money = false
	var rack: String = g.racks()[0].id
	var place: String = g.rack(rack).room
	g.room.get_room(place).vents.clear()
	g.touch("floor")
	same(g.air.tiles(rack), 0.0, "none")
	ok(g.air.add_outlet(rack).ok, "it works")
	ok(g.air.tiles(rack) > 0.5, "it serves the rack")
	var at: String = g.room.get_room(place).vents.keys()[0]
	var cell := Vector2i(at.get_slice(",", 0).to_int(), at.get_slice(",", 1).to_int())
	ok(g.air.move_outlet(place, cell, Vector2i(0, 8)).ok, "it works")
	same(g.air.tiles(rack), 0.0, "moved away")
	ok(not g.air.move_outlet(place, Vector2i(0, 8), Vector2i(-1, 0)).ok, "outside the room")
	g.undo()
	ok(g.air.tiles(rack) > 0.5, "undo brings it back")
