extends Test

func test_every_pile_can_be_solved() -> void:
	var g := new_game({ start_cash = 1000000.0 })
	var s: SalvagePart = g.part("salvage")
	for i in 25:
		same(s.offers().size(), 3, "three machines")
		for n in 3: ok(s.symptom(s.data.pile[n]) != "It starts.", "number %d is broken" % n)
		var a: String = s.buy(0).device
		var b: String = s.buy(1).device
		ok(not s.works(g.device(a)) and not s.works(g.device(b)), "neither works")
		var r := s.combine(a, b)
		ok(r.ok and r.works, "pile %d: one good machine from two" % i)
		ok(s.attempt(r.machine).works, "it starts")
		ok(g.device(r.machine).old.done, "and is noted")
		var paid: int = g.device(a).old.paid + g.device(b).old.paid
		var gets: int = s.worth(g.device(a)) + s.worth(g.device(b))
		ok(gets > paid, "worth the work: paid %d, gets %d" % [paid, gets])
		ok(s.sell(a).ok and s.sell(b).ok, "sold")
		ok(s.next_pile().ok, "another pile")
	same(s.data.done, 25, "counted")
	same(s.data.sold, 50, "sold")

func test_by_hand() -> void:
	var g := new_game()
	var s: SalvagePart = g.part("salvage")
	var d: Dictionary = g.device(s.buy(2).device)
	d.parts.values().map(func(p: Dictionary) -> void: p.broken = false)
	d.old.caps = [2, 5]
	d.parts.psu1.broken = true
	if d.parts.has("psu2"): d.parts.psu2.broken = true
	var r := s.attempt(d.id)
	same(r.steps[0].state, "fail", "no light")
	same(r.steps[1].state, "wait", "does not get further")
	ok(d.parts.psu1.unsure, "and does not say which part")
	same(s.test(d.parts.psu1.id).works, false, "the meter does")
	ok(not d.parts.psu1.has("unsure"), "now we know")
	ok(g.bench.fit(d.id, "psu1", "psu").ok, "a new one")
	same(s.attempt(d.id).steps[1].state, "fail", "now the board")
	same(g.kind(g.device(d.id)).lacks, "Its main board is dead.", "for the rest of the game too")
	ok(not s.solder(d.id, 1).ok, "that one is fine")
	ok(s.solder(d.id, 2).ok and s.solder(d.id, 5).ok, "two new capacitors")
	ok(s.attempt(d.id).works, "alive")
	var dirty := SalvagePart.dust(g.device(d.id))
	ok(dirty > 0.2, "dusty")
	var was := s.worth(g.device(d.id))
	s.brush(d.id, range(SalvagePart.DIRT.x * SalvagePart.DIRT.y))
	same(SalvagePart.dust(g.device(d.id)), 0.0, "clean")
	ok(s.worth(g.device(d.id)) > was, "worth more")
	g.gear.mount(d.id, g.racks()[0].id)
	g.gear.cable_up(d.id)
	ok(g.power.switch_on(d.id, true).ok, "and it works in the rack")
	g.run_seconds(8)
	ok(g.power.running(g.device(d.id)), "runs")

func test_the_collection() -> void:
	var g := new_game({ start_cash = 1000000.0 })
	var s: SalvagePart = g.part("salvage")
	var a: String = s.buy(0).device
	ok(not s.keep(a).ok, "not while it is broken")
	var m: String = s.combine(a, s.buy(1).device).machine
	s.attempt(m)
	var had := g.devices().size()
	ok(s.keep(m).ok, "kept")
	same(g.devices().size(), had - 1, "off the trolley")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.part("salvage").data.kept.keys(), [m], "still there")
	same(h.part("salvage").data.pile.size(), 3, "and so is the pile")
	ok(s.take_back(m).ok and g.device(m).old.done, "and back")

func test_no_endless_buying() -> void:
	var g := new_game({ start_cash = 1000000.0 })
	var s: SalvagePart = g.part("salvage")
	for i in 3: s.buy(i)
	ok(not s.buy(0).ok, "bought once")
	ok(not s.next_pile().ok, "deal with these first")
	g.undo()
	same(s.offers().size(), 1, "undo puts one back")
