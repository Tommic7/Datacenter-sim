extends Play
## The power room: buy a generator and batteries, lose the grid, and see it carry on.

func run() -> void:
	var g := App.game
	var room: String = g.room.rooms()[0].id
	g.rules.money = false
	for i in 6:
		var r := g.gear.buy("compute")
		if r.ok:
			var d: Dictionary = g.gear.loose()[-1]
			g.gear.mount(d.id, g.racks()[0].id)
			g.gear.cable_up(d.id)
			g.power.switch_on(d.id, true)
	g.run_seconds(20)
	App.go("power")
	await wait(0.6)
	await shot("p1-power")
	var view: PowerView = App.stage.now
	await tap(on_screen(room + ":new"))
	await press("Buy generator")
	ok(g.supply.generators(room).size() == 1, "a generator stands there")
	await wait(0.3)
	await tap(on_screen(room + ":A"))
	ok(App.selected == room + ":A", "tapping the cabinet selects the feed")
	await shot("p2-feed")
	await press("Buy batteries")
	g.faults.start("grid")
	g.run_seconds(3)
	await wait(0.3)
	App.select("")
	await wait(0.5)
	await shot("p3-batteries")
	g.run_seconds(12)
	await wait(0.4)
	ok(g.supply.bus(room), "the generator took over")
	await shot("p4-generator")
	g.faults.stop("grid")
	g.run_seconds(2)
	App.stage.fit(false)
	await wait(0.3)
	var l := view.lever(room + ":A")
	await pull(App.stage.to_screen(l.position + Vector2(l.size.x / 2, 42)), App.stage.to_screen(l.end - Vector2(l.size.x / 2, 0)))
	ok(g.power.data.down.has(room + ":A"), "the lever switches the feed off")
	await shot("p5-lever")
	await pull(App.stage.to_screen(l.end - Vector2(l.size.x / 2, 42)), App.stage.to_screen(l.position + Vector2(l.size.x / 2, 0)))
	ok(not g.power.data.down.has(room + ":A"), "and on again")
