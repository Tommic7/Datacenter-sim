extends Play
## Looking inside a real port, and making one of your own.

func run() -> void:
	var g := App.game
	var rack: String = g.racks()[0].id
	g.set_rule("start_seconds", 0.0)
	var ids := {}
	for d: Dictionary in g.gear.loose():
		ids[d.kind] = d.id
		g.gear.mount(d.id, rack)
		g.gear.cable_up(d.id)
		g.power.switch_on(d.id, true)
	g.money.data.cash = 200000.0
	var pc: String = ids.compute
	var ref := ""
	for r: String in g.gear.refs(g.device(pc), "net"): if g.gear.cable_at(r): ref = r
	App.show_thing(ref)
	await wait(0.6)
	await press("Look inside")
	await wait(0.8)
	var v: PlugView = App.stage.views.plug
	ok(v._in and v.works(), "the cable is in and the light burns")
	await shot("p1-in")
	var cable: String = g.gear.cable_at(ref).id
	await pull(on_screen("plug"), on_screen("plug") + Vector2(26, 6) * v.zoom)
	ok(not g.cable(cable), "pulled out for real")
	await wait(0.3)
	await shot("p2-out")
	await tap(on_screen("plug"))
	await pull(on_screen("plug"), App.stage.to_screen(Vector2(17 + 7, 0)), true)
	await pull(on_screen("plug"), App.stage.to_screen(Vector2(17 - 30, 0)))
	ok(not g.cable(cable), "not upside down")
	await shot("p3-wrong")
	await tap(on_screen("plug"))
	await wait(0.3)
	await pull(on_screen("plug"), App.stage.to_screen(Vector2(24 - 8, 0)))
	ok(not g.cable(cable), "half way is not in")
	await shot("p4-half")
	await pull(on_screen("plug"), on_screen("plug") + Vector2(-36, 0) * v.zoom)
	ok(g.cable(cable), "in until it clicks, the same cable")
	await shot("p5-click")
	for k: String in PlugsPart.KNOWN:
		App.stage.go("plug", { known = k, fit = true })
		await wait(0.2)
		await shot("k-" + k)
	# an own one
	App.stage.go("bench", { machine = pc, fit = true })
	await wait(0.4)
	await tap(on_screen("place/bay2"))
	await press("Design your own port")
	await wait(0.5)
	await press("Hexagon")
	await wait(0.4)
	await shot("p6-shape")
	await pull(on_screen("corner/2"), on_screen("corner/2") + Vector2(3, -1) * v.zoom)
	ok(v.def.w > 15, "a pulled corner makes it wider: %s" % v.def.w)
	await wait(0.4)
	await shot("p7-pulled")
	await press("Draw it freely")
	var at := func(a: float) -> Vector2: return App.stage.to_screen(Vector2(cos(a) * 7, sin(a) * 5 + sin(a * 3)))
	_press(at.call(0.0), true)
	for i in 60:
		_slide(at.call(TAU * i / 60), Vector2.ONE)
		await tree.process_frame
	_press(at.call(TAU), false)
	await wait(0.5)
	ok(not v.drawing and v.def.points.size() > 4, "a drawn shape")
	await shot("p8-drawn")
	await press("Contacts")
	await wait(0.4)
	await shot("p9-pins")
	var fast: float = PlugsPart.report(v.def).speed
	await pull(on_screen("pin/2"), on_screen("pin/1"))
	ok(PlugsPart.report(v.def).speed < fast, "contacts on top of each other are worse")
	await wait(0.3)
	await shot("pa-bad")
	await press("Arrange them for me")
	ok(is_equal_approx(PlugsPart.report(v.def).speed, fast), "arranged again")
	await press("Lock and extras")
	await press("Screw ring")
	await press("Shield")
	await press("Ring of light")
	await wait(0.3)
	await shot("pb-extras")
	await press("Try it")
	await wait(0.6)
	await pull(on_screen("plug"), App.stage.to_screen(Vector2(17 - 42, 0)))
	ok(v._in, "clicks in")
	await tap(on_screen("plug"))
	await wait(0.3)
	ok(v.works(), "the ring tight, the light on")
	await shot("pc-try")
	v.def.name = "Falcon"
	await press("Make it for €800")
	ok(g.part("plugs").data.made.size() == 1, "made: %s" % [g.part("plugs").make(v.def)])
	g.power.switch_on(pc, false)
	var sort: String = "block_" + g.part("plugs").data.made.keys()[0]
	ok(g.bench.fit(pc, "bay2", sort).ok, "in the server")
	App.show_thing(pc)
	await wait(0.8)
	await shot("pd-rack")
