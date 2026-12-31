extends Test

var g: Game
var servers: Array = []
var used: Dictionary = {} # machine id -> true: somebody runs on it

## One rack, a switch and n servers, all running. The first server is in use.
func room(n := 4, own := {}) -> AutoPart:
	g = working(own)
	servers = [first(g, "compute").id]
	while servers.size() < n:
		var id: String = g.gear.add("compute").id
		g.gear.mount(id, g.racks()[0].id)
		g.gear.cable_up(id)
		g.power.switch_on(id, true)
		servers.append(id)
	g.run_seconds(8)
	used = { servers[0]: true }
	var a: AutoPart = g.part("auto")
	a.add_user(func(d: Dictionary) -> bool: return used.has(d.id))
	g.forget_undo()
	for id: String in servers: ok(g.network.online(g.device(id)), "%s is online: %s" % [id, g.network.needs(g.device(id))])
	return a
func rack() -> String: return g.racks()[0].id
func on() -> String: return "".join(servers.map(func(id: String) -> String: return "1" if g.device(id).on else "0"))
func rule(a: AutoPart, when: String, t: String, act: String, at: Variant, more := {}) -> String:
	var q := a.add({ when = { k = when, t = t }.merged({ v = more.v } if more.has("v") else {}), act = { k = act, t = at }, back = more.get("back", true) })
	ok(q.ok, "the rule is accepted: " + q.why)
	return q.get("rule", "")
## A sense the test can set by hand.
func lever(a: AutoPart, name := "lever") -> Dictionary:
	var l := { bad = false }
	a.sense(name, { group = "Test", text = func(_t: String, _v: float) -> String: return "the lever is down", bad = func(_t: String, _v: float, _l: Dictionary) -> bool: return l.bad })
	return l

func test_a_rule_is_one_plain_sentence() -> void:
	var a := room(2)
	var r: String = g.rack(rack()).name
	same(a.tell(a.get_rule(rule(a, "heat", rack(), "off", "spare"))), "When the air in %s passes 27°C, switch off every machine nobody uses." % r, "heat")
	same(a.tell(a.get_rule(rule(a, "feed", "p1:A", "off", servers))), "When feed A goes dead, switch off %s and %s." % servers.map(func(id: String) -> String: return g.device(id).name), "feed")
	same(a.tell(a.get_rule(rule(a, "down", servers[0], "light", rack()))), "When %s goes offline, blink the light on %s." % [g.device(servers[0]).name, r], "down")

func test_only_unused_machines_go_off_and_they_return_one_by_one() -> void:
	var a := room(4)
	var l := lever(a)
	rule(a, "lever", "", "off", "spare")
	g.run_seconds(3)
	same(on(), "1111", "nothing happens yet")
	l.bad = true
	g.run_seconds(3)
	same(on(), "1000", "only the used one stays")
	ok(a.data.log[0].text.begins_with("Switched off"), "it says what it did")
	l.bad = false
	g.run_seconds(5)
	ok(on() in ["1100", "1110"], "not all together: " + on())
	g.run_seconds(8)
	same(on(), "1111", "all back")

func test_a_rule_saves_a_machine_when_a_feed_fails() -> void:
	for with_rule: bool in [false, true]:
		var a := room(9, { instant_trip = true })
		g.room.get_room().amps = 7.0
		if with_rule: rule(a, "load", g.gear.strip(rack(), "A").id, "off", "spare", { v = 45.0 })
		ok(g.power.loads()[g.gear.strip(rack(), "A").id] > g.power.limit(g.gear.strip(rack(), "A")) / 2.0 or with_rule, "too much for one strip")
		g.run_seconds(3)
		g.faults.start("feed", "p1:A")
		g.run_seconds(3)
		same(g.power.running(g.device(servers[0])), with_rule, "still running, with a rule %s" % with_rule)

func test_a_dead_feed_and_its_return() -> void:
	var a := room(3)
	rule(a, "feed", "p1:A", "off", [servers[1]])
	g.faults.start("feed", "p1:A")
	g.run_seconds(3)
	same(on(), "101", "off")
	g.faults.stop("feed", "p1:A")
	g.run_seconds(8)
	same(on(), "111", "and back")

func test_shed_load_waits_for_room() -> void:
	var a := room(6)
	var s: String = g.gear.strip(rack(), "A").id
	var now := g.power.loads()[s] / g.power.limit(g.device(s)) * 100.0 as float
	var id := rule(a, "load", s, "off", servers.slice(3), { v = 30.0 })
	a.data.rules[id].when.v = now - 1.0
	g.run_seconds(20)
	same(on(), "111000", "it would pass the limit again, so they stay off")
	a.data.rules[id].when.v = now + 10.0
	g.run_seconds(20)
	same(on(), "111111", "now there is room")

