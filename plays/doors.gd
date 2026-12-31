extends Play
## The door of a rack: by hand, with the button, and out of the way by itself.

func run() -> void:
	var g := App.game
	var view: RackView = App.stage.now
	var rack: String = g.racks()[0].id
	var pc: String = g.gear.loose()[1].id
	ok(g.gear.mount(pc, rack).ok, "a server is in the rack")
	view.turn("front", true)
	App.stage.fit(false)
	await wait(0.6)
	ok(not view.door.is_open(), "it is shut at first")
	await shot("door-1-shut")
	var y := view.height() * 0.7
	var edge := App.stage.to_screen(Vector2(RackDoor.X + RackDoor.WIDE - 20, y))
	await pull(edge, App.stage.to_screen(Vector2(200, y)), true)
	ok(view.door.swing().x > 0.6 and view.door.swing().x < 1.4, "it follows the hand")
	await shot("door-2-pulled")
	await let_go(App.stage.to_screen(Vector2(200, y)))
	await wait(1.6)
	ok(view.door.is_open() and is_equal_approx(view.door.swing().x, RackDoor.OPEN), "and swings open")
	await shot("door-3-open")
	await press("Shut the door")
	await wait(1.6)
	ok(view.door.swing().x == 0, "the button shuts it")
	await tap(App.stage.to_screen(view.box_of(g.device(pc)).get_center()))
	ok(view.door.is_open() and App.selected == pc, "reaching for a machine opens it")
	App.select("")
	await wait(1.6)
	await tap(App.stage.to_screen(Vector2(RackDoor.X - 40, y)))
	ok(not view.door.is_open(), "a tap on the open door shuts it")
	await wait(1.6)
	if touch: return
	App.stage.look_at_box(Rect2(180, -20, 520, 300), false)
	await wait(0.2)
	await shot("door-4-near")
	App.stage.fit(false)
	for look: String in ["metal", "blueprint", "contrast", "toy_box"]:
		Player.change("look", look)
		await wait(0.2)
		await shot("door-" + look)
	Player.change("look", "daylight")
