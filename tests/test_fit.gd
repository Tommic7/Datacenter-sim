extends Test

func test_fitting_a_part_in_one_go() -> void:
	var g := working()
	var d := first(g, "compute")
	d.parts.disk3.broken = true
	var cash: float = g.money.data.cash
	ok(g.bench.fit(d.id, "disk3", "flash").ok, "a new disk while it runs")
	near(cash - g.money.data.cash, 160.0, "paid for one")
	same(g.bench.data.shelf.size(), 1, "the broken one is on the shelf")
	ok(not g.bench.fit(d.id, "disk3", "big").ok, "wrong size")
	ok(not g.bench.fit(d.id, "bay1", "cu-4").ok, "a port in use")
	g.bench.take(d.id, "disk3")
	cash = g.money.data.cash
	same(g.bench.fit(d.id, "disk3", "flash").cost, 0, "from the shelf, and not the broken one")
	same(g.device(d.id).parts.disk3.broken, false, "works")
	g.undo()
	same(g.device(d.id).parts.has("disk3"), false, "one undo")
	same(g.bench.worries(g.catalog.kind("compute")), [] as Array[String], "nothing wrong with a shop server")
	same(g.bench.worries(g.catalog.kind("switch")).size(), 1, "a switch has one cord")
