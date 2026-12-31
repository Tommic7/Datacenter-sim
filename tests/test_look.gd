extends Test

static func _light(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
static func contrast(a: Color, b: Color) -> float: return (maxf(_light(a), _light(b)) + 0.05) / (minf(_light(a), _light(b)) + 0.05)

func test_every_look_is_whole_and_readable() -> void:
	var first: Dictionary = Look.LOOKS.daylight
	for id: String in Look.LOOKS:
		var look: Dictionary = Look.LOOKS[id]
		for part: String in ["c", "k"]: for name: String in look[part]: ok(first[part].has(name), "%s: nothing reads %s" % [id, name])
		for name: String in look.c: ok(Color.html_is_valid(look.c[name]), "%s: %s is a colour" % [id, name])
		Look.use(id)
		var c := Look.c
		for pair: Array in [["ink", "panel"], ["ink", "sunken"], ["ink", "wall"], ["soft", "panel"], ["soft", "sunken"], ["soft", "wall"], ["on_accent", "accent"], ["accent", "tint"], ["warn_ink", "panel"], ["good_ink", "panel"], ["tape_ink", "tape"], ["screen_ink", "screen"]]:
			ok(contrast(c[pair[0]], c[pair[1]]) >= 4.5, "%s: %s on %s is %.1f" % [id, pair[0], pair[1], contrast(c[pair[0]], c[pair[1]])])
	Look.use("daylight")

func test_things_settle_by_their_weight() -> void:
	for id: String in Look.LOOKS:
		Look.use(id)
		var took := []
		for kilos: float in [5.0, 60.0]:
			var s := Spring.new(1, kilos)
			s.goal = 0
			var t := 0.0
			var past := 0.0
			while s.step(1 / 60.0) and t < 5: t += 1 / 60.0; past = minf(past, s.x)
			took.append(t)
			ok(t < 2, "%s: %d kg comes to rest" % [id, kilos])
			ok(past > -0.15 and (Look.k.damp < 1 or past > -0.001), "%s: it does not swing wildly" % id)
			var one := Spring.new(1, kilos)
			var many := Spring.new(1, kilos)
			one.goal = 0
			many.goal = 0
			one.step(0.1)
			for i in 10: many.step(0.01)
			near(one.x, many.x, "%s: the same path at any frame rate" % id, 0.001)
		ok(took[1] > took[0] * 1.3, "%s: heavy is slower" % id)
	Look.use("daylight")
