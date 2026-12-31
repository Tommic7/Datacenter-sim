extends Play
## A feed fails, the only switch hangs on it, and afterwards the player reads why.

func run() -> void:
	var g := App.game
	var story: StoryPart = g.part("story")
	var sw: String = g.gear.loose()[0].id
	var pc: String = g.gear.loose()[1].id
	for id: String in [sw, pc]:
		g.gear.mount(id, g.racks()[0].id)
		g.gear.cable_up(id)
		g.power.switch_on(id, true)
	g.run_seconds(8)
	var customer := { customer = "bakery", name = "The bakery", machines = [pc] }
	g.faults.start("feed", g.power.feeds()[0])
	g.run_seconds(1)
	g.happened.emit("customer_off", customer)
	await wait(0.4)
	ok(not App.sheet, "it does not open by itself")
	await shot("story-1-down")
	App.show_thing(sw)
	await wait(0.6)
	await press("What went wrong?")
	ok(App.sheet == "story", "the card of a dead machine leads to it")
	await shot("story-2-during")
	App.close_sheet()
	g.run_seconds(12)
	g.faults.stop("feed", g.power.feeds()[0])
	g.run_seconds(8)
	g.happened.emit("customer_on", customer)
	ok(not story.on(), "over")
	await wait(0.4)
	await shot("story-3-offer")
	await press("What went wrong?")
	await wait(0.3)
	await shot("story-4-over")
	var texts: Array = story.chains()[0].steps.map(func(s: Dictionary) -> String: return s.text)
	for t: String in texts: ok(find_button(t), "on the sheet: " + t)
	Player.change("night", "night")
	await wait(0.4)
	await shot("story-5-night")
	Player.change("night", "day")
	await wait(0.3)
	await press(texts[1])
	await wait(0.6)
	ok(App.selected == sw and not App.sheet, "tapping a line leads to the machine")
	await shot("story-6-there")
	# two separate faults, one of them from an overloaded breaker with a long line
	g.set_rule("instant_trip", true)
	g.room.get_room().amps = 1.0
	g.run_seconds(1)
	var more: String = g.gear.add("compute").id
	g.gear.mount(more, g.racks()[0].id)
	g.gear.cable_up(more)
	g.device(pc).broken = true
	g.touch("power")
	g.run_seconds(1)
	g.power.switch_on(more, true)
	g.run_seconds(3)
	ok(story.chains().size() == 2, "two chains")
	App.open_sheet("story")
	await wait(0.4)
	await shot("story-7-two")
