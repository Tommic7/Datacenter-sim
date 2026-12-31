extends Test

func build(cpu: String, more := {}, case := "1u") -> Array:
	var g := new_game({ locks = false })
	var b := BenchPart.recipe(case, { cpu = cpu, mem = ["mem-l", 2], fan = ["fan", 6], psu = ["psu", 2] }.merged(more, true))
	var parts := {}
	for p: String in b.parts: parts[p] = g.bench._part(b.parts[p], "x0", more.get("tuned", 0) if p.begins_with("cpu") or p.begins_with("card") else 0)
	return [g, b, parts]
func heat(cpu: String, more := {}, case := "1u", tuned := 0) -> Dictionary:
	more.erase("tuned")
	var a := build(cpu, more, case)
	for p: String in a[2]: if BenchPart.goes(p) in ["cpu", "card"]: a[2][p].tune = tuned
	return a[0].inside.look(a[2], BenchPart.CASES[case].u, 22.0, 1.0)

func test_shop_machines_stay_cool() -> void:
	var g := new_game()
	for k: Dictionary in g.catalog.for_sale(): if k.sort == "server":
		var parts := {}
		for p: String in k.build.parts: parts[p] = g.bench._part(k.build.parts[p], "x0")
		var l := g.inside.look(parts, k.u, 34.0, 1.0)
		for c: String in l.chips: ok(l.chips[c].pace == 1.0, "%s %s at %d degrees" % [k.name, c, l.chips[c].degrees])
		near(l.fans, 1.0, k.name + " has fans at the usual speed", 0.12)

func test_better_coolers_are_cooler() -> void:
	var plain: Dictionary = heat("cpu-8f")
	var copper: Dictionary = heat("cpu-8f", { cool = "cool-copper" })
	var water: Dictionary = heat("cpu-8f", { cool = "cool-water", loop = "loop-s" })
	ok(plain.chips.cpu1.degrees > copper.chips.cpu1.degrees + 8, "copper beats plain: %s %s" % [plain.chips.cpu1.degrees, copper.chips.cpu1.degrees])
	ok(copper.chips.cpu1.degrees > water.chips.cpu1.degrees + 8, "water beats copper")
	ok(copper.fans < plain.fans and water.fans < copper.fans, "and the fans may turn slower")
	ok(heat("cpu-8f", {}, "2u").chips.cpu1.degrees < plain.chips.cpu1.degrees, "a taller case holds a larger cooler")

func test_a_fast_chip_needs_a_good_cooler() -> void:
	ok(heat("cpu-8f", {}, "1u", 3).chips.cpu1.pace < 0.9, "too much for the plain one")
	same(heat("cpu-8f", { cool = "cool-water", loop = "loop-s" }, "1u", 3).chips.cpu1.pace, 1.0, "not for water")
	var cards := { card = ["card-l", 3] }
	ok(heat("cpu-16", cards, "2u", 3).chips.card1.pace < 0.9, "tuned cards slow down on air")
	cards.merge({ cool = "cool-water", cardcool = ["card-water", 3], loop = "loop-l" })
	same(heat("cpu-16", cards, "2u", 1).chips.card1.pace, 1.0, "a little faster is fine on water")
	ok(heat("cpu-16", cards, "2u", 3).chips.card1.pace > 0.6, "and all the way is better than on air")

func test_water_without_a_pump() -> void:
	var l := heat("cpu-8", { cool = "cool-water" })
	ok(l.dry and l.chips.cpu1.pace < 0.6, "gets hot at once")
	ok(l.chips.cpu1.degrees <= 110, "but protects itself: %s" % l.chips.cpu1.degrees)

