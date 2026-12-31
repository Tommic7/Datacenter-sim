extends Test

func story(g: Game) -> StoryPart: return g.part("story")
func texts(g: Game, n := 0) -> Array:
	var all := story(g).chains()
	ok(all.size() > n, "there is a story number %d" % n)
	return all[n].steps.map(func(s: Dictionary) -> String: return s.text) if all.size() > n else []
const BARE := { start_battery_kw = 0.0 } ## the grid goes, and everything with it
const QUICK := { instant_trip = true } ## a breaker does not wait until it is warm
## A working room with more servers, all cabled and online.
func room(servers := 1, own := {}) -> Game:
	var g := working(own)
	for i in servers - 1: server(g)
	g.run_seconds(6)
	return g
func server(g: Game) -> String:
	var id: String = g.gear.add("compute").id
	g.gear.mount(id, g.racks()[0].id)
	g.gear.cable_up(id)
	g.power.switch_on(id, true)
	return id
func servers(g: Game) -> Array: return g.devices().filter(func(d: Dictionary) -> bool: return d.kind == "compute").map(func(d: Dictionary) -> String: return d.id)
## What the customers part will say. Here a customer simply needs all of its machines.
func lose(g: Game, name: String, machines: Array, why := "") -> void: g.happened.emit("customer_off", { customer = name, name = name, machines = machines, why = why })
func cord(g: Game, ref: String) -> String: return g.gear.cable_at(ref).id

func test_nothing_to_tell_when_all_is_well_or_you_did_it_yourself() -> void:
	var g := room(2)
	ok(not story(g).any(), "all is well")
	g.power.switch_on(servers(g)[1], false)
	g.run_seconds(1)
	ok(not story(g).any(), "your own choice is no outage")
	g.power.switch_on(servers(g)[1], true)
	g.run_seconds(8)
	ok(not story(g).any(), "nor is starting it again")

func test_your_own_mistake_counts_when_a_customer_notices() -> void:
	var g := room()
	var id: String = servers(g)[0]
	var heard := []
	g.happened.connect(func(what: String, _i: Dictionary) -> void: if what.begins_with("outage"): heard.append(what))
	g.power.switch_on(id, false)
	g.run_seconds(1)
	lose(g, "The dentist", [id])
	same(texts(g), ["Compute server 1 was switched off.", "The dentist went offline."], "the story")
	g.power.switch_on(id, true)
	g.run_seconds(8)
	ok(story(g).on(), "the dentist is still offline")
	g.happened.emit("customer_on", { customer = "The dentist" })
	ok(not story(g).on() and story(g).any(), "over, and still there to read")
	var c: Dictionary = story(g).chains()[0]
	ok(c.over and c.hurt == ["The dentist"] and c.seconds > 6.0, "how long and who")
	same(heard, ["outage", "outage_over"], "told once each")
	story(g).forget()
	ok(not story(g).any(), "read")

func test_the_grid_explains_everything_behind_it() -> void:
	var g := room(1, BARE)
	g.faults.start("grid")
	g.run_seconds(1)
	lose(g, "The school", [servers(g)[0]])
	same(texts(g), ["The grid failed.", "Switch 1 and Compute server 1 went dark.", "The school went offline."], "the story")
	g.faults.stop("grid")
	g.run_seconds(8)
	g.happened.emit("customer_on", { customer = "The school" })
	ok(not story(g).on(), "over")
	g.run_seconds(200)
	g.faults.start("grid")
	g.run_seconds(1)
	ok(story(g).chains()[0].steps[1].after < 2.0, "a second time is a new failure, not the old one")

func test_a_dead_switch_explains_the_servers_behind_it() -> void:
	var g := room() # a switch has one cord, on feed A
	g.faults.start("feed", g.power.feeds()[0])
	g.run_seconds(1)
	lose(g, "The bakery", [servers(g)[0]])
	same(texts(g), ["Feed A failed.", "Switch 1 went dark.", "Compute server 1 lost the network.", "The bakery went offline."], "the story")
	ok("Switch 1 has one power cord" in story(g).chains()[0].tip, "a tip that fits")

func test_a_closet_with_one_feed_gets_no_tip_about_two() -> void:
	var g := room(1, { place = "closet" })
	g.faults.start("feed", g.power.feeds()[0])
	g.run_seconds(1)
	same(story(g).chains()[0].tip, "", "no advice it cannot follow")

## Four servers that each hang on both strips, with breakers that hold one half but not the whole.
func tight() -> Game:
	var g := room(4, QUICK)
	g.room.get_room().amps = 4.0
	g.run_seconds(1)
	ok(not story(g).any(), "holds with two feeds")
	return g

