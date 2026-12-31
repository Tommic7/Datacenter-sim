extends Test

var g: Game
var wild: WildPart

func open() -> void:
	g = working()
	g.set_mode("sandbox")
	wild = g.part("wild")
	wild.chance.seed = 3

func test_heavy_gravity_pulls_plugs_out() -> void:
	open()
	var n := g.cables().size()
	g.run_seconds(20)
	same(g.cables().size(), n, "normal gravity leaves them in")
	g.part("sandbox").bend("gravity", 10.0)
	g.run_seconds(0.5)
	same(g.cables().size(), n - 1, "one at a time")
	g.run_seconds(60)
	same(g.cables().size(), 0, "and then all")
	open()
	g.gear.tidy(g.racks()[0].id, true)
	g.part("sandbox").bend("gravity", 6.0)
	g.run_seconds(60)
	same(g.cables().size(), n, "tidy cables hold")

func test_shaking_is_one_undo() -> void:
	open()
	var before := [g.cables().size(), g.racks()[0].x]
	var fell := 0
	for i in 5: fell += wild.shake(1.0).cables
	ok(fell > 0, "cables fell")
	same(g.cables().size(), before[0] - fell, "gone")
	for i in 5: g.undo()
	same([g.cables().size(), g.racks()[0].x], before, "all back")
	same(g.who, "player", "the player again")
	ok(not g.part("robots").knows("unplug"), "robots learn nothing from it")

func test_water_trips_the_strips_until_it_is_gone() -> void:
	open()
	var r: Dictionary = g.racks()[0]
	var s: String = g.gear.strip(r.id, "A").id
	for v: String in g.room.get_room().vents.keys(): g.room.get_room().vents.erase(v)
	var p := wild.pour(Vector2(r.x - 0.7, r.y + 0.5), 10.0)
	ok(p.ok and not g.power.tripped(s), "not there yet")
	g.run_seconds(5)
	ok(g.power.tripped(s), "tripped")
	g.power.reset(s)
	g.run_seconds(1)
	ok(g.power.tripped(s), "again while it is wet")
	wild.clear(p.id)
	g.power.reset(s)
	g.run_seconds(2)
	ok(not g.power.tripped(s), "dry")
	wild.pour(Vector2(0.5, 5.0), 0.5)
	g.run_hours(WildPart.DRIES + 1)
	same(wild.data.puddles.size(), 0, "dries up")

func test_rain_floods_the_room() -> void:
	open()
	for v: String in g.room.get_room().vents.keys(): g.room.get_room().vents.erase(v)
	ok(wild.let_rain(true).ok, "rain")
	g.run_seconds(120)
	ok(wild.data.puddles.size() <= 12, "puddles run together: %d" % wild.data.puddles.size())
	ok(g.power.tripped(g.gear.strip(g.racks()[0].id, "A").id), "and reach the rack")
	wild.let_rain(false)
	g.run_hours(WildPart.DRIES + 1)
	same(wild.data.puddles.size(), 0, "dry again")

func test_an_open_tile_drains_water() -> void:
	open()
	g.room.set_vent(Vector2i(1, 7), true)
	wild.pour(Vector2(0.9, 4.4), 5.0)
	g.run_seconds(25)
	same(wild.data.puddles.size(), 0, "ran away")

func test_a_magnet_spoils_the_lab_disks() -> void:
	open()
	var lab: LabPart = g.part("lab")
	var id: String = lab.add("array", Vector2(2, 2)).thing
	lab.on_disks(lab.thing(id), func(a: Disks) -> void: a.store(Bits.text("keep me safe, please, all of me")))
	var far: Dictionary = wild.drop_magnet(Vector2(7, 5))
	g.run_seconds(5)
	same(Disks.from_text(lab.thing(id).p.disks).wrong(), 0, "too far away")
	wild.move(far.id, Vector2(2, 2.1))
	g.run_seconds(3)
	ok(Disks.from_text(lab.thing(id).p.disks).wrong() > 0, "close by")

func test_a_loose_robot_makes_trouble() -> void:
	open()
	var before := g.cables().size() + g.devices().filter(func(d: Dictionary) -> bool: return d.on).size()
	var id: String = wild.let_loose(Vector2(1, 5)).id
	g.run_seconds(60)
	ok(g.cables().size() + g.devices().filter(func(d: Dictionary) -> bool: return d.on).size() != before, "it did something")
	var n := g.cables().size()
	wild.clear(id)
	g.run_seconds(60)
	same(g.cables().size(), n, "caught")

func test_nothing_wild_outside_the_sandbox() -> void:
	open()
	wild.let_loose(Vector2(1, 5))
	wild.pour(Vector2(g.racks()[0].x, g.racks()[0].y))
	g.set_mode("easy")
	var was := g.cables().size()
	g.run_seconds(60)
	same(g.cables().size(), was, "quiet")
	ok(not wild.shake(1.0).ok and not wild.pour(Vector2.ONE).ok, "refused")
	wild.data.puddles = { "a": 4, "b": { room = "nowhere" }, "c": { room = g.room.rooms()[0].id, r = "x", x = INF } }
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.part("wild").data.puddles.keys(), ["c"], "junk left out")

func test_racks_fall_like_dominoes() -> void:
	open()
	var a: Dictionary = g.racks()[0]
	a.x = 0.2
	a.y = 0.2
	var size := g.room.size(a.room)
	if size.x < 5: g.room.get_room(a.room).w = 6.0
	var b: Dictionary = g.room.add_rack(Vector2(1.6, 0.2))
	ok(not b.is_empty(), "a second rack")
	var heavy: float = wild.weight(a.id).middle
	ok(heavy > 0.4 and heavy < 1.2, "its middle is at %.2f m" % heavy)
	same(wild.ways(a.id)[0], "right", "that way there is room")
	var cables := g.cables().size()
	ok(wild.push(a.id).ok, "pushed")
	g.run_seconds(0.3)
	ok(not wild.fallen(b.id), "not yet")
	g.run_seconds(3)
	ok(wild.fallen(b.id), "it took the next one along")
	ok(g.cables().size() < cables, "cables came out")
	ok(g.gear.strip(a.id, "A").is_empty() or g.power.tripped(g.gear.strip(a.id, "A").id), "its strip is off")
	wild.lift(a.id)
	ok(not wild.fallen(a.id), "up again")

func test_a_magnet_ruins_real_disks() -> void:
	open()
	var r: Dictionary = g.racks()[0]
	wild.drop_magnet(g.room.box(r).get_center(), 5.0, r.room)
	g.run_seconds(20)
	ok(g.devices().any(func(d: Dictionary) -> bool: return not g.hardware.wrong(d).is_empty()), "a disk is gone")