func test_a_machine_slows_down_and_says_why() -> void:
	var g := working()
	var d := first(g, "compute")
	var full := g.power.watts(d)
	g.run_seconds(60)
	ok(g.inside.chip(d, "cpu1") > g.air.temp(d) + 15, "the chip is warm: %s" % g.inside.chip(d, "cpu1"))
	near(g.power.watts(d), full, "a plain machine draws what it always did", 3.0)
	g.power.switch_on(d.id, false)
	ok(g.bench.fit(d.id, "cool1", "cool-water").ok, "a water block goes on")
	g.power.switch_on(d.id, true)
	g.run_seconds(60)
	d = g.device(d.id)
	ok(g.inside.pace(d) < 1.0 and g.power.work(d) < 1.0, "slower")
	ok(g.power.watts(d) < full, "and draws less")
	ok(g.alerts.about(d.id).any(func(a: Dictionary) -> bool: return a.fix.contains("no pump")), "says what is missing")
	g.power.switch_on(d.id, false)
	ok(not g.bench.fit(d.id, "loop1", "loop-s").ok, "a radiator needs the room of three disks")
	for i in [6, 7, 8]: g.bench.take(d.id, "disk%d" % i)
	ok(g.bench.fit(d.id, "loop1", "loop-s").ok, "now it fits")
	g.hardware.restore(d.id) # three disks less is more than it survives
	g.power.switch_on(d.id, true)
	g.run_seconds(100)
	ok(g.power.running(g.device(d.id)), "runs")
	same(g.inside.pace(g.device(d.id)), 1.0, "full speed again")
	g.hardware.kill(d.id, "loop1")
	g.run_seconds(90)
	ok(g.inside.pace(g.device(d.id)) < 1.0, "a dead pump is felt")
	ok(g.hardware.fix(d.id).ok == false, "not while it runs")
	g.power.switch_on(d.id, false)
	ok(g.hardware.fix(d.id).ok, "a new pump")

func test_the_cooler_comes_off_with_the_chip() -> void:
	var g := new_game()
	var d := first(g, "compute")
	g.bench.fit(d.id, "cool1", "cool-copper")
	g.bench.take(d.id, "cpu1")
	ok(not g.device(d.id).parts.has("cool1"), "nothing to stand on")
	same(g.bench.data.shelf.size(), 2, "both on the shelf")
	g.undo()
	ok(g.device(d.id).parts.has("cool1") and g.device(d.id).parts.has("cpu1") and g.bench.data.shelf.is_empty(), "one undo brings both back")

func paste(sort: String, squares: Callable) -> Dictionary:
	var h := PackedFloat32Array()
	for i in InsidePart.N * InsidePart.N: h.append(squares.call(i % InsidePart.N, i / InsidePart.N))
	var over := PackedFloat32Array([0.0])
	for i in 400: if InsidePart.press(h, over): break
	return InsidePart.judge(sort, h, over[0])

func test_paste_spreads() -> void:
	var mid := func(r: float, mm: float) -> Callable: return func(x: int, y: int) -> float: return mm if Vector2(x - 9.5, y - 9.5).length() < r else 0.0
	var pea := paste("grey", mid.call(3.0, 1.15))
	ok(pea.cover > 0.8 and pea.spill < 0.05, "a blob in the middle covers most: %s" % pea.merged({ map = "" }, true))
	var little := paste("grey", mid.call(1.2, 1.0))
	ok(little.cover < 0.5, "too little: %s" % little.cover)
	var much := paste("metal", mid.call(9.0, 1.0))
	ok(much.spill > 0.1, "too much runs over: %s" % much.spill)
	var corner := paste("grey", func(x: int, y: int) -> float: return 2.0 if x < 4 and y < 4 else 0.0)
	ok(corner.cover < pea.cover, "a blob in the corner is worse")
	var none := paste("grey", func(_x: int, _y: int) -> float: return 0.0)
	same(none.sort, "", "nothing is nothing")
	var g := new_game()
	var d := first(g, "compute")
	ok(g.inside.spread(d.id, "cpu1", much).ok, "put on")
	same(g.power.switch_on(d.id, true).why, "Liquid metal touches the contacts of processor 1. Wipe it off.", "short circuit")
	ok(g.inside.spread_for_me(d.id, "cpu1").ok, "wiped")
	ok(not g.kind(g.device(d.id)).lacks, "fine again")
	g.inside.spread(d.id, "cpu1", pea)
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.device(d.id).parts.cpu1.paste, pea, "with its paste")
	g.bench.take(d.id, "cpu1")
	ok(not g.bench.data.shelf.values()[0].has("paste"), "lifting it means new paste")

func test_good_paste_is_worth_it() -> void:
	ok(InsidePart.paste_r({ paste = { sort = "metal", cover = 0.95, thick = 0.0 } }) < InsidePart.paste_r({}), "metal beats grey")
	ok(InsidePart.paste_r({ paste = { sort = "grey", cover = 0.4, thick = 0.0 } }) > 0.05, "a bad job costs degrees")
	ok(InsidePart.paste_r({ paste = { sort = "", cover = 0.0, thick = 0.0 } }) > 0.2, "none is worst")

func test_a_cheap_worry_list() -> void:
	var a := build("cpu-32")
	ok(a[0].inside.worries(a[1], a[2]).any(func(w: String) -> bool: return w.contains("too hot at full work")), "warns before it is bought")
	a = build("cpu-8")
	same(a[0].inside.worries(a[1], a[2]).size(), 0, "nothing to say about a plain one")
