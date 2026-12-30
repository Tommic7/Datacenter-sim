extends Test

func test_new_game_has_the_first_things() -> void:
	var g := new_game()
	same(g.racks().size(), 1, "racks")
	same(g.gear.loose().size(), 2, "loose machines")
	same(g.money.data.cash, 24000.0, "cash")

func test_modes_and_own_rules_stack() -> void:
	var g := Game.new().start("easy", true, { energy_price = 1, nonsense = 5, locks = "yes" })
	same(g.rules.start_cash, 60000.0, "the mode's number")
	same(g.rules.energy_price, 1.0, "the player's number, made a fraction")
	same(g.rules.locks, true, "a wrong sort of value is ignored")
	ok(not g.rules.has("nonsense"), "unknown rules are ignored")
	g.set_rule("energy_price", null)
	same(g.rules.energy_price, 0.28, "back to normal")

func test_start_numbers_are_rules() -> void:
	var g := new_game({ place = "closet" })
	same(g.room.get_room().name, "Closet", "place")
	same(g.racks()[0].units, 8, "a small rack")
	same(g.gear.strip(g.racks()[0].id, "B"), {}, "one feed only")
	same(g.power.limit(g.gear.strip(g.racks()[0].id, "A")), 2300.0, "10 A")

func test_more_than_one_place() -> void:
	var g := working()
	var p := g.room.add_room("closet")
	var r := g.room.add_rack(Vector2(0.8, 0.3), "down", 8, p.id)
	same(g.room.racks_in(p.id).size(), 1, "its own racks")
	ok(g.room.is_free(Rect2(3.0, 2.1, 0.8, 1.2), "", p.id) == false, "outside the closet's walls")
	g.faults.start("feed", p.id + ":A")
	ok(not g.power.live(g.gear.strip(r.id, "A").id + ":o1"), "its own feed")
	ok(g.power.running(first(g, "switch")), "the other room still runs")

func test_save_keeps_everything() -> void:
	var g := working()
	var c: Dictionary = g.cables()[0]
	c.paint = "#ff0000"
	g.gear.unmount(g.gear.add("blank").id, Vector2(3, 4))
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.to_text(), g.to_text(), "the same state")

func test_damaged_saves_are_refused() -> void:
	var g := working()
	var before := g.state.duplicate(true)
	for text in ["", "{", "[]", "5", "{\"v\":1}", JSON.stringify(JSON.from_native({ v = 99 })), JSON.stringify(JSON.from_native({ v = 1, racks = 5 })), JSON.stringify(JSON.from_native({ v = 1, hours = NAN }))]:
		ok(g.from_text(text) != "", "refuses " + text)
	same(g.state, before, "and leaves the game alone")

func test_odd_things_in_a_save_are_left_out() -> void:
	var g := working()
	var s := g.state.duplicate(true)
	s.devices["dx"] = { kind = "dragon" }
	s.devices["dy"] = { kind = "compute", rack = "r999", name = 5 }
	s.devices["dz"] = { kind = "compute", rack = g.racks()[0].id, slot = 0 }
	s.devices["dq"] = { kind = "compute", spec = { ports = "lots" } }
	s.cables["cx"] = { a = "d1:nope", b = 7 }
	s.kinds["own9"] = { name = "Broken" }
	for r in s.parts.room.rooms: s.parts.room.rooms[r].w = 9999.0
	var h := Game.new()
	same(h.from_text(JSON.stringify(JSON.from_native(s))), "", "opens")
	same(h.device("dx"), {}, "unknown machine")
	same(h.device("dy").rack, "", "missing rack")
	same(h.device("dy").name, "Machine", "name of the wrong sort")
	same(h.device("dz").rack, "", "two machines in one place")
	same(h.device("dq").spec, {}, "impossible ports")
	same(h.cable("cx"), {}, "cable to nowhere")
	ok(not h.catalog.has("own9"), "broken design")
	same(h.room.size().x, 60.0, "room size within reason")
	same(h.cables().size(), g.cables().size(), "good cables stay")

func test_undo_takes_back_the_action_but_not_time() -> void:
	var g := working({ customers = false })
	var cash: float = g.money.data.cash
	g.gear.buy("compute")
	g.run_hours(10)
	g.money.earn(500)
	var hours: float = g.state.hours
	ok(g.undo(), "undoes")
	same(g.gear.loose().size(), 0, "the server went back")
	same(g.state.hours, hours, "the clock stays")
	near(g.money.data.cash, cash + 500 - g.money.data.energy, "price back, income kept, electricity paid", 1.0)

func test_undo_leaves_a_robots_work_alone() -> void:
	var g := working()
	var bought: String = g.gear.buy("compute").device
	var cash: float = g.money.data.cash
	var robot: String = g.act_as("robot", func() -> Dictionary: return g.gear.buy("blank")).device
	g.act_as("robot", func() -> Dictionary: return g.gear.mount(robot, g.racks()[0].id))
	g.undo()
	same(g.device(bought), {}, "the player's server went back")
	ok(g.device(robot).rack, "the robot's panel stays in the rack")
	near(g.money.data.cash, cash + 3200 - 18, "both prices are right")

func test_a_brush_stroke_is_one_undo() -> void:
	var g := working()
	g.forget_undo()
	for d: Dictionary in g.devices():
		g.mark("paint")
		d.paint = "#123456"
	g.end_group()
	g.undo()
	ok(g.devices().all(func(d: Dictionary) -> bool: return d.paint == ""), "all paint gone at once")
	ok(not g.can_undo(), "nothing left to undo")

func test_the_clock_runs_in_equal_steps() -> void:
	var a := working()
	var b := Game.new()
	b.from_text(a.to_text())
	for i in 100: a.advance(0.05)
	for i in 50: b.advance(0.1)
	near(a.state.hours, b.state.hours, "same time however fast the screen draws", 0.11)
	a.state.speed = 0.0
	var h: float = a.state.hours
	a.advance(1)
	same(a.state.hours, h, "paused")

func test_running_fast_without_a_window() -> void:
	var g := working()
	var t := Time.get_ticks_msec()
	g.run_hours(720)
	ok(Time.get_ticks_msec() - t < 8000, "a month takes %d ms" % (Time.get_ticks_msec() - t))

func test_slots_and_unreadable_saves() -> void:
	var g := working()
	ok(Store.write(g, "test one"), "writes")
	var h := Game.new()
	same(Store.read(h, "test one"), "", "reads")
	same(h.state.devices, g.state.devices, "same machines")
	Store.write_text("test one", "rubbish")
	ok(Store.read(h, "test one") != "", "says it is damaged")
	var kept := 0
	for f in DirAccess.get_files_at(Store.DIR):
		if f.begins_with("test one.unreadable-"):
			kept += 1
			DirAccess.remove_absolute(Store.DIR + f)
	same(kept, 1, "a copy is kept")
	Store.remove("test one")
