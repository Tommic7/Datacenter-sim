extends Play
## Work the machines by hand: the power button, disks out and in, the breaker.

func run() -> void:
	var g := App.game
	var view: RackView = App.stage.now
	var pc: String = g.gear.loose()[1].id
	g.gear.mount(pc, g.racks()[0].id)
	g.gear.cable_up(pc)
	view.turn("front", true)
	await wait(0.4)
	App.stage.look_at_box(view.box_of(g.device(pc)).grow(40), false)
	await wait(0.4)
	var spot := func(id: String) -> Vector2:
		for h: Dictionary in view.hands.on(g.device(pc)): if h.id == id: return App.stage.to_screen(h.box.get_center())
		return Vector2.ZERO
	if touch: # small on a phone: first the machine, then its button
		App.select(pc)
		await wait(0.5)
		App.stage.look_at_box(view.box_of(g.device(pc)).grow(5), false)
		await wait(0.3)
	await tap(spot.call("power"))
	ok(g.device(pc).on, "the power button switches it on")
	g.run_seconds(6)
	await shot("on")
	await tap(spot.call("power"))
	ok(not g.device(pc).on, "and off")
	await press("Switch it on again")
	ok(g.device(pc).on, "and the message takes it back")
	var disk: String = g.device(pc).parts.disk2.id
	var from: Vector2 = spot.call("disk2")
	await pull(from, from + Vector2(20, 150), true)
	await shot("disk")
	await let_go(from + Vector2(20, 150))
	ok(not g.device(pc).parts.has("disk2"), "the disk is out")
	ok(g.bench.data.shelf.has(disk), "and lies ready")
	App.stage.fit(false)
	await wait(0.8)
	await shot("trolley")
	App.select(pc)
	await wait(0.3)
	var at: Vector2 = App.stage.to_screen(view._pile.boxes[disk].box.get_center())
	await pull(at, spot.call("disk2"))
	ok(g.device(pc).parts.get("disk2", {}).get("id") == disk, "it goes back into its bay")
	App.stage.look_at_box(view.box_of(g.device(pc)).grow(40), false)
	await wait(0.3)
	from = spot.call("disk1")
	await pull(from, from + Vector2(0, 160))
	await tap(spot.call("disk1"))
	await press("Put in the " + g.bench.sort(g.bench.data.shelf.values()[0].sort).name.to_lower())
	ok(g.device(pc).parts.has("disk1"), "tapping an empty bay offers the disk")
	await shot("end")