func test_two_rules_that_chase_each_other_settle() -> void:
	var a := room(2)
	rule(a, "down", servers[0], "off", [servers[1]])
	var l := lever(a)
	rule(a, "lever", "", "off", [servers[0]])
	var flips := 0
	var was := true
	for i in 120:
		if i % 8 == 0: l.bad = not l.bad
		g.run_seconds(1)
		if g.device(servers[0]).on != was: was = not was; flips += 1
	ok(flips > 1 and flips <= 8, "%d flips" % flips)

func test_two_rules_on_one_machine() -> void:
	var a := room(2)
	var one := lever(a, "one")
	var two := lever(a, "two")
	rule(a, "one", "", "off", [servers[1]])
	rule(a, "two", "", "off", [servers[1]])
	one.bad = true
	two.bad = true
	g.run_seconds(3)
	one.bad = false
	g.run_seconds(10)
	same(on(), "10", "the other rule still wants it off")
	two.bad = false
	g.run_seconds(10)
	same(on(), "11", "back when both are over")

func test_the_lamp_blinks_until_somebody_looks() -> void:
	var a := room(1)
	var l := lever(a)
	rule(a, "lever", "", "light", rack(), { back = false })
	ok(not a.lit(rack()), "dark")
	l.bad = true
	g.run_seconds(3)
	a.seen(rack())
	ok(a.lit(rack()), "looking does not help while it lasts")
	l.bad = false
	g.run_seconds(6)
	ok(a.lit(rack()), "still on when it is over")
	a.seen(rack())
	ok(not a.lit(rack()), "out after a look")

func test_starting_up_is_not_going_offline() -> void:
	var a := room(1)
	g.power.switch_on(servers[0], false)
	rule(a, "down", servers[0], "pause", "")
	g.run_seconds(5)
	g.power.switch_on(servers[0], true)
	g.run_seconds(12)
	same(g.state.speed, 1.0, "the clock runs")
	for c: Dictionary in g.gear.cables_of(servers[0]): if c.type == "copper": g.gear.unplug(c.id)
	g.run_seconds(2)
	same(g.state.speed, 0.0, "stopped")

func test_undo_leaves_what_a_rule_did() -> void:
	var a := room(3)
	var l := lever(a)
	var id := rule(a, "lever", "", "off", "spare")
	g.gear.rename(servers[0], "Anna")
	l.bad = true
	g.run_seconds(3)
	g.undo()
	same(on(), "100", "still off")
	ok(a.happening(id), "and the rule still knows")
	g.gear.rename(servers[0], "Bert")
	l.bad = false
	g.run_seconds(12)
	same(on(), "111", "back")
	g.undo()
	same(on(), "111", "undo does not switch them off again")
	a.remove(id)
	same(a.list().size(), 0, "removed")
	g.undo()
	same(a.list().size(), 1, "undo brings a rule back")
	g.undo()
	same(a.list().size(), 0, "and takes a new rule away")

func test_a_rule_lets_go_when_it_is_switched_off_changed_or_removed() -> void:
	for how in ["turn", "change", "remove", "sell"]:
		var a := room(3)
		var l := lever(a)
		var id := rule(a, "lever", "", "off", [servers[1]])
		l.bad = true
		g.run_seconds(3)
		same(on(), "101", "off")
		match how:
			"turn": a.turn(id, false)
			"change": a.change(id, { when = { k = "lever" }, act = { k = "light", t = rack() } })
			"remove": a.remove(id)
			"sell": a.senses.lever.there = func(_t: String) -> bool: return false
		g.run_seconds(4)
		same(on(), "111", "back after " + how)

func test_other_parts_can_add_switches() -> void:
	var a := room(1)
	var l := lever(a)
	var fan := { on = false }
	a.switch_deeds("fan", { group = "Cooling", all = func() -> Array: return ["f1"], there = func(t: String) -> bool: return t == "f1", called = func(_t: String) -> String: return "the fan", is_on = func(_t: String) -> bool: return fan.on, turn = func(_t: String, to: bool) -> void: fan.on = to })
	same(a.tell(a.get_rule(rule(a, "lever", "", "fan on", "f1"))), "When the lever is down, switch on the fan.", "sentence")
	l.bad = true
	g.run_seconds(3)
	ok(fan.on, "on")
	l.bad = false
	g.run_seconds(6)
	ok(not fan.on, "and off again")