func test_losing_a_feed_overloads_the_other_and_the_chain_starts_at_the_feed() -> void:
	var g := tight()
	g.faults.start("feed", g.power.feeds()[1])
	g.run_seconds(1)
	lose(g, "The studio", servers(g))
	var t := texts(g)
	same(t[0], "Feed B failed.", "first cause")
	ok(t.any(func(s: String) -> bool: return s.begins_with("The breaker of Rack A strip A opened. It carried ") and s.ends_with("A and is made for 4 A.")), "the breaker, with numbers: %s" % [t])
	same(t[-1], "The studio went offline.", "ends with who it hurt")
	ok("less than half" in story(g).chains()[0].tip, "the tip is about the load")

func test_one_machine_too_many_is_named() -> void:
	var g := room(1, QUICK)
	g.room.get_room().amps = 1.5
	g.run_seconds(1)
	ok(not story(g).any(), "holds with one server")
	var id := server(g)
	g.run_seconds(1)
	same(texts(g)[0], g.device(id).name + " was switched on.", "first cause")
	ok("breaker" in texts(g)[1], "then the breaker")
	ok(story(g).on(), "an outage, although it began with your own hand")

func test_everything_starting_at_once_says_so() -> void:
	var g := room(3)
	g.room.get_room().amps = 2.5
	g.run_seconds(1)
	ok(not story(g).any(), "holds while running")
	g.faults.start("grid")
	g.run_seconds(200)
	g.faults.stop("grid")
	g.run_seconds(1)
	ok(g.devices().any(func(d: Dictionary) -> bool: return d.kind == "strip" and g.power.tripped(d.id)), "a breaker opened")
	ok(story(g).data.notes.values().any(func(x: Dictionary) -> bool: return "started at once" in x.one), "it knows why")

func test_a_pulled_cable_is_named() -> void:
	var g := room(2)
	var id: String = servers(g)[0]
	g.gear.unplug(cord(g, g.gear.refs(g.device(id), "net")[0]))
	g.run_seconds(1)
	ok(not story(g).any(), "nobody needed it")
	lose(g, "The library", [id])
	var t := texts(g)
	ok(t[0].begins_with("The cable between ") and t[0].ends_with(" was pulled out."), t[0])
	same(t.slice(1), ["Compute server 1 lost the network.", "The library went offline."], "the rest")

func test_two_faults_give_two_chains_and_the_worst_comes_first() -> void:
	var g := room(3)
	var ids := servers(g)
	g.device(ids[0]).broken = true
	g.touch("power")
	g.run_seconds(1)
	g.gear.unplug(cord(g, g.gear.refs(g.device(ids[1]), "net")[0]))
	g.run_seconds(1)
	lose(g, "The baker", [ids[1]])
	same(story(g).chains().size(), 2, "chains")
	ok("cable" in texts(g, 0)[0], "the one with a customer first")
	same(texts(g, 1), ["Compute server 1 broke down."], "the other")

func test_a_customer_who_needs_both_feeds() -> void:
	var g := room()
	g.gear.unplug(cord(g, servers(g)[0] + ":psu2"))
	g.run_seconds(1)
	ok(not story(g).any(), "it still runs")
	lose(g, "The hospital", [servers(g)[0]])
	same(texts(g), ["A power cord of Compute server 1 was pulled out.", "Compute server 1 was left on one feed.", "The hospital went offline."], "the story")

func test_a_customer_nothing_explains() -> void:
	var g := room()
	lose(g, "The bank", [servers(g)[0]], "More was promised than the servers can do.")
	same(texts(g), ["More was promised than the servers can do.", "The bank went offline."], "the reason that came with it")
	g.happened.emit("customer_left", { customer = "The bank", name = "The bank" })
	ok(not story(g).on(), "nobody is waiting any more")
	same(story(g).chains()[0].left, ["The bank"], "and who left")

func test_undo_repairs_the_room_but_keeps_the_story() -> void:
	var g := room()
	var id: String = servers(g)[0]
	g.gear.unplug(cord(g, g.gear.refs(g.device(id), "net")[0]))
	g.run_seconds(1)
	lose(g, "The dentist", [id])
	var t := texts(g)
	ok(g.undo(), "undoes")
	g.run_seconds(1)
	g.happened.emit("customer_on", { customer = "The dentist" })
	ok(not story(g).on(), "online again")
	same(texts(g), t, "the same story")

