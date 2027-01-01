extends Test

func _def(shape := "box") -> Dictionary:
	var d := PlugsPart.blank()
	d.name = "Falcon"
	var s: Dictionary = PlugsPart.SHAPES[shape]
	d.points = PlugsPart._points(s.points) if s.has("points") else PlugsPart.ring(s.sides)
	d.round = s.round
	d.w = s.get("w", 14.0)
	d.h = s.get("h", 14.0)
	return d

func test_shapes() -> void:
	for s: String in PlugsPart.SHAPES:
		var d := _def(s)
		PlugsPart.arrange(d, PlugsPart._list("data", 8))
		ok(PlugsPart.clean(d), s + " is a shape")
		ok(not Geometry2D.triangulate_polygon(PlugsPart.outline(d)).is_empty(), s + " can be drawn")
		var r := PlugsPart.report(d)
		same(r.dead.size(), 0, s + ": every contact works: %s" % [r.notes])
		ok(r.speed > 1.0, s + " is fast enough: %s" % r.speed)
	for k: String in PlugsPart.KNOWN:
		var d: Dictionary = PlugsPart.KNOWN[k]
		ok(not Geometry2D.triangulate_polygon(PlugsPart.outline(d)).is_empty(), k + " can be drawn")
		for c: Dictionary in PlugsPart.contacts_at(d): ok(Geometry2D.is_point_in_polygon(c.at, PlugsPart.outline(d)), k + ": contacts inside")
	ok(PlugsPart.either_way(_def("round").merged({ pins = [{ x = 0.5, y = 0.5, job = "data", first = false }] }, true)), "a round plug with one pin goes either way")
	ok(not PlugsPart.either_way(_def("triangle")), "a triangle does not")
	ok(not PlugsPart.simple([Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 1)]), "an hourglass is no shape")
	var m := PlugsPart.mirrored([Vector2(0, 0), Vector2(1, 0), Vector2(0.7, 1), Vector2(0.1, 1)])
	ok(m.all(func(p: Vector2) -> bool: return m.any(func(q: Vector2) -> bool: return q.distance_to(Vector2(1 - p.x, p.y)) < 0.01)), "both sides match: %s" % [m])
	var stroke := PackedVector2Array()
	for i in 80: stroke.append(Vector2.from_angle(TAU * i / 80) * Vector2(9, 6) + Vector2(3, 1))
	var f := PlugsPart.from_stroke(stroke)
	ok(f and f.points.size() <= 16 and absf(f.w - 18) < 0.5, "a drawn loop: %s" % [f])

func test_real_rules() -> void:
	var d := _def()
	PlugsPart.arrange(d, PlugsPart._list("data", 8))
	var plain: float = PlugsPart.report(d).copper
	d.features = ["shield"]
	ok(PlugsPart.report(d).copper > plain * 3.5, "a shield helps")
	d.features = []
	d.pins[2].x = d.pins[1].x + 0.05
	d.pins[2].y = d.pins[1].y
	var r := PlugsPart.report(d)
	ok(r.copper < plain and r.notes.any(func(n: Dictionary) -> bool: return n.bad and n.pins), "too close is slower, and it says which")
	PlugsPart.arrange(d, PlugsPart._list("power", 2))
	d.thick = 2.0
	same(PlugsPart.report(d).amps, 10.0, "two thick pins carry 10 A")
	d.thick = 1.0
	ok(PlugsPart.report(d).amps < 10, "thin ones less")
	PlugsPart.arrange(d, ["data"])
	ok(PlugsPart.report(d).why, "one wire carries nothing")

func test_own_ports_in_a_machine() -> void:
	var g := working()
	g.money.data.cash = 100000.0
	var plugs := g.part("plugs") as PlugsPart
	var d := _def("hexagon")
	d.features = ["shield"]
	PlugsPart.arrange(d, PlugsPart._list("data", 8))
	var r := plugs.make(d)
	ok(r.ok, r.why)
	ok(not plugs.make(d).ok, "not twice")
	var pc := first(g, "compute")
	var sw := first(g, "switch")
	g.power.switch_on(pc.id, false)
	g.power.switch_on(sw.id, false)
	ok(g.bench.fit(pc.id, "bay2", r.sort).ok, "in a server")
	var b := g.bench.build_of(sw)
	for c: Dictionary in g.gear.cables_of(sw.id).duplicate(): if c.type == "copper": g.gear.unplug(c.id)
	b.parts.bay6 = r.sort
	var made := g.bench.refit(sw.id, b)
	ok(made.ok, made.why)
	var own := func(m: Dictionary) -> Array: return g.gear.refs(m, "net").filter(func(x: String) -> bool: return g.gear.port(x).type == r.type)
	var one: Array = own.call(pc)
	var two: Array = own.call(sw)
	ok(one and two, "both have them")
	if not one or not two: return
	var joined := g.gear.connect_ports(one[0], two[0])
	ok(joined.ok, joined.why)
	var c := g.cable(joined.cable)
	same(c.type, "copper", "a copper cable")
	ok(g.wiring.rating(c).speed > 10, "faster than an ordinary one: %s" % g.wiring.rating(c).speed)
	var plain: Array = g.gear.refs(sw, "net").filter(func(x: String) -> bool: return g.gear.port(x).type == "rj45" and not g.gear.cable_at(x))
	ok(g.gear.connect_ports(one[1], plain[0]).ok if one.size() > 1 and plain else true, "a different plug at each end")
	ok(g.gear.cannot_join(one[0], g.gear.refs(sw, "power")[0]), "never into a power outlet")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "saved")
	same(h.cables().size(), g.cables().size(), "with every cable")
	same(h.wiring.rating(h.cable(joined.cable)).speed, g.wiring.rating(c).speed, "as fast")
	ok(plugs.drop(r.type).ok, "no longer for sale")
	ok(r.sort not in g.bench.for_sale("bay") and g.kind(pc).ports.any(func(q: Dictionary) -> bool: return q.type == r.type), "but it keeps working")

func test_own_power_plug() -> void:
	var g := working()
	g.money.data.cash = 100000.0
	var d := _def("triangle")
	d.name = "Bolt"
	d.lock = "screw"
	d.thick = 2.0
	d.w = 20.0
	d.h = 18.0
	PlugsPart.arrange(d, PlugsPart._list("power", 3))
	d.thick = 2.0
	var r: Dictionary = g.part("plugs").make(d)
	ok(r.ok, r.why)
	var pc := first(g, "compute")
	g.power.switch_on(pc.id, false)
	ok(g.bench.fit(pc.id, "bay2", r.sort).ok, "fits")
	same(g.power.inlets(pc).size(), 3, "a third inlet")
	ok(g.gear.cable_up(pc.id).ok, "and finds an outlet")
	same(g.power.inlets(pc).filter(func(i: Dictionary) -> bool: return i.from != "").size(), 3, "all three are plugged in")

func test_codes() -> void:
	var d := PlugsPart.clean(_def("d").merged({ features = ["light"] }, true))
	var back := PlugsPart.from_code(PlugsPart.to_code(d))
	ok(back, "a code can be read")
	same(back.get("name"), d.name, "with its name")
	same(back.get("pins", []).size(), d.pins.size(), "and contacts")
	for bad: String in ["", "PORT-", "PORT-AAAA", "PORT-!!", PlugsPart.to_code(d).left(60)]: ok(PlugsPart.from_code(bad).is_empty(), "nonsense is refused")
