extends Play
## Water cooling, a liquid bath and a fan curve, by hand.

func run() -> void:
	var g := App.game
	var room: String = g.room.rooms()[0].id
	g.rules.money = false
	var rack: String = g.racks()[0].id
	var last := ""
	for i in 6:
		g.gear.buy("compute")
		var d: Dictionary = g.gear.loose()[-1]
		g.gear.mount(d.id, rack, 4 + i * 2)
		g.gear.cable_up(d.id)
		g.power.switch_on(d.id, true)
		last = d.id
	App.go("room")
	await wait(0.4)
	await press("Dock Shop")
	await press("Buy Cooling unit")
	await wait(0.5)
	ok(g.water.units_in(room).size() == 1, "a cooling unit stands in the room")
	App.show_thing(rack)
	App.go("room")
	App.select(rack)
	await wait(0.4)
	await press("Connect water hoses")
	await press("Hang a cooling door")
	ok(g.water.data.doors.has(rack), "the rack has a cooling door")
	await press("Dock Shop")
	await press("Buy Liquid bath, 24 units")
	await wait(0.4)
	ok(g.racks().size() == 2, "a bath")
	var bath: String = g.racks()[-1].id
	for i in 7:
		var d := g.gear.add("compute", { rack = bath, slot = 3 + i * 2, on = true })
		g.gear.cable_up(d.id)
	g.run_seconds(300)
	App.select(bath)
	await wait(0.5)
	await shot("w1-room")
	App.select("")
	await wait(0.2)
	App.stage.fit(false)
	await wait(0.5)
	await shot("w2-room")
	await press("Show heat")
	await wait(1.0)
	await shot("w7-heat")
	await press("Hide heat")
	App.select(g.water.units_in(room)[0].id)
	await wait(0.5)
	await shot("w3-unit")
	App.select("")
	App.go("rack", { rack = bath })
	App.stage.now.turn("front", true)
	App.stage.fit(false)
	await wait(0.8)
	await shot("w4-bath")
	App.go("rack", { rack = rack })
	App.stage.now.turn("rear", true)
	App.stage.fit(false)
	await wait(0.8)
	await shot("w5-door")
	App.show_thing(last)
	await wait(0.4)
	await press("Fan curve")
	await wait(0.4)
	var chart: FanCurve = tree.root.find_children("*", "FanCurve", true, false)[0] if tree.root.find_children("*", "FanCurve", true, false) else null
	ok(chart, "the curve is shown")
	if chart:
		var scroll := chart.get_parent()
		while scroll and not scroll is ScrollContainer: scroll = scroll.get_parent()
		if scroll: (scroll as ScrollContainer).ensure_control_visible(chart)
		await wait(0.3)
		var at := chart.get_global_rect().position + chart.spot(0)
		await pull(at, at + Vector2(0, 34))
		ok(g.air.curve(last)[0] < 0.3, "a point can be dragged: %s" % [g.air.curve(last)])
		await wait(0.4)
		await shot("w6-fans")
		await press("Quiet")
		ok(g.air.curve(last)[0] == 0.25, "a ready curve")
		await press("The same for 5 more like it")
