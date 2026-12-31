extends Play
## Every look, front and rear, near and far, in the room, and while a rack turns.

func run() -> void:
	var g := App.game
	var view: RackView = App.stage.now
	var rack: String = g.racks()[0].id
	g.state.kinds.clear()
	g.money.data.cash = 1000000.0
	for kind: String in ["storage", "gpu"]: g.gear.add(kind)
	for d: Dictionary in g.gear.loose():
		ok(g.gear.mount(d.id, rack).ok, "%s fits" % d.name)
	for d: Dictionary in g.gear.in_rack(rack):
		g.gear.cable_up(d.id)
		if g.power.inlets(d): g.power.switch_on(d.id, true)
	g.run_seconds(8)
	await wait(0.6)
	for look: String in Look.LOOKS:
		Player.change("look", look)
		ok(Look.now == look, "it switches")
		App.stage.fit(false)
		view.turn("rear", true)
		await wait(0.15)
		await shot(look + "-rear")
		view.turn("front", true)
		await wait(0.15)
		await shot(look + "-front")
		App.stage.look_at_box(Rect2(-60, -20, 600, 380), false)
		await wait(0.15)
		await shot(look + "-near")
		view.turn("rear", true)
		await wait(0.15)
		await shot(look + "-near-rear")
		App.go("room")
		await wait(0.15)
		await shot(look + "-room")
		App.go("rack")
		App.open_sheet("settings")
		await wait(0.2)
		await shot(look + "-settings")
		App.close_sheet()
	App.stage.fit(false)
	view.turn("front")
	ok(view.seen == "rear", "the old side stays until the rack is halfway round")
	await wait(1.2)
	ok(view.seen == "front" and is_equal_approx(view._turning.scale.x, 1), "then the new one, and it stands still")
