extends Play
## Racks that go over in the sandbox.

func run() -> void:
	var g := App.game
	g.set_mode("sandbox")
	await wait(0.4)
	# a row of racks goes over
	var rows := g.room.racks_in(g.room.get_room().id)
	rows[0].x = 0.3
	rows[0].y = 1.6
	for n in 2: g.room.add_rack(Vector2(1.75 + n * 1.45, 1.6))
	g.touch("rack")
	App.go("room")
	App.close_sheet()
	App.select("")
	await wait(0.4)
	App.stage.fit(false)
	App.select(rows[0].id)
	await wait(0.4)
	await press("Push it over")
	g.state.speed = 0.0
	g.run_seconds(0.55)
	await wait(0.4)
	await shot("falls-1-falls")
	g.run_seconds(0.4)
	await wait(0.2)
	await shot("falls-2-lands")
	g.run_seconds(3)
	await wait(0.3)
	await shot("falls-3-dominoes")
	ok(g.part("wild").data.fallen.size() >= 2, "one takes the next along")
	await tap(on_screen(rows[0].id))
	await press("Stand it up again")
	ok(not g.part("wild").fallen(rows[0].id), "up again")

