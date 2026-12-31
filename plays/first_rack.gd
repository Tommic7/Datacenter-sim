extends Play
## The first five minutes: two machines from the trolley to online.

func run() -> void:
	var g := App.game
	var view: RackView = App.stage.now
	var sw: String = g.gear.loose()[0].id
	var pc: String = g.gear.loose()[1].id
	await wait(1.2)
	await shot("1-start")
	# lift the switch into the rack by hand
	var slot := App.stage.to_screen(Vector2(Catalog.W / 2, Catalog.U * 1.5))
	await pull(on_screen(sw), slot, true)
	await shot("2-lift")
	await let_go(slot)
	ok(g.device(sw).rack, "the switch is in the rack")
	# the server with a button
	await tap(on_screen(pc))
	await press("Put it in the rack")
	ok(g.device(pc).rack, "the server is in the rack")
	await wait(0.5)
	# a power cord by hand
	App.select("")
	await wait(0.4)
	App.stage.fit(false)
	await wait(0.2)
	var strip := g.gear.strip(g.device(pc).rack, "A").id as String
	var from := on_screen(pc + ":psu1")
	await pull(from, on_screen(strip + ":o3"), true)
	await shot("3-cord")
	await let_go(on_screen(strip + ":o3"))
	ok(g.gear.far_end(pc + ":psu1") == strip + ":o3", "the cord is in outlet 3")
	for id: String in [sw, pc]:
		await tap(App.stage.to_screen(view.box_of(g.device(id)).position + Vector2(Catalog.W - 30, 8)))
		ok(App.selected == id, "tapping selects it")
		await press("Connect its cables")
		await press("Switch on")
	await shot("4-starting")
	g.run_seconds(6)
	await wait(0.6)
	ok(g.network.online(g.device(pc)), "online")
	await shot("5-online")
	await tap(on_screen(g.gear.refs(g.device(pc), "net")[0]))
	ok(g.cable(App.selected), "tapping a plug selects its cable")
	App.select("")
	await wait(0.4)
	await press("See front")
	await wait(0.7)
	await shot("6-front")
	await press("Dock Shop")
	await shot("7-shop")
	await press("Buy Storage server")
	await wait(1.0)
	ok(g.gear.loose().size() == 1, "the storage server came")
	await press("undo")
	ok(g.gear.loose().is_empty(), "undo sends it back")
	await press("Dock Room")
	await wait(0.4)
	await shot("8-room")
	var rack: String = g.racks()[0].id
	await pull(on_screen(rack), on_screen(rack) + Vector2(90 if not touch else 40, 0))
	ok(g.racks()[0].x == 3.0, "a running rack stays where it is")
	await tap(on_screen(rack))
	await press("Open it")
	await press("Dock Settings" if find_button("Dock Settings") else "settings")
	await press("After hours")
	await shot("9-settings")
	await press("Blueprint")
	App.close_sheet()
	await wait(0.4)
	await shot("a-blueprint")
