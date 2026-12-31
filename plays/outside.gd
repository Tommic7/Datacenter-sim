extends Play
## Outside: panels, turbines, a wheel, a night battery and warm homes, by day and by night.

func at_hour(h: float) -> void:
	App.game.state.hours = floorf(App.game.state.hours / 24) * 24 + h
	await wait(0.3)

func run() -> void:
	var g := App.game
	var p: String = g.room.rooms()[0].id
	g.rules.money = false
	for i in 5:
		g.gear.buy("compute")
		var d: Dictionary = g.gear.loose()[-1]
		g.gear.mount(d.id, g.racks()[0].id)
		g.gear.cable_up(d.id)
		g.power.switch_on(d.id, true)
	g.run_hours(26)
	g.state.speed = 0.0
	App.go("power")
	await wait(0.4)
	await tap(on_screen(p))
	await wait(0.3)
	await shot("o1-bill")
	await press("Go outside")
	await at_hour(10)
	await shot("o2-empty")
	for sort: String in ["sun", "wind", "water", "store", "homes"]:
		App.stage.fit(false)
		await wait(0.3)
		await tap(on_screen("%s:%s" % [p, sort]))
		await wait(0.2)
		await press("Buy " + sort)
		ok(g.green.count("%s:%s" % [p, sort]) == 1, sort + " is there")
	for i in 7: g.green.buy(p + ":sun")
	for i in 2: g.green.buy(p + ":store")
	g.green.buy(p + ":wind")
	g.green.place(p).kwh = 17
	await wait(0.3)
	await shot("o3-card")
	App.select("")
	await wait(0.3)
	App.stage.fit(false)
	await at_hour(13)
	await shot("o4-noon")
	await at_hour(18.2)
	await shot("o5-dusk")
	await at_hour(23)
	await shot("o6-night")
