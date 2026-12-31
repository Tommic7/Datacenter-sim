class_name Tumble
## A rack that falls over or lies on the floor, seen from above.

static func box(game: Game, r: Dictionary) -> Rect2: ## where a finger finds it, in metres
	var wild: WildPart = game.part("wild")
	return wild.lying(r, wild.data.fallen[r.id].way) if wild.fallen(r.id) else game.room.box(r)

static func draw(p: Pen, game: Game, r: Dictionary) -> bool:
	var wild: WildPart = game.part("wild")
	if not wild.fallen(r.id): return false
	var f: Dictionary = wild.data.fallen[r.id]
	var k := minf(f.t / WildPart.FALLS, 1.0)
	var bounce := maxf(0.0, sin((f.t - WildPart.FALLS) * 16.0)) * exp(-(f.t - WildPart.FALLS) * 6.0) * 0.05 if f.t > WildPart.FALLS else 0.0
	var turn := (k * k - bounce) * PI / 2 # it starts slowly
	var stands := game.room.box(r)
	var way: Vector2 = WildPart.SIDES[f.way]
	var aside := way.x != 0
	var wide := (stands.size.x if aside else stands.size.y) * 1000 # along the fall
	var across := (stands.size.y if aside else stands.size.x) * 1000 - 30
	var high: float = wild.weight(r.id).high * 1000
	var edge := (stands.get_center() + way * (stands.size.x if aside else stands.size.y) / 2) * 1000 # it turns over this edge
	p.push(edge, Vector2.ONE, way.angle())
	var over := sin(turn) * high
	var top := cos(turn) * wide
	var colour := Look.paint(r, Look.c.frame)
	var lift := cos(turn) * high * 0.12 + 14
	p.rect(&"glass", Rect2(-top * 0.4 + lift, -across / 2 + lift * 0.7, over + top * 0.4, across), Color(Look.c.shadow, 0.2), 40)
	# the side that comes to lie on top: a steel panel with its seams and two rows of air holes
	var side := Rect2(0, -across / 2, maxf(over, 1), across)
	p.rect(&"enamel", side, Look.shade(colour, 0.07 * k), 26, 8, 30 if k >= 1 else 0)
	for y: float in [-0.3, 0.3]: p.line(Vector2(over * 0.05, across * y), Vector2(over * 0.95, across * y), Look.shade(colour, -0.28), 8)
	for row: float in [0.16, 0.84]:
		for n in 9: p.rect(&"hole", Rect2(over * row - over * 0.045, across * (-0.21 + n * 0.0525) - 9, over * 0.09, 18), Look.c.hole, 9)
	if top > 30: # its roof, until it is down
		p.rect(&"enamel", Rect2(over - top, -across / 2, top, across), colour, 30, 8, 0)
	if k >= 1.0:
		for n in 4: # the four feet stick out
			p.rect(&"steel", Rect2(-34, across * (-0.42 + 0.84 * (n % 2)) - 30, 40, 60), Look.c.metal, 12, 3)
		p.to.draw_set_transform_matrix(Transform2D())
	p.pop()
	var mid := edge + way * over / 2
	if k > 0.8: p.text(r.name, mid, 130, Color(Look.ink_on(colour), (k - 0.8) * 5), 0, 600, over if aside else across)
	var since: float = f.t - WildPart.FALLS
	if since > 0 and since < 1.1: # dust
		for n in 18:
			var a := hash(n * 77) % 1000 / 1000.0
			var b := hash(n * 131 + 5) % 1000 / 1000.0
			var out := (over + 120 * since) * (0.4 + 0.65 * a)
			var at := edge + way.rotated((b - 0.5) * 0.1) * out + way.orthogonal() * (across / 2 + 260 * (1 - exp(-since * 4)) * (0.3 + b)) * (1 if n % 2 else -1)
			for soft in 6: p.circle(at, (60 + 130 * since * (0.5 + a)) * (0.4 + 0.2 * soft), Color(Look.c.soft, 0.035 * (1 - since / 1.1)))
	return true
