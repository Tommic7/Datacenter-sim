extends Test

var g: Game
var bot: RobotsPart
var fresh := "" ## a server in the rack without cables

func room(robot := true) -> void:
	g = working({ start_battery_kw = 0.0 })
	bot = g.part("robots")
	bot.data.known = {}
	fresh = g.gear.add("compute").id
	g.gear.mount(fresh, g.racks()[0].id, 12)
	if robot: ok(bot.buy(g.racks()[0].id).ok, "bought")
	g.forget_undo()

func test_it_only_does_what_you_have_done() -> void:
	room()
	ok(bot.send("plug", fresh).why.begins_with("Do this once by hand"), "not yet")
	var ref: String = g.gear.wants(g.device(fresh))[0]
	ok(g.gear.connect_ports(ref, g.gear.best_port(ref)).ok, "one cable by hand")
	ok(bot.send("plug", fresh).ok, "now it can")
	g.run_seconds(3)
	same(g.gear.wants(g.device(fresh)).size(), 2, "it takes its time")
	g.run_seconds(30)
	same(g.gear.wants(g.device(fresh)), [], "all plugged in")
	ok(g.power.switch_on(fresh, true).ok, "and it works")
	same(bot.data.line, [], "nothing left to do")

func test_a_robot_does_not_teach_itself() -> void:
	room()
	g.act_as("robot", func() -> Dictionary: var ref: String = g.gear.wants(g.device(fresh))[0]; return g.gear.connect_ports(ref, g.gear.best_port(ref)))
	ok(not bot.knows("plug"), "only the player counts")

func test_undo_leaves_its_work() -> void:
	room()
	bot.data.known = { plug = true }
	g.gear.rename(fresh, "Anna")
	bot.send("plug", fresh)
	var cash: float = g.money.data.cash
	g.run_seconds(40)
	ok(g.money.data.cash < cash - 10.0, "cables cost money")
	g.undo()
	same(g.gear.wants(g.device(fresh)), [], "still plugged in")
	ok(g.device(fresh).name != "Anna", "the name is undone")

func test_it_asks_before_stopping_something() -> void:
	room()
	bot.data.known = { unplug = true }
	var id: String = first(g, "compute").id
	var q := bot.send("unplug", id)
	ok(not q.ok and q.get("ask", false), "asks")
	g.run_seconds(30)
	ok(g.network.online(g.device(id)), "nothing touched")
	ok(bot.send("unplug", id, true).ok, "sure")
	g.run_seconds(40)
	same(g.gear.cables_of(id), [], "unplugged")

func test_it_leaves_a_machine_that_came_alive_on_the_way() -> void:
	room()
	bot.data.known = { unplug = true }
	var id: String = first(g, "compute").id
	g.power.switch_on(id, false)
	ok(bot.send("unplug", id).ok, "off, so no question")
	g.power.switch_on(id, true)
	g.run_seconds(5.5)
	var before := g.gear.cables_of(id).size()
	g.run_seconds(30)
	ok(before - g.gear.cables_of(id).size() == 0 and before >= 2, "it stopped")

func test_no_power_no_robot() -> void:
	room()
	bot.data.known = { plug = true }
	g.faults.start("grid")
	bot.send("plug", fresh)
	g.run_seconds(40)
	same(g.gear.wants(g.device(fresh)).size(), 3, "waits")
	same(bot.on_rack(g.racks()[0].id).say, "Waiting for power", "and says so")
	g.faults.stop("grid")
	g.run_seconds(40)
	same(g.gear.wants(g.device(fresh)), [], "then goes on")

func test_a_rule_can_send_it() -> void:
	room()
	bot.data.known = { plug = true }
	var id: String = first(g, "compute").id
	var auto: AutoPart = g.part("auto")
	ok(auto.add({ when = { k = "down", t = id }, act = { k = "robot plug", t = id } }).ok, "rule")
	g.run_seconds(2)
	for c: Dictionary in g.gear.cables_of(id).duplicate(): if c.type == "copper": g.gear.unplug(c.id)
	ok(not g.network.online(g.device(id)), "offline")
	g.run_seconds(20)
	ok(g.network.online(g.device(id)), "the robot put it back")

func test_buying_and_selling() -> void:
	room(false)
	var r: String = g.racks()[0].id
	ok(bot.offers(fresh).is_empty(), "nothing to offer without one")
	var q := bot.buy(r)
	ok(q.ok and not bot.buy(r).ok, "one for each rack")
	same(bot.offers(fresh).map(func(o: Dictionary) -> String: return o.job), ["plug"], "offers what there is to do")
	g.undo()
	same(bot.data.robots.size(), 0, "undone")
	bot.buy(r)
	bot.sell(bot.on_rack(r).id)
	same(bot.data.robots.size(), 0, "sold")

func test_a_save_in_the_middle_and_nonsense() -> void:
	room()
	bot.data.known = { plug = true }
	bot.send("plug", fresh)
	g.run_seconds(9)
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.to_text(), g.to_text(), "the same state")
	h.run_seconds(40)
	same(h.gear.wants(h.device(fresh)), [], "it finishes")
	bot.data.robots["bx"] = { rack = "r99" }
	bot.data.robots["by"] = 4
	bot.data.known["fly"] = true
	bot.data.line.append({ job = "fly" })
	bot.data.line.append(3)
	same(h.from_text(g.to_text()), "", "opens")
	var b: RobotsPart = h.part("robots")
	same([b.data.robots.size(), b.data.known.size(), b.data.line.size()], [1, 1, 1], "only what makes sense")
	h.run_seconds(5)

func test_a_repair_robot_swaps_disks_by_rule() -> void:
	room(false)
	var rack: String = g.racks()[0].id
	var made := bot.buy(rack, "repair")
	ok(made.ok, "bought: " + made.why)
	ok(bot.buy(rack).ok, "and one at the back too")
	var pc: String = first(g, "compute").id
	var place: String = g.hardware.places(g.device(pc), "disk")[0]
	g.hardware.kill(pc, place)
	ok(bot.send("repair", pc).why.begins_with("Do this once"), "it has to see it first")
	ok(g.hardware.swap(pc, place).ok, "by hand")
	var auto: AutoPart = g.part("auto")
	var r := auto.add({ when = { k = "part", t = "" }, act = { k = "robot repair", t = "" } })
	same(auto.tell(auto.get_rule(r.rule)), "When a part breaks in any machine, let the robot swap what is broken in any machine.", "a rule")
	g.hardware.kill(pc, place)
	g.run_seconds(40)
	same(g.hardware.wrong(g.device(pc)), [], "swapped by the robot")

func test_a_robot_of_your_own() -> void:
	room()
	var id: String = bot.data.robots.keys()[0]
	bot.dress(id, { name = "  Bolt  ", paint = "#aa3355", eyes = "visor", top = "sword" })
	var r := bot.robot(id)
	same([bot.called(r), r.paint, r.eyes, r.top], ["Bolt", "#aa3355", "visor", "none"], "dressed")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "saved")
	same(h.part("robots").robot(id).eyes, "visor", "still so")
	g.undo()
	same(bot.called(bot.robot(id)), "Patch robot", "taken back")