func test_a_save_in_the_middle() -> void:
	var a := room(3)
	rule(a, "feed", "p1:A", "off", "spare")
	g.faults.start("feed", "p1:A")
	g.run_seconds(3)
	same(on(), "100", "off")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.to_text(), g.to_text(), "the same state")
	h.faults.stop("feed", "p1:A")
	h.run_seconds(12)
	g = h
	same(on(), "111", "back in the opened game")

func test_nonsense_in_a_save_is_left_out() -> void:
	var a := room(1)
	var good := rule(a, "heat", rack(), "pause", "")
	a.data.rules["x1"] = 5
	a.data.rules["x2"] = { when = { k = "dragon" }, act = { k = "pause" } }
	a.data.rules["x3"] = { when = { k = "heat", t = 7 }, act = { k = "pause" } }
	a.data.rules["x4"] = { when = { k = "heat", t = "r999", v = 1.0e9 }, act = { k = "off", t = [3, "d999"] } }
	a.data.live[good] = { took = [4], times = "x", held = 1, lit = "yes" }
	a.data.queue = [1, {}]
	a.data.log = [4, { text = 3 }]
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	var b: AutoPart = h.part("auto")
	same(b.data.rules.keys(), [good, "x4"], "the good one, and one about a rack that is gone")
	same(b.data.rules.x4.when.v, 45.0, "a limit that exists")
	ok(b.missing(b.data.rules.x4), "it says so")
	h.run_seconds(5)
	same(b.data.queue, [], "queue")

func test_the_lock_and_unfinished_rules() -> void:
	var a := room(1)
	same(a.add({ when = { k = "heat", t = rack() }, act = { k = "off", t = [] } }).why, "Pick at least one machine.", "no machine")
	same(a.add({}).ok, false, "empty")
	g.parts[&"lock"] = LockForTest.new()
	same(a.add({ when = { k = "heat", t = rack() }, act = { k = "pause" } }).why, "Learn it first.", "locked")
	g.set_rule("locks", false)
	ok(a.add({ when = { k = "heat", t = rack() }, act = { k = "pause" } }).ok, "open in the sandbox")

class LockForTest extends Part:
	func lock_reason(what: String) -> String: return "Learn it first." if what == "rules" else ""

func test_a_rule_with_several_steps() -> void:
	var a := room(2)
	var lever := { down = false, second = true, cooled = false }
	a.sense("lever", { group = "Test", text = func(_t: String, _v: float) -> String: return "the lever is down", bad = func(_t: String, _v: float, _l: Dictionary) -> bool: return lever.down })
	a.sense("other", { group = "Test", text = func(_t: String, _v: float) -> String: return "the other one too", bad = func(_t: String, _v: float, _l: Dictionary) -> bool: return lever.second })
	a.switch_deeds("fan", { group = "Cooling", all = func() -> Array: return ["f1"], there = func(t: String) -> bool: return t == "f1", called = func(_t: String) -> String: return "the fan", is_on = func(_t: String) -> bool: return lever.cooled, turn = func(_t: String, on: bool) -> void: lever.cooled = on })
	var r := a.add({ when = { k = "lever" }, also = [{ k = "other" }], act = { k = "light", t = rack() }, then = [{ after = 10, act = { k = "fan on", t = "f1" } }, { after = 20.0, act = { k = "off", t = [servers[0]] } }, { act = { k = "dragon" } }], back = true })
	ok(r.ok, "made: " + r.why)
	same(a.get_rule(r.rule).then.size(), 2, "nonsense is left out")
	ok(a.tell(a.get_rule(r.rule)).begins_with("When the lever is down and the other one too, blink the light on ") and ". After 10 s, switch on the fan. After 20 s, switch off " in a.tell(a.get_rule(r.rule)), a.tell(a.get_rule(r.rule)))
	lever.down = true
	lever.second = false
	g.run_seconds(4)
	ok(not a.lit(rack()), "both must be so")
	lever.second = true
	g.run_seconds(4)
	ok(a.lit(rack()) and not lever.cooled, "the first step only")
	g.run_seconds(10)
	ok(lever.cooled and g.device(servers[0]).on, "the second step")
	var saved := Game.new()
	same(saved.from_text(g.to_text()), "", "saved halfway")
	g.run_seconds(21)
	ok(not g.device(servers[0]).on and a.holds(servers[0]), "the third step")
	lever.down = false
	g.run_seconds(12)
	ok(not lever.cooled and g.device(servers[0]).on and not a.lit(rack()), "all put back")
	lever.down = true
	g.run_seconds(5)
	lever.down = false
	g.run_seconds(20)
	ok(not lever.cooled, "over before the second step: it never came")
	a.remove(r.rule)
	same(a.data.live.size(), 0, "nothing left behind")