func test_undo_can_be_the_cause() -> void:
	var g := room()
	var id: String = servers(g)[0]
	var c: String = cord(g, g.gear.refs(g.device(id), "net")[0])
	g.gear.unplug(c)
	g.gear.cable_up(id)
	g.run_seconds(5)
	g.undo()
	g.run_seconds(1)
	lose(g, "The dentist", [id])
	same(texts(g)[0], "Undo took back an earlier step.", "first cause")

func test_the_story_is_saved_and_a_damaged_one_starts_afresh() -> void:
	var g := room(1, BARE)
	g.faults.start("grid")
	g.run_seconds(1)
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(str(story(h).chains()), str(story(g).chains()), "the same story")
	h.run_seconds(1)
	ok(story(h).on(), "and it goes on")
	for hurt: Callable in [
		func(d: Dictionary) -> void: d.notes[1].because = [1],
		func(d: Dictionary) -> void: d.notes[1] = "?",
		func(d: Dictionary) -> void: d.now.downs = [999],
		func(d: Dictionary) -> void: d.now = { t = 1.0 },
		func(d: Dictionary) -> void: d.pulled = [5],
		func(d: Dictionary) -> void: d.t = NAN,
		func(d: Dictionary) -> void: d.half["d1"] = "x",
	]:
		var s := g.state.duplicate(true)
		hurt.call(s.parts.story)
		same(h.from_text(JSON.stringify(JSON.from_native(s))), "", "opens all the same")
		h.run_seconds(1)
		same(story(h).chains(), [], "without the damaged story")

func test_another_part_can_teach_it() -> void:
	var g := room(1, BARE)
	var s := story(g)
	s.explain("feed", func(feed: String) -> Array:
		if not g.faults.on("grid"): return []
		var grid := s.known("grid", func() -> int: return s.note("grid", "grid", "The grid", "failed"))
		return [s.known("batt " + feed, func() -> int: return s.note("batt " + feed, "batt", "The batteries on " + feed, "ran out", { group = "sets of batteries", because = [grid] }))])
	s.explain("machine", func(d: Dictionary) -> Dictionary: return { sort = "hot", one = "overheated", because = [] } if d.broken else {})
	g.faults.start("grid")
	g.run_seconds(1)
	same(texts(g).slice(0, 2), ["The grid failed.", "2 sets of batteries ran out."], "the power thread's own words")
	g.faults.stop("grid")
	g.run_seconds(8)
	g.device(servers(g)[0]).broken = true
	g.touch("power")
	g.run_seconds(1)
	same(texts(g), ["Compute server 1 overheated."], "and for a machine")

func test_which_cards_lead_to_the_story() -> void:
	var g := room(2)
	var ids := servers(g)
	g.device(ids[0]).broken = true
	g.touch("power")
	g.run_seconds(1)
	ok(story(g).tells_about(ids[0]) and not story(g).tells_about(ids[1]), "only the machine it is about")
	g.device(ids[0]).broken = false
	g.touch("power")
	g.run_seconds(5)
	ok(not story(g).on() and story(g).tells_about(ids[0]), "still, just afterwards")
	g.run_seconds(200)
	ok(not story(g).tells_about(ids[0]), "not for ever")

func test_never_more_than_five_steps_and_little_to_remember() -> void:
	var g := room(4, QUICK)
	g.room.get_room().amps = 4.0
	for i in 30:
		g.faults.start("feed", g.power.feeds()[1])
		g.run_seconds(1)
		lose(g, "The studio", servers(g))
		ok(story(g).chains()[0].steps.size() <= 5, "at most five steps")
		g.faults.stop("feed", g.power.feeds()[1])
		for d: Dictionary in g.devices(): if d.kind == "strip": g.power.reset(d.id)
		g.run_seconds(8)
		g.happened.emit("customer_on", { customer = "The studio" })
	ok(story(g).data.notes.size() < 140, "%d notes kept" % story(g).data.notes.size())

func test_batteries_and_heat_have_their_own_words() -> void:
	var g := room()
	g.faults.start("grid")
	g.run_seconds(1)
	ok(not story(g).any(), "the batteries carry it")
	for f: String in g.power.feeds(): g.supply.feed(f).batt = 0.001
	g.run_seconds(3)
	same(texts(g).slice(0, 2), ["The grid failed.", "2 sets of batteries ran out."], "the batteries")
	g = room(10, { busy = 1.0 })
	g.faults.start("cooler-fan", g.room.get_room().coolers.keys()[0])
	g.run_seconds(1500)
	same(texts(g)[0], "The fan of Air handler 1 stopped.", "the fan")
	ok("too hot" in texts(g)[1], texts(g)[1])
