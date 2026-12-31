extends MachineArt

func rear(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	p.rect(&"enamel", Rect2(0, 0, k.w, k.h), face_of(d, Look.c.strip), 6, 1.2)
	p.rect(&"glass", Rect2(7, 17, k.w - 14, 26), Look.c.screen, 3, -0.6)
	p.rect(&"plastic", Rect2(14, 52, k.w - 28, 22), Look.c.screen, 3, -0.6)
	ports(p, k)
func lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, _face: String, _t: float) -> void:
	var tripped := g.power.tripped(d.id)
	var up := g.power.feed_up(g.power.feed_of(d)) and not tripped
	p.rect(&"plastic", Rect2(0, 0, k.w, 11), Look.c.feed_b if d.side == "B" else Look.c.feed_a, 4)
	p.text("Feed " + d.side, Vector2(23, 6), 8, Look.ink_on(Look.c.feed_b if d.side == "B" else Look.c.feed_a), 0, 700)
	p.text("%.1f A" % (g.power.loads().get(d.id, 0.0) / g.power.VOLTS) if up else "off", Vector2(23, 30.5), 11, Look.c.screen_ink if up else Look.c.warn, 0, 600)
	p.rect(&"plastic", Rect2(17, 63 if tripped else 54, 12, 9), Look.c.warn if tripped else Look.c.pin, 2, 0.7)
	if k.h > 500: p.lamp(Vector2(23, 84), 1.8, Look.c.live if up else Look.c.off)
