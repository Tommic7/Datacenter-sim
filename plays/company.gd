extends Play
## Rivals, skills, goals and the numbers of a company that has been going for a while.

func run() -> void:
	var g := App.game
	g.start("realistic", true, { place = "room", start_cash = 400000.0, locks = false, start_seconds = 0.0 })
	var c: CustomersPart = g.part("customers")
	for d: Dictionary in g.gear.loose(): _seat(d.id)
	for i in 4: _seat(g.gear.add("compute").id)
	c.data.jobs = 6
	g.run_seconds(2)
	for i in 3:
		for o: Dictionary in c.data.offers.duplicate():
			if c.offer_fits(o) == "" and c.beaten_by(o) == "": c.accept(o.id); break
		g.run_hours(150)
	c.data.offers[0].merge({ client = "bakery", n = 0, promise = [], bid = { rival = "north" }, meet = false }, true)
	c.data.done.erase("bakery")
	g.touch("offer")
	await wait(0.5)
	await press("Dock Customers")
	await press("Open Bakery web shop")
	await shot("co1-bid")
	await press("Meet their price")
	ok(c.beaten_by(c.data.offers[0]) == "", "met")
	await press("Sign")
	App.close_sheet()
	App.open_sheet("rivals")
	await wait(0.3)
	await shot("co2-rivals")
	await press("Buy Northwind Hosting")
	await press("Yes, buy Northwind Hosting")
	ok(g.part("rivals").data.all.north.state == "yours", "bought")
	await wait(0.3)
	await shot("co3-bought")
	await press("Dock Progress")
	await press("Skills")
	await press("Skill Energy saver")
	ok(g.part("skills").has("energy"), "a skill")
	await shot("co4-skills")
	await press("Goals")
	await press("Set 10 customers online")
	ok(g.part("goals").data.list.size() == 1, "a goal")
	await shot("co5-goals")
	await press("Numbers")
	await shot("co6-numbers")
	await press("Cores")
	await press("Money")
	await shot("co7-money")

func _seat(id: String) -> void:
	App.game.gear.mount(id, App.game.racks()[0].id)
	App.game.gear.cable_up(id)
	App.game.power.switch_on(id, true)
