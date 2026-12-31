extends Play
## Heat you can see, a disk that failed, and an air handler that is repaired.

func run() -> void:
	var g := App.game
	var room: String = g.room.rooms()[0].id
	g.rules.money = false
	var last := ""
	for i in 7:
		if not g.gear.buy("compute").ok: continue
		var d: Dictionary = g.gear.loose()[-1]
		g.gear.mount(d.id, g.racks()[0].id, 4 + i * 2)
		g.gear.cable_up(d.id)
		g.power.switch_on(d.id, true)
		last = d.id
	g.run_seconds(120)
	App.go("room")
	await wait(0.3)
	await press("Show heat")
	await wait(1.5)
	await shot("h1-room")
	App.go("rack")
	App.stage.now.turn("front", true)
	App.stage.fit(false)
	await wait(1.0)
	await shot("h2-rack")
	await press("Hide heat")
	g.faults.start("disk", last)
	g.faults.start("fan", last)
	await wait(0.8)
	await press("Warnings")
	await wait(0.3)
	await shot("h5-warnings")
	App.show_thing(last)
	await wait(0.6)
	await shot("h3-broken")
	await press("Fix it all")
	ok(g.hardware.wrong(g.device(last)).is_empty(), "everything is repaired")
	var c: String = g.room.rooms()[0].coolers.keys()[0]
	g.faults.start("cooler-fan", c)
	App.show_thing(c)
	await wait(0.6)
	await press("Switch off")
	await press("Repair it")
	await press("Switch on")
	ok(not g.air.cooler(c).fan, "the air handler works again")
	var v := room + ":vent5,6"
	await wait(0.4)
	App.select("")
	App.stage.fit(false)
	await wait(0.3)
	var at := on_screen(v)
	await pull(at, App.stage.to_screen(Vector2(4.5, 3.9) * 1000))
	ok(g.room.rooms()[0].vents.has("7,6"), "an outlet can be dragged")
	await tap(on_screen(g.racks()[0].id))
	await wait(0.3)
	await shot("h4-room")
