extends Test

func test_paint() -> void:
	var g := working()
	var d := first(g, "compute")
	var port: String = g.gear.refs(d, "net")[0]
	var cash: float = g.money.data.cash
	same(g.looks.paint([d.id, g.racks()[0].id, g.cables()[0].id, port, "nothing"], "#2f62b5").count, 4, "a machine, rack, cable and port")
	same(g.looks.paint([d.id], "#2f62b5").count, 0, "already blue")
	ok(not g.looks.paint([d.id], "blue").ok, "not a colour")
	ok(not g.looks.paint(["x"], "").ok, "nothing there")
	ok(not g.looks.paint([d.id + ":psu1"], "#2f62b5").ok, "a fixed socket")
	same(g.gear.port(port).paint, "#2f62b5", "port")
	same(g.money.data.cash, cash, "free")
	g.looks.paint([port], "")
	same(g.looks.paint_of(port), "", "off again")
	g.end_group()
	g.undo()
	same(g.device(d.id).paint, "", "one stroke, one undo")

func test_alike() -> void:
	var g := working()
	g.gear.add("compute")
	same(g.looks.alike(first(g, "compute").id).size(), 2, "machines of a kind")
	same(g.looks.alike(g.gear.refs(first(g, "switch"), "net")[0]).size(), 4, "ports of a block")
	for c: Dictionary in g.cables(): ok(c.id in g.looks.alike(c.id), "a cable with itself")

func test_company() -> void:
	var g := new_game()
	ok(not g.looks.set_company("A", "123").ok, "not a logo")
	ok(g.looks.set_company("  Bits and Sons ", "1".repeat(144)).ok, "set")
	same(g.looks.data.company, "Bits and Sons", "name")
	g.looks.data.logo = "x".repeat(144)
	g.racks()[0].paint = "javascript"
	var h := Game.new()
	h.from_text(g.to_text())
	same([h.looks.data.logo, h.racks()[0].paint], ["", ""], "nonsense in a save is left out")

func test_rack_templates() -> void:
	var g := working({ start_cash = 60000.0 })
	var t := g.part("templates") as TemplatesPart
	var rack: String = g.racks()[0].id
	var d := first(g, "compute")
	g.power.switch_on(d.id, false)
	g.bench.take(d.id, "cpu1")
	g.bench.put(g.bench.buy_part("cpu-4").part, d.id, "cpu2")
	g.power.switch_on(d.id, true)
	g.looks.paint([rack, d.id], "#6b3f73")
	g.bench.set_port(g.gear.refs(d, "net")[0], "name", "Uplink")
	var inside := g.cables().filter(func(c: Dictionary) -> bool: return g.gear.owner(c.a).kind != "carrier" and g.gear.owner(c.b).kind != "carrier").size()
	var id: String = t.save(rack, "Web rack").template
	ok(not t.save(rack, "web RACK").ok, "names are used once")
	ok(not t.build(id, Vector2(3.0, 2.1)).ok, "not on top of a rack")
	var cash: float = g.money.data.cash
	var n := g.cables().size()
	var made := t.build(id, g.room.free_spot())
	ok(made.ok, made.why)
	near(cash - g.money.data.cash, made.cost, "paid")
	same(g.cables().size() - n, inside, "all cables inside the rack")
	var copy: Dictionary = g.gear.in_rack(made.rack).filter(func(x: Dictionary) -> bool: return x.kind == "compute")[0]
	same(g.kind(copy).gives.compute, 4, "with the changed processor")
	same(copy.name, "Compute server 2", "a free name")
	same(copy.paint, "#6b3f73", "and its paint")
	same(g.gear.port(g.gear.refs(copy, "net")[0]).name, "Uplink", "and its port settings")
	ok(copy.parts.cpu2.id != g.device(d.id).parts.cpu2.id, "with parts of its own")
	g.undo()
	same(g.racks().size(), 1, "one undo")
	g.money.data.cash = float(made.cost - 1)
	var things := [g.racks().size(), g.devices().size(), g.cables().size()]
	ok(not g.part("templates").build(id, g.room.free_spot()).ok, "a euro short")
	same([g.racks().size(), g.devices().size(), g.cables().size()], things, "leaves nothing behind")
	var h := Game.new()
	h.from_text(g.to_text())
	same(h.part("templates").data.list.size(), 1, "kept in the save")
	g.part("templates").data.list[id].machines[0].slot = 23
	g.part("templates").data.list[id].machines[1].slot = 23
	h.from_text(g.to_text())
	same(h.part("templates").data.list.size(), 0, "an impossible one is not")
