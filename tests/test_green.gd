extends Test

func at(g: Game, h: float) -> void: g.state.hours = floorf(g.state.hours / 24) * 24 + 24 + h

func test_the_price_moves_through_the_day_but_not_on_average() -> void:
	var g := working()
	var sum := 0.0
	for i in 240: sum += g.green.price(i / 10.0)
	near(sum / 240, g.rules.energy_price, "average", 0.004)
	ok(g.green.price(3) < g.green.price(19) * 0.5, "night is much cheaper than evening")
	g.set_rule("price_by_hour", false)
	same(g.green.price(3), g.green.price(19), "the same")

func test_sun_by_day_and_not_at_night() -> void:
	var g := working()
	var p: String = g.room.rooms()[0].id
	g.set_rule("money", false)
	ok(g.green.buy(p + ":sun").ok, "bought")
	at(g, 12)
	ok(g.green.makes(p + ":sun") > 0.8, "noon")
	at(g, 1)
	same(g.green.makes(p + ":sun"), 0.0, "night")
	g.undo()
	same(g.green.count(p + ":sun"), 0, "undone")

func test_what_is_left_over_is_kept_then_sold() -> void:
	var g := working({ clouds = 0.0 })
	var p: String = g.room.rooms()[0].id
	g.set_rule("money", false)
	for i in 6: g.green.buy(p + ":sun")
	g.green.buy(p + ":store")
	at(g, 11)
	var f := g.green.flow(p)
	ok(f.store > 0.0 and f.buy == 0.0, "the battery fills first")
	g.run_hours(5)
	near(g.green.place(p).kwh, 10.0, "full", 0.1)
	ok(g.green.flow(p).sell > 1.0, "the rest is sold")
	ok(g.green.data.sold > 0.0, "and paid for")
	at(g, 23)
	f = g.green.flow(p)
	ok(f.store < 0.0 and f.buy < 0.01, "at night the battery carries the machines")

func test_energy_is_never_made_from_nothing() -> void:
	var g := working({ clouds = 1.0 })
	var p: String = g.room.rooms()[0].id
	g.set_rule("money", false)
	for s: String in ["sun", "sun", "wind", "water", "store", "homes"]: g.green.buy(p + ":" + s)
	g.green.fill_when_cheap(p, true)
	var used := 0.0
	var made := 0.0
	var bought := 0.0
	var sold := 0.0
	for i in 60:
		g.run_hours(1)
		var h: Dictionary = g.green.hours()[-2] if g.green.hours().size() > 1 else {}
		if not h: continue
		used += h.used; made += h.made; bought += h.bought; sold += h.sold
	var kept: float = g.green.place(p).kwh
	ok(made + bought >= used + sold + kept - 1.0, "in %.1f + %.1f, out %.1f + %.1f + %.1f" % [made, bought, used, sold, kept])
	ok(g.green.hours().size() == 24, "a day is kept")

func test_nothing_is_paid_while_the_grid_is_out() -> void:
	var g := working()
	var p: String = g.room.rooms()[0].id
	g.green.place(p).sun = 5
	at(g, 12)
	g.faults.start("grid")
	same(g.green.flow(p).buy + g.green.flow(p).sell, 0.0, "nothing in or out")

func test_a_closet_has_little_room_and_a_bad_save_opens() -> void:
	var g := working()
	var p: String = g.room.rooms()[0].id
	g.room.get_room(p).sort = "closet"
	ok(not g.green.buy(p + ":wind").ok, "no turbine on a closet")
	ok(not g.green.buy("p9:sun").ok, "no such place")
	g.green.data.places[p] = { sun = "x", kwh = NAN, store = -3 }
	g.green.data.hours = [3, { hour = 1, cost = INF }]
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.green.place(p).kwh, 0.0, "mended")
